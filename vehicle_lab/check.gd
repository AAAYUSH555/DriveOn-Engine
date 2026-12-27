extends SceneTree

const Rig = preload("res://rig.gd")
var errors := 0

func _initialize() -> void:
	call_deferred("run")

func require(ok: bool, label: String, values: Variant) -> void:
	if not ok:
		errors += 1
	print("PASS " if ok else "FAIL ", label, " ", values)

func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var cars: Array[DriveOnVehicle3D] = []
	for i in 7:
		var x := i * 35.0
		var pitch := 0.1 if i == 5 else 0.0
		Rig.block(world, Vector3(x, -0.5, 0), Vector3(32, 1, 300), 0.19 if i == 1 else 1.0, pitch)
		cars.append(Rig.vehicle(world, Vector3(x, 0.84, 0)))
	var dry := cars[0]
	var loose := cars[1]
	var step := cars[2]
	var air := cars[3]
	var turn := cars[4]
	var hill := cars[5]
	var reverse := cars[6]
	Rig.block(world, Vector3(70 - 0.83, 0.06, -1.39), Vector3(0.75, 0.12, 0.95))
	air.position.y = 5.5
	air.set_drivetrain(360, 13.5, 0)
	air.set_inputs(0.85, 0, 0, 0)
	hill.set_inputs(0, 1, 0, 0)
	for tick in 52: await physics_frame
	var a: Dictionary = air.get_wheel_state(2)
	var front: Dictionary = air.get_wheel_state(0)
	require(not a.contact and a.speed_rad_s > 5 and absf(front.speed_rad_s) < 0.001 and absf(air.linear_velocity.z) < 0.01, "rear drive airborne", [front.speed_rad_s,a.speed_rad_s,air.linear_velocity.z])
	air.set_inputs(0, 0, 0, 0)
	for tick in 28: await physics_frame
	var coast: float = air.get_wheel_state(2).speed_rad_s
	require(coast > a.speed_rad_s * 0.90 and coast <= a.speed_rad_s, "rotor coasts", coast)
	air.set_inputs(0, 1, 0, 0)
	for tick in 30: await physics_frame
	require(absf(air.get_wheel_state(2).speed_rad_s) < 0.1 and not air.get_wheel_state(2).contact, "air brake stops wheel", air.get_wheel_state(2).speed_rad_s)
	for tick in 260: await physics_frame
	var total := 0.0
	var spin := 0.0
	var contact := 0
	for i in 4:
		total += dry.get_wheel_state(i).load_n
		spin = maxf(spin, absf(dry.get_wheel_state(i).speed_rad_s))
		if air.get_wheel_state(i).contact: contact += 1
	require(absf(total - dry.mass * 9.8) < 150 and spin < 0.03, "static load N and spin", [total,spin])
	require(absf(dry.get_wheel_pose(0).origin.y + dry.position.y - dry.get_wheel_state(0).loaded_radius_m) < 0.01 and dry.get_wheel_state(0).loaded_radius_m < 0.4, "loaded hub height", dry.position.y + dry.get_wheel_pose(0).origin.y)
	require(contact == 4 and absf(air.linear_velocity.y) < 0.15, "landing", [contact,air.position.y,air.linear_velocity.y])
	var delta: float = step.get_wheel_state(0).compression_m - step.get_wheel_state(1).compression_m
	require(delta > 0.025 and step.get_wheel_state(0).contact, "one-wheel articulation", delta)
	var slope_start := hill.position.z
	for car in [dry,loose,turn,reverse]: car.set_inputs(0.8, 0, 0, 0)
	reverse.set_drivetrain(360, -10, 0.5)
	turn.set_inputs(0.60, 0, 0.55, 0)
	for tick in 180: await physics_frame
	var dry_v := -dry.linear_velocity.z
	var loose_v := -loose.linear_velocity.z
	require(dry_v > 4 and loose_v > 0.2 and dry_v > 1.35 * loose_v, "dry vs loose m/s", [dry_v,loose_v])
	require(reverse.linear_velocity.z > 2, "reverse", reverse.linear_velocity.z)
	require(turn.position.x < 139.7 and turn.rotation.y > 0.10, "left steering", [turn.position.x,turn.rotation.y])
	var p := dry.position.z
	dry.set_inputs(0, 1, 0, 0)
	for tick in 245: await physics_frame
	require(dry.linear_velocity.length() < 0.12 and p - dry.position.z > 0.1, "brake distance and speed", [p-dry.position.z,dry.linear_velocity.length()])
	require(absf(hill.position.z-slope_start) < 0.004, "braked 10 percent grade drift", hill.position.z-slope_start)
	dry.reset_wheels()
	require(dry.get_engine_rpm() == 850 and not dry.get_wheel_state(1).contact, "reset", dry.get_engine_rpm())
	print("VEHICLE_CHECK_DONE failures=",errors)
	quit(1 if errors else 0)
