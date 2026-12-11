extends SceneTree
func _init():
    var keys := ["rendering/mesh_lod/lod_change_threshold_pixels", "rendering/occlusion_culling/use_occlusion_culling", "rendering/rendering_method", "rendering/rendering_method.mobile", "rendering/textures/vram_compression/import_etc2_astc", "rendering/lights_and_shadows", "rendering/environment", "display/window/handheld/orientation", "application/config/features"]
    for k in keys:
        print(k, " exists=", ProjectSettings.has_setting(k))
    quit()
