extends RefCounted

static func vehicle(parent: Node, pos: Vector3) -> DriveOnVehicle3D:
	var car := DriveOnVehicle3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.44, 0.54, 3.74)
	col.shape = box
	car.add_child(col)
	car.position = pos
	car.inertia = Vector3(2700, 3150, 950)
	car.continuous_cd = true
	parent.add_child(car)
	return car

static func block(parent: Node, center: Vector3, size: Vector3, mu := 1.0, pitch := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	body.set_meta("tyre_grip", mu)
	body.position = center
	body.rotation.x = pitch
	parent.add_child(body)
	return body
