/**************************************************************************/
/*  fsr4.h                                                                */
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
#include "FidelityFX/upscalers/include/ffx_upscale.h"

#include "fsr4_frame_generation.h"

namespace RendererRD {

class FSR4Context {
public:
	ffxContext context = nullptr;
	PfnFfxDestroyContext destroy_context = nullptr;
	Size2i internal_size;
	Size2i target_size;
	bool active = false;

	~FSR4Context();
};

class FSR4Effect {
public:
	struct Parameters {
		FSR4Context *context = nullptr;
		Size2i internal_size;
		RID color;
		RID depth;
		RID velocity;
		RID output;
		float z_near = 0.0f;
		float z_far = 0.0f;
		float fovy = 0.0f;
		Vector2 jitter;
		float delta_time = 0.0f;
		float sharpness = 0.0f;
		bool reset_accumulation = false;
		Transform3D camera_transform;
	};

	FSR4Effect();
	~FSR4Effect();
	FSR4Context *create_context(Size2i p_internal_size, Size2i p_target_size);
	void upscale(const Parameters &p_params);

private:
	HMODULE loader_module = nullptr;
	PfnFfxCreateContext ffx_create_context = nullptr;
	PfnFfxDestroyContext ffx_destroy_context = nullptr;
	PfnFfxConfigure ffx_configure = nullptr;
	PfnFfxDispatch ffx_dispatch = nullptr;
	PfnFfxQuery ffx_query = nullptr;
	bool api_available = false;

	FfxApiResource _resource(RID p_rid, uint32_t p_state) const;
	void _fallback_copy(const Parameters &p_params);
};

} // namespace RendererRD

#endif // FSR4_ENABLED
