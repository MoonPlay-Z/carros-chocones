extends SceneTree

func aabb_intersects_frustum(aabb: AABB, planes: Array[Plane]) -> bool:
    for plane in planes:
        var n: Vector3 = plane.normal
        var positive: Vector3 = aabb.position
        if n.x >= 0.0:
            positive.x += aabb.size.x
        if n.y >= 0.0:
            positive.y += aabb.size.y
        if n.z >= 0.0:
            positive.z += aabb.size.z
        if not plane.is_point_over(positive):
            return false
    return true

func _init():
    var cam := Camera3D.new()
    root.add_child(cam)
    cam.near = 0.1
    cam.far = 100.0
    cam.fov = 90.0
    cam.look_at_from_position(Vector3.ZERO, Vector3(0, 0, -1), Vector3.UP)
    cam.make_current()

func _process(_delta: float) -> bool:
    var cam: Camera3D = root.get_child(0)
    var planes: Array[Plane] = cam.get_frustum()
    var inside := AABB(Vector3(-0.1, -0.1, -10.1), Vector3(0.2, 0.2, 0.2))
    var outside_left := AABB(Vector3(50.0, -0.1, -10.1), Vector3(0.2, 0.2, 0.2))
    var outside_right := AABB(Vector3(-50.1, -0.1, -10.1), Vector3(0.2, 0.2, 0.2))
    var outside_behind := AABB(Vector3(-0.1, -0.1, 9.9), Vector3(0.2, 0.2, 0.2))
    var spanning_edge := AABB(Vector3(-50.1, -0.1, -10.1), Vector3(50.0, 0.2, 0.2))
    print("planes=", planes.size())
    print("center_inside=", cam.is_position_in_frustum(inside.get_center()))
    print("inside=", aabb_intersects_frustum(inside, planes))
    print("outside_left=", aabb_intersects_frustum(outside_left, planes))
    print("outside_right=", aabb_intersects_frustum(outside_right, planes))
    print("outside_behind=", aabb_intersects_frustum(outside_behind, planes))
    print("spanning_edge=", aabb_intersects_frustum(spanning_edge, planes))
    quit()
    return true
