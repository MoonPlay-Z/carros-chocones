extends SceneTree
func _init():
    var keys := ["renderer/rendering_method", "renderer/rendering_method.mobile", "renderer/rendering_method.web", "rendering/mesh_lod/lod_change_threshold_pixels", "rendering/mesh_lod/lod_change_threshold", "rendering/mesh_lod/lod_change_threshold_px", "rendering/mesh_lod/lod_change_threshold_pixels", "rendering/camera/frustum_culling", "rendering/occlusion_culling/use_occlusion_culling"]
    for k in keys:
        print(k, " exists=", ProjectSettings.has_setting(k))
    print("mesh_lod keys:")
    for p in ProjectSettings.get_property_list():
        var name: String = p.name
        if name.begins_with("rendering/mesh_lod") or name.begins_with("renderer/rendering_method"):
            print(name)
    quit()
