/**************************************************************************/
/*  fsr4.cpp                                                              */
/**************************************************************************/
/*                         This file is part of:                          */
/*                             GODOT ENGINE                               */
/*                        https://godotengine.org                         */
/**************************************************************************/

#include "fsr4.h"

#ifdef FSR4_ENABLED

#include "../storage_rd/material_storage.h"
#include "core/os/os.h"

#include "FidelityFX/api/include/vk/ffx_api_vk.h"

using namespace RendererRD;

FSR4Context::~FSR4Context() {
	if (context != nullptr && destroy_context != nullptr) {
		destroy_context(&context, nullptr);
	}
}

FSR4Effect::FSR4Effect() {
	wchar_t module_path[MAX_PATH] = {};
	const DWORD length = GetModuleFileNameW(nullptr, module_path, MAX_PATH);
	ERR_FAIL_COND(length == 0 || length >= MAX_PATH);
	wchar_t *last_separator = wcsrchr(module_path, L'\\');
	ERR_FAIL_NULL(last_separator);
	last_separator[1] = L'\0';
	wcscat_s(module_path, L"amd_fidelityfx_loader_vk.dll");

	loader_module = LoadLibraryW(module_path);
	if (loader_module == nullptr) {
		print_error("FSR4: amd_fidelityfx_loader_vk.dll konnte nicht neben der Engine geladen werden.");
		return;
	}

	ffx_create_context = (PfnFfxCreateContext)GetProcAddress(loader_module, "ffxCreateContext");
	ffx_destroy_context = (PfnFfxDestroyContext)GetProcAddress(loader_module, "ffxDestroyContext");
	ffx_configure = (PfnFfxConfigure)GetProcAddress(loader_module, "ffxConfigure");
	ffx_dispatch = (PfnFfxDispatch)GetProcAddress(loader_module, "ffxDispatch");
	ffx_query = (PfnFfxQuery)GetProcAddress(loader_module, "ffxQuery");
	api_available = ffx_create_context != nullptr && ffx_destroy_context != nullptr && ffx_configure != nullptr && ffx_dispatch != nullptr && ffx_query != nullptr;
	ERR_FAIL_COND(!api_available);

	print_line("FSR4: AMD FidelityFX API 2.4 geladen.");
}

FSR4Effect::~FSR4Effect() {
	if (loader_module != nullptr) {
		FreeLibrary(loader_module);
	}
}

FSR4Context *FSR4Effect::create_context(Size2i p_internal_size, Size2i p_target_size) {
	FSR4Context *context = memnew(FSR4Context);
	context->internal_size = p_internal_size;
	context->target_size = p_target_size;
	context->destroy_context = ffx_destroy_context;

	if (!api_available || RD::get_singleton()->get_device_driver() == nullptr) {
		return context;
	}

	ffxCreateBackendVKDesc backend_desc = {};
	backend_desc.header.type = FFX_API_CREATE_CONTEXT_DESC_TYPE_BACKEND_VK;
	backend_desc.deviceContext.vkDevice = (VkDevice)RD::get_singleton()->get_driver_resource(RD::DRIVER_RESOURCE_LOGICAL_DEVICE);
	backend_desc.deviceContext.vkPhysicalDevice = (VkPhysicalDevice)RD::get_singleton()->get_driver_resource(RD::DRIVER_RESOURCE_PHYSICAL_DEVICE);
	HMODULE vulkan_module = GetModuleHandleW(L"vulkan-1.dll");
	ERR_FAIL_NULL_V(vulkan_module, context);
	backend_desc.deviceContext.vkDeviceProcAddr = (PFN_vkGetDeviceProcAddr)GetProcAddress(vulkan_module, "vkGetDeviceProcAddr");
	ERR_FAIL_NULL_V(backend_desc.deviceContext.vkDeviceProcAddr, context);

	ffxCreateContextDescUpscaleVersion version_desc = {};
	version_desc.header.type = FFX_API_CREATE_CONTEXT_DESC_TYPE_UPSCALE_VERSION;
	version_desc.version = FFX_UPSCALER_VERSION;
	backend_desc.header.pNext = &version_desc.header;

	ffxCreateContextDescUpscale create_desc = {};
	create_desc.header.type = FFX_API_CREATE_CONTEXT_DESC_TYPE_UPSCALE;
	create_desc.header.pNext = &backend_desc.header;
	create_desc.flags = FFX_UPSCALE_ENABLE_HIGH_DYNAMIC_RANGE | FFX_UPSCALE_ENABLE_DEPTH_INVERTED | FFX_UPSCALE_ENABLE_AUTO_EXPOSURE;
	create_desc.maxRenderSize = { (uint32_t)p_internal_size.x, (uint32_t)p_internal_size.y };
	create_desc.maxUpscaleSize = { (uint32_t)p_target_size.x, (uint32_t)p_target_size.y };
	create_desc.fpMessage = [](uint32_t p_type, const wchar_t *p_message) {
		ERR_PRINT(vformat("FSR4 %d: %ls", p_type, p_message ? p_message : L""));
	};

	const ffxReturnCode_t result = ffx_create_context(&context->context, &create_desc.header, nullptr);
	context->active = result == FFX_API_RETURN_OK && context->context != nullptr;
	ERR_FAIL_COND_V_MSG(!context->active, context, vformat("FSR4: Kontext konnte nicht erstellt werden (%d).", result));

	float velocity_factor = 0.9f;
	float min_disocclusion_accumulation = 0.0f;
	const String velocity_env = OS::get_singleton()->get_environment("EVENTLOCATION_FSR4_VELOCITY_FACTOR");
	const String disocc_env = OS::get_singleton()->get_environment("EVENTLOCATION_FSR4_MIN_DISOCC");
	if (!velocity_env.is_empty()) {
		velocity_factor = CLAMP(velocity_env.to_float(), 0.0f, 1.0f);
	}
	if (!disocc_env.is_empty()) {
		min_disocclusion_accumulation = CLAMP(disocc_env.to_float(), -1.0f, 1.0f);
	}
	auto configure_key = [&](uint64_t p_key, float p_value) {
		ffxConfigureDescUpscaleKeyValue key_desc = {};
		key_desc.header.type = FFX_API_CONFIGURE_DESC_TYPE_UPSCALE_KEYVALUE;
		key_desc.key = p_key;
		key_desc.ptr = &p_value;
		return ffx_configure(&context->context, &key_desc.header);
	};
	configure_key(FFX_API_CONFIGURE_UPSCALE_KEY_FVELOCITYFACTOR, velocity_factor);
	configure_key(FFX_API_CONFIGURE_UPSCALE_KEY_FMINDISOCCLUSIONACCUMULATION, min_disocclusion_accumulation);

	print_line(vformat("FSR4: Upscaling 4.1.2 aktiv (%dx%d -> %dx%d, velocity=%.2f, disocc=%.2f).", p_internal_size.x, p_internal_size.y, p_target_size.x, p_target_size.y, velocity_factor, min_disocclusion_accumulation));
	return context;
}

FfxApiResource FSR4Effect::_resource(RID p_rid, uint32_t p_state) const {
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
	if (format.usage_bits & RD::TEXTURE_USAGE_COLOR_ATTACHMENT_BIT) {
		resource.description.usage |= FFX_API_RESOURCE_USAGE_RENDERTARGET;
	}
	if (format.usage_bits & RD::TEXTURE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT) {
		resource.description.usage |= FFX_API_RESOURCE_USAGE_DEPTHTARGET;
	}
	if (format.usage_bits & RD::TEXTURE_USAGE_STORAGE_BIT) {
		resource.description.usage |= FFX_API_RESOURCE_USAGE_UAV;
	}
	return resource;
}

void FSR4Effect::_fallback_copy(const Parameters &p_params) {
	RD::get_singleton()->texture_copy(p_params.color, p_params.output, Vector3(), Vector3(), Vector3(p_params.context->internal_size.x, p_params.context->internal_size.y, 1), 0, 0, 0, 0);
	FSR4FrameGeneration::get_singleton()->set_enabled(false);
}

void FSR4Effect::upscale(const Parameters &p_params) {
	ERR_FAIL_NULL(p_params.context);
	if (!p_params.context->active) {
		_fallback_copy(p_params);
		return;
	}

	const uint64_t command_buffer = RD::get_singleton()->get_driver_resource(RD::DRIVER_RESOURCE_COMMAND_BUFFER);
	ERR_FAIL_COND(command_buffer == 0);

	ffxDispatchDescUpscale dispatch_desc = {};
	dispatch_desc.header.type = FFX_API_DISPATCH_DESC_TYPE_UPSCALE;
	dispatch_desc.commandList = (void *)command_buffer;
	dispatch_desc.color = _resource(p_params.color, FFX_API_RESOURCE_STATE_PIXEL_COMPUTE_READ);
	dispatch_desc.depth = _resource(p_params.depth, FFX_API_RESOURCE_STATE_PIXEL_COMPUTE_READ);
	dispatch_desc.motionVectors = _resource(p_params.velocity, FFX_API_RESOURCE_STATE_PIXEL_COMPUTE_READ);
	dispatch_desc.output = _resource(p_params.output, FFX_API_RESOURCE_STATE_UNORDERED_ACCESS);
	dispatch_desc.jitterOffset = { p_params.jitter.x, p_params.jitter.y };
	dispatch_desc.motionVectorScale = { (float)p_params.internal_size.x, (float)p_params.internal_size.y };
	dispatch_desc.renderSize = { (uint32_t)p_params.internal_size.x, (uint32_t)p_params.internal_size.y };
	dispatch_desc.upscaleSize = { (uint32_t)p_params.context->target_size.x, (uint32_t)p_params.context->target_size.y };
	dispatch_desc.enableSharpening = p_params.sharpness > 1e-6f;
	dispatch_desc.sharpness = p_params.sharpness;
	dispatch_desc.frameTimeDelta = p_params.delta_time;
	dispatch_desc.preExposure = 1.0f;
	dispatch_desc.reset = p_params.reset_accumulation;
	dispatch_desc.cameraNear = p_params.z_near;
	dispatch_desc.cameraFar = p_params.z_far;
	dispatch_desc.cameraFovAngleVertical = p_params.fovy;
	dispatch_desc.viewSpaceToMetersFactor = 1.0f;

	const ffxReturnCode_t result = ffx_dispatch(&p_params.context->context, &dispatch_desc.header);
	ERR_FAIL_COND_MSG(result != FFX_API_RETURN_OK, vformat("FSR4: Dispatch fehlgeschlagen (%d).", result));

	FSR4FrameGeneration::get_singleton()->set_enabled(true);
	FSR4FrameGeneration::get_singleton()->prepare(p_params.depth, p_params.velocity, p_params.internal_size, p_params.jitter, p_params.delta_time, p_params.reset_accumulation, p_params.z_near, p_params.z_far, p_params.fovy, p_params.camera_transform);
}

#endif // FSR4_ENABLED
