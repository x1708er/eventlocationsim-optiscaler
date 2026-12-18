extends Node

signal mode_changed(mode: int)
signal quality_changed
enum DisplayMode { FULLSCREEN, BORDERLESS, WINDOWED }
const NATIVE_WINDOW := preload("res://scripts/ui/native_window_focus.gd")
const SETTINGS_PATH := "user://display_settings.cfg"
const SCALE_PRESETS := [1.0, 0.67, 0.59, 0.5]
const PRESET_NAMES := ["Native AA", "Quality", "Balanced", "Performance"]
const SHARPNESS_PRESETS := [0.6, 1.0, 1.4, 2.0]
const SHARPNESS_NAMES := ["Scharf", "Normal", "Weich", "Sehr weich"]
var current_mode := DisplayMode.FULLSCREEN
var _window_size := Vector2i(1280, 720)
var _window_position := Vector2i.ZERO
var _window_rect_saved := false
var render_scale := 0.67
var vsync_enabled := true
var scaling_mode := Viewport.SCALING_3D_MODE_FSR2
var fsr_sharpness := 1.4
var _preset_index := 1
var _sharpness_index := 2
var _motion_vectors_visible := false
var _status_layer: CanvasLayer
var _status_label: Label
var _status_hide_timer := 0.0
const WINDOW_RESOLUTIONS := [Vector2i(1920, 1080), Vector2i(1600, 900), Vector2i(1366, 768), Vector2i(1280, 720), Vector2i(1024, 576)]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		current_mode = clampi(int(config.get_value("display", "mode", 0)), 0, 2) as DisplayMode
		_window_size = config.get_value("display", "window_size", _window_size)
		render_scale = clampf(float(config.get_value("display", "render_scale", render_scale)), 0.5, 1.0)
		vsync_enabled = bool(config.get_value("display", "vsync_enabled", true))
		scaling_mode = int(config.get_value("fsr", "scaling_mode", scaling_mode))
		fsr_sharpness = clampf(float(config.get_value("fsr", "sharpness", fsr_sharpness)), 0.0, 2.0)
		if int(config.get_value("fsr", "version", 1)) < 2 and is_equal_approx(fsr_sharpness, 0.2):
			fsr_sharpness = 1.4
	if scaling_mode not in [Viewport.SCALING_3D_MODE_BILINEAR, Viewport.SCALING_3D_MODE_FSR, Viewport.SCALING_3D_MODE_FSR2]:
		scaling_mode = Viewport.SCALING_3D_MODE_FSR2
	_preset_index = _nearest_preset(render_scale)
	_sharpness_index = _nearest_sharpness(fsr_sharpness)
	_apply_scaling()
	_create_status_overlay.call_deferred()
	_apply.call_deferred()
	print("OptiScaler mod: mode=%d scale=%.2f sharpness=%.2f" % [scaling_mode, render_scale, fsr_sharpness])

func _process(delta: float) -> void:
	if _status_hide_timer <= 0.0:
		return
	_status_hide_timer -= delta
	if _status_hide_timer <= 0.0 and is_instance_valid(_status_layer):
		_status_layer.visible = false

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_F7:
		_sharpness_index = (_sharpness_index + 1) % SHARPNESS_PRESETS.size()
		fsr_sharpness = SHARPNESS_PRESETS[_sharpness_index]
		_apply_scaling()
		_save()
		quality_changed.emit()
		_show_status()
		get_viewport().set_input_as_handled()
		return
	if event.keycode != KEY_F8:
		return
	if event.shift_pressed:
		_motion_vectors_visible = not _motion_vectors_visible
		get_tree().root.debug_draw = Viewport.DEBUG_DRAW_MOTION_VECTORS if _motion_vectors_visible else Viewport.DEBUG_DRAW_DISABLED
		_show_status()
	elif event.ctrl_pressed:
		scaling_mode = Viewport.SCALING_3D_MODE_BILINEAR if scaling_mode == Viewport.SCALING_3D_MODE_FSR2 else Viewport.SCALING_3D_MODE_FSR2
		_apply_scaling()
		_save()
		quality_changed.emit()
		_show_status()
	else:
		_preset_index = (_preset_index + 1) % SCALE_PRESETS.size()
		render_scale = SCALE_PRESETS[_preset_index]
		scaling_mode = Viewport.SCALING_3D_MODE_FSR2
		_apply_scaling()
		_save()
		quality_changed.emit()
		_show_status()
	get_viewport().set_input_as_handled()

func _apply_scaling() -> void:
	Engine.max_fps = 0
	var viewport := get_tree().root
	viewport.scaling_3d_scale = render_scale
	viewport.scaling_3d_mode = scaling_mode
	viewport.fsr_sharpness = fsr_sharpness

func _nearest_preset(value: float) -> int:
	var best := 0
	var distance := INF
	for index in SCALE_PRESETS.size():
		var candidate_distance: float = absf(value - SCALE_PRESETS[index])
		if candidate_distance < distance:
			distance = candidate_distance
			best = index
	return best

func _nearest_sharpness(value: float) -> int:
	var best := 0
	var distance := INF
	for index in SHARPNESS_PRESETS.size():
		var candidate_distance: float = absf(value - SHARPNESS_PRESETS[index])
		if candidate_distance < distance:
			distance = candidate_distance
			best = index
	return best

func _create_status_overlay() -> void:
	_status_layer = CanvasLayer.new()
	_status_layer.layer = 127
	_status_layer.visible = false
	add_child(_status_layer)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.position = Vector2(-470, 16)
	panel.size = Vector2(450, 80)
	_status_layer.add_child(panel)
	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 18)
	panel.add_child(_status_label)

func _show_status() -> void:
	if not is_instance_valid(_status_layer):
		return
	var mode_name := "Bilinear"
	if scaling_mode == Viewport.SCALING_3D_MODE_FSR:
		mode_name = "FSR 1.0"
	elif scaling_mode == Viewport.SCALING_3D_MODE_FSR2:
		mode_name = "OptiScaler"
	_status_label.text = "%s | %s | %.0f %% | %s\nMotion Vektoren: %s" % [mode_name, PRESET_NAMES[_preset_index], render_scale * 100.0, SHARPNESS_NAMES[_sharpness_index], "AN" if _motion_vectors_visible else "AUS"]
	_status_layer.visible = true
	_status_hide_timer = 4.0

func set_mode(value: int) -> void:
	if value < DisplayMode.FULLSCREEN or value > DisplayMode.WINDOWED:
		return
	if value == current_mode:
		return
	var window := get_window()
	if current_mode == DisplayMode.WINDOWED and NATIVE_WINDOW.can_manage(window):
		_window_size = window.size
		_window_position = window.position
		_window_rect_saved = true
	current_mode = value as DisplayMode
	_apply()
	_save()
	mode_changed.emit(current_mode)

func set_resolution(value: Vector2i) -> void:
	if not WINDOW_RESOLUTIONS.has(value):
		return
	_window_size = value
	_window_rect_saved = false
	if current_mode == DisplayMode.WINDOWED:
		_apply()
	_save()
	quality_changed.emit()

func set_render_scale(value: float) -> void:
	render_scale = clampf(value, 0.5, 1.0)
	_preset_index = _nearest_preset(render_scale)
	_apply_scaling()
	_save()
	quality_changed.emit()

func get_settings() -> Dictionary:
	return {"mode": current_mode, "resolution": _window_size, "render_scale": render_scale, "vsync_enabled": vsync_enabled}

func apply_settings(settings: Dictionary) -> void:
	var next_mode := int(settings.get("mode", current_mode))
	if next_mode < DisplayMode.FULLSCREEN or next_mode > DisplayMode.WINDOWED:
		return
	var next_resolution: Vector2i = settings.get("resolution", _window_size)
	if not WINDOW_RESOLUTIONS.has(next_resolution) and next_resolution != _window_size:
		return
	var window := get_window()
	if current_mode == DisplayMode.WINDOWED and NATIVE_WINDOW.can_manage(window):
		_window_position = window.position
		_window_rect_saved = next_resolution == _window_size
	if next_resolution != _window_size:
		_window_rect_saved = false
	var mode_was_changed := next_mode != current_mode
	current_mode = next_mode as DisplayMode
	_window_size = next_resolution
	render_scale = clampf(float(settings.get("render_scale", render_scale)), 0.5, 1.0)
	_preset_index = _nearest_preset(render_scale)
	_sharpness_index = _nearest_sharpness(fsr_sharpness)
	vsync_enabled = bool(settings.get("vsync_enabled", vsync_enabled))
	_apply_scaling()
	_apply()
	_save()
	if mode_was_changed:
		mode_changed.emit(current_mode)
	quality_changed.emit()

func _save() -> void:
	var config := ConfigFile.new()
	config.set_value("display", "mode", current_mode)
	config.set_value("display", "window_size", _window_size)
	config.set_value("display", "render_scale", render_scale)
	config.set_value("display", "vsync_enabled", vsync_enabled)
	config.set_value("fsr", "version", 2)
	config.set_value("fsr", "scaling_mode", scaling_mode)
	config.set_value("fsr", "sharpness", fsr_sharpness)
	config.save(SETTINGS_PATH)

func _apply() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var window := get_window()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED, window.get_window_id())
	if not NATIVE_WINDOW.can_manage(window):
		return
	window.borderless = false
	if current_mode == DisplayMode.FULLSCREEN:
		window.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
	elif current_mode == DisplayMode.BORDERLESS:
		window.mode = Window.MODE_FULLSCREEN
	else:
		window.mode = Window.MODE_WINDOWED
		var usable := DisplayServer.screen_get_usable_rect(window.current_screen)
		var maximum := Vector2i(maxi(640, usable.size.x - 60), maxi(360, usable.size.y - 80))
		window.size = Vector2i(clampi(_window_size.x, 640, maximum.x), clampi(_window_size.y, 360, maximum.y))
		window.position = _window_position if _window_rect_saved and usable.encloses(Rect2i(_window_position, window.size)) else usable.position + Vector2i(Vector2(usable.size - window.size) * 0.5)
	NATIVE_WINDOW.grab.call_deferred(self)
