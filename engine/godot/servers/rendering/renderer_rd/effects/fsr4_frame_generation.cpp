/**************************************************************************/
/*  fsr4_frame_generation.cpp                                             */
/**************************************************************************/
/*                         This file is part of:                          */
/*                             GODOT ENGINE                               */
/*                        https://godotengine.org                         */
/**************************************************************************/

#include "fsr4_frame_generation.h"

#ifdef FSR4_ENABLED

#include "FidelityFX/api/include/vk/ffx_api_vk.h"

using namespace RendererRD;

FSR4FrameGeneration *FSR4FrameGeneration::singleton = nullptr;

FSR4FrameGeneration *FSR4FrameGeneration::get_singleton() {
	if (singleton == nullptr) {
		singleton = memnew(FSR4FrameGeneration);
	}
	return singleton;
}

FSR4FrameGeneration::FSR4FrameGeneration() {
	wchar_t module_path[MAX_PATH] = {};
	const DWORD length = GetModuleFileNameW(nullptr, module_path, MAX_PATH);
	if (length == 0 || length >= MAX_PATH) {
		return;
	}
	wchar_t *last_separator = wcsrchr(module_path, L'\\');
	if (last_separator == nullptr) {
		return;
	}
	last_separator[1] = L'\0';
	wcscat_s(module_path, L"amd_fidelityfx_loader_vk.dll");
	loader_module = LoadLibraryW(module_path);
	if (loader_module == nullptr) {
		return;
	}

	create_context = (PfnFfxCreateContext)GetProcAddress(loader_module, "ffxCreateContext");
	destroy_context = (PfnFfxDestroyContext)GetProcAddress(loader_module, "ffxDestroyContext");
	configure = (PfnFfxConfigure)GetProcAddress(loader_module, "ffxConfigure");
	dispatch = (PfnFfxDispatch)GetProcAddress(loader_module, "ffxDispatch");
	api_available = create_context != nullptr && destroy_context != nullptr && configure != nullptr && dispatch != nullptr;
}

FSR4FrameGeneration::~FSR4FrameGeneration() {
	clear_swapchain();
	if (loader_module != nullptr) {
		FreeLibrary(loader_module);
	}
}

void FSR4FrameGeneration::set_swapchain(void *p_swapchain_context, VkSwapchainKHR p_swapchain, VkDevice p_device, VkPhysicalDevice p_physical_device, PFN_vkGetDeviceProcAddr p_device_proc_addr, Size2i p_display_size, VkFormat p_backbuffer_format) {
	if (swapchain_context != nullptr && swapchain_context != p_swapchain_context) {
		clear_swapchain();
	}
	swapchain_context = p_swapchain_context;
	swapchain = p_swapchain;
	device = p_device;
	physical_device = p_physical_device;
	device_proc_addr = p_device_proc_addr;
	display_size = p_display_size;
	backbuffer_format = p_backbuffer_format;
	configure_failed = false;
	print_line(vformat("FSR4 FG: Swapchain registriert (%dx%d).", display_size.x, display_size.y));
}

void FSR4FrameGeneration::clear_swapchain() {
	if (context != nullptr && destroy_context != nullptr) {
		destroy_context(&context, nullptr);
	}
	context = nullptr;
	swapchain_context = nullptr;
	swapchain = VK_NULL_HANDLE;
	enabled = false;
	configure_failed = false;
	frame_id = 0;
}

void FSR4FrameGeneration::set_enabled(bool p_enabled) {
	if (enabled == p_enabled) {
		return;
	}
	enabled = p_enabled;
	if (context != nullptr) {
		_configure();
	}
}

bool FSR4FrameGeneration::_ensure_context(Size2i p_render_size) {
	if (context != nullptr) {
		return true;
	}
	if (!api_available || swapchain_context == nullptr || swapchain == VK_NULL_HANDLE || device == VK_NULL_HANDLE || physical_device == VK_NULL_HANDLE || device_proc_addr == nullptr || backbuffer_format == VK_FORMAT_UNDEFINED) {
		return false;
	}

	ffxCreateBackendVKDesc backend_desc = {};
	backend_desc.header.type = FFX_API_CREATE_CONTEXT_DESC_TYPE_BACKEND_VK;
	backend_desc.deviceContext.vkDevice = device;
	backend_desc.deviceContext.vkPhysicalDevice = physical_device;
	backend_desc.deviceContext.vkDeviceProcAddr = device_proc_addr;

	ffxCreateContextDescFrameGenerationVersion version_desc = {};
	version_desc.header.type = FFX_API_CREATE_CONTEXT_DESC_TYPE_FRAMEGENERATION_VERSION;
	version_desc.version = FFX_FRAMEGENERATION_VERSION;
	backend_desc.header.pNext = &version_desc.header;

	ffxCreateContextDescFrameGeneration create_desc = {};
	create_desc.header.type = FFX_API_CREATE_CONTEXT_DESC_TYPE_FRAMEGENERATION;
	create_desc.header.pNext = &backend_desc.header;
	create_desc.flags = FFX_FRAMEGENERATION_ENABLE_DEPTH_INVERTED;
	create_desc.displaySize = { (uint32_t)display_size.x, (uint32_t)display_size.y };
	create_desc.maxRenderSize = { (uint32_t)p_render_size.x, (uint32_t)p_render_size.y };
	create_desc.backBufferFormat = ffxApiGetSurfaceFormatVK(backbuffer_format);

	const ffxReturnCode_t result = create_context(&context, &create_desc.header, nullptr);
	if (result != FFX_API_RETURN_OK || context == nullptr) {
		ERR_PRINT(vformat("FSR4 FG: Kontext konnte nicht erstellt werden (%d).", result));
		context = nullptr;
		return false;
	}
	print_line("FSR4 FG: Frame Generation 4.0.2 aktiv.");
	return true;
}

bool FSR4FrameGeneration::_configure() {
	if (context == nullptr) {
		return false;
	}

	ffxConfigureDescFrameGeneration config_desc = {};
	config_desc.header.type = FFX_API_CONFIGURE_DESC_TYPE_FRAMEGENERATION;
	config_desc.swapChain = (void *)swapchain;
	config_desc.presentCallback = nullptr;
	config_desc.presentCallbackUserContext = nullptr;
	config_desc.frameGenerationCallback = _frame_generation_callback;
	config_desc.frameGenerationCallbackUserContext = this;
	config_desc.frameGenerationEnabled = enabled;
	config_desc.allowAsyncWorkloads = false;
	config_desc.HUDLessColor = {};
	config_desc.flags = 0;
	config_desc.onlyPresentGenerated = false;
	config_desc.generationRect = { 0, 0, display_size.x, display_size.y };
	config_desc.frameID = frame_id;

	const ffxReturnCode_t result = configure(&context, &config_desc.header);
	if (result != FFX_API_RETURN_OK) {
		if (!configure_failed) {
			ERR_PRINT(vformat("FSR4 FG: Konfiguration fehlgeschlagen (%d).", result));
		}
		configure_failed = true;
		return false;
	}
	configure_failed = false;
	return true;
}

FfxApiResource FSR4FrameGeneration::_resource(RID p_rid, uint32_t p_state) const {
	FfxApiResource resource = {};
	if (p_rid.is_null()) {
		return resource;
	}

	RenderingDevice *rd = RD::get_singleton();
	const RD::TextureFormat format = rd->texture_get_format(p_rid);
	resource.resource = (void *)rd->get_driver_resource(RD::DRIVER_RESOURCE_TEXTURE, p_rid);
	resource.state = p_state;
	resource.description.type = FFX_API_RESOURCE_TYPE_TEXTURE2D;
	resource.description.format = ffxApiGetSurfaceFormatVK((VkFormat)rd->get_driver_resource(RD::DRIVER_RESOURCE_TEXTURE_DATA_FORMAT, p_rid));
	resource.description.width = format.width;
	resource.description.height = format.height;
	resource.description.depth = format.depth;
	resource.description.mipCount = format.mipmaps;
	resource.description.usage = FFX_API_RESOURCE_USAGE_READ_ONLY;
	if (format.usage_bits & RD::TEXTURE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT) {
		resource.description.usage |= FFX_API_RESOURCE_USAGE_DEPTHTARGET;
	}
	return resource;
}

ffxReturnCode_t FSR4FrameGeneration::_frame_generation_callback(ffxDispatchDescFrameGeneration *p_params, void *p_user_context) {
	FSR4FrameGeneration *self = (FSR4FrameGeneration *)p_user_context;
	ERR_FAIL_NULL_V(self, FFX_API_RETURN_ERROR_PARAMETER);
	ERR_FAIL_NULL_V(self->context, FFX_API_RETURN_ERROR_PARAMETER);
	return self->dispatch(&self->context, &p_params->header);
}

bool FSR4FrameGeneration::prepare(RID p_depth, RID p_velocity, Size2i p_render_size, Vector2 p_jitter, float p_delta_time, bool p_reset, float p_z_near, float p_z_far, float p_fovy, const Transform3D &p_camera_transform) {
	if (!enabled || !has_swapchain() || p_depth.is_null() || p_velocity.is_null()) {
		return false;
	}
	if (!_ensure_context(p_render_size) || !_configure()) {
		return false;
	}

	const uint64_t command_buffer = RD::get_singleton()->get_driver_resource(RD::DRIVER_RESOURCE_COMMAND_BUFFER);
	ERR_FAIL_COND_V(command_buffer == 0, false);

	Vector3 forward = -p_camera_transform.basis.rows[2].normalized();
	Vector3 up = p_camera_transform.basis.rows[1].normalized();
	Vector3 right = p_camera_transform.basis.rows[0].normalized();
	Vector3 position = p_camera_transform.origin;

	ffxDispatchDescFrameGenerationPrepareV2 prepare_desc = {};
	prepare_desc.header.type = FFX_API_DISPATCH_DESC_TYPE_FRAMEGENERATION_PREPARE_V2;
	prepare_desc.frameID = frame_id;
	prepare_desc.flags = 0;
	prepare_desc.commandList = (void *)command_buffer;
	prepare_desc.renderSize = { (uint32_t)p_render_size.x, (uint32_t)p_render_size.y };
	prepare_desc.jitterOffset = { p_jitter.x, p_jitter.y };
	prepare_desc.motionVectorScale = { (float)p_render_size.x, (float)p_render_size.y };
	prepare_desc.frameTimeDelta = p_delta_time;
	prepare_desc.reset = p_reset || frame_id == 0;
	prepare_desc.cameraNear = p_z_near;
	prepare_desc.cameraFar = p_z_far;
	prepare_desc.cameraFovAngleVertical = p_fovy;
	prepare_desc.viewSpaceToMetersFactor = 1.0f;
	prepare_desc.depth = _resource(p_depth, FFX_API_RESOURCE_STATE_PIXEL_COMPUTE_READ);
	prepare_desc.motionVectors = _resource(p_velocity, FFX_API_RESOURCE_STATE_PIXEL_COMPUTE_READ);
	prepare_desc.cameraPosition[0] = position.x;
	prepare_desc.cameraPosition[1] = position.y;
	prepare_desc.cameraPosition[2] = position.z;
	prepare_desc.cameraUp[0] = up.x;
	prepare_desc.cameraUp[1] = up.y;
	prepare_desc.cameraUp[2] = up.z;
	prepare_desc.cameraRight[0] = right.x;
	prepare_desc.cameraRight[1] = right.y;
	prepare_desc.cameraRight[2] = right.z;
	prepare_desc.cameraForward[0] = forward.x;
	prepare_desc.cameraForward[1] = forward.y;
	prepare_desc.cameraForward[2] = forward.z;

	const ffxReturnCode_t result = dispatch(&context, &prepare_desc.header);
	ERR_FAIL_COND_V_MSG(result != FFX_API_RETURN_OK, false, vformat("FSR4 FG: Prepare fehlgeschlagen (%d).", result));
	frame_id++;
	return true;
}

#endif // FSR4_ENABLED
