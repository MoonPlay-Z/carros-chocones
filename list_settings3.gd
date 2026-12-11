extends SceneTree
func _init():
    for p in ProjectSettings.get_property_list():
        var name: String = p.name
        if name.contains("rendering_method") or name.contains("renderer/rendering"):
            print(name)
    quit()
