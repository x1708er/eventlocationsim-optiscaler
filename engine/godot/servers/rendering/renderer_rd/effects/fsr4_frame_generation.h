/**************************************************************************/
/*  fsr4_frame_generation.h                                               */
/**************************************************************************/
/*                         This file is part of:                          */
/*                             GODOT ENGINE                               */
/*                        https://godotengine.org                         */
/**************************************************************************/

#pragma once

#ifdef FSR4_ENABLED

#include <windows.h>

#include "drivers/vulkan/godot_vulkan.h"
#include "servers/rendering/rendering_device.h"

#include "FidelityFX/api/include/ffx_api.h"
#include "FidelityFX/framegeneration/include/ffx_framegeneration.h"

namespace RendererRD {

class FSR4FrameGeneration {
public:
	static FSR4FrameGeneration *get_singleton();

	bool is_available() const { return api_available; }
	bool is_active() const { return context != nullptr; }
	bool has_swapchain() const { return swapchain_context != nullptr; }
	uint64_t get_frame_id() const { return frame_id; }

	void set_swapchain(void *p_swapchain_context, VkSwapchainKHR p_swapchain, VkDevice p_device, VkPhysicalDevice p_physical_device, PFN_vkGetDeviceProcAddr p_device_proc_addr, Size2i p_display_size, VkFormat p_backbuffer_format);
	void clear_swapchain();
	void set_enabled(bool p_enabled);
	bool prepare(RID p_depth, RID p_velocity, Size2i p_render_size, Vector2 p_jitter, float p_delta_time, bool p_reset, float p_z_near, float p_z_far, float p_fovy, const Transform3D &p_camera_transform);

private:
	static FSR4FrameGeneration *singleton;

	HMODULE loader_module = nullptr;
	PfnFfxCreateContext create_context = nullptr;
	PfnFfxDestroyContext destroy_context = nullptr;
	PfnFfxConfigure configure = nullptr;
	PfnFfxDispatch dispatch = nullptr;
	bool api_available = false;

	void *swapchain_context = nullptr;
	VkSwapchainKHR swapchain = VK_NULL_HANDLE;
	VkDevice device = VK_NULL_HANDLE;
	VkPhysicalDevice physical_device = VK_NULL_HANDLE;
	PFN_vkGetDeviceProcAddr device_proc_addr = nullptr;
	Size2i display_size;
	VkFormat backbuffer_format = VK_FORMAT_UNDEFINED;
	ffxContext context = nullptr;
	uint64_t frame_id = 0;
	bool enabled = false;
	bool configure_failed = false;

	FSR4FrameGeneration();
	~FSR4FrameGeneration();
	bool _ensure_context(Size2i p_render_size);
	bool _configure();
	FfxApiResource _resource(RID p_rid, uint32_t p_state) const;
	static ffxReturnCode_t _frame_generation_callback(ffxDispatchDescFrameGeneration *p_params, void *p_user_context);
};

} // namespace RendererRD

#endif // FSR4_ENABLED
