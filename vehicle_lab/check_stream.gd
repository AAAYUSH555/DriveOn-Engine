extends SceneTree

# Compare every streamed sample with a cold window at the same destination.
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var heights := PackedFloat32Array()
	var substrate := PackedByteArray()
	for z in 65:
		for x in 65:
			heights.append(0.125*x + sin(z*0.31) + cos((x-z)*0.46))
			substrate.append((x + 2*z) % 4)
	var bed := DriveOnMud3D.new()
	var cold := DriveOnMud3D.new()
	for node in [bed,cold]:
		root.add_child(node)
		node.configure_ground_lut(heights,substrate,Vector2i(65,65),Vector2(64,64),Vector2i(5,5),-1000.0)
	cold.position.y = -50.0
	bed.stream_ground(Vector3.ZERO)
	var ready_count := 0
	var mismatch := 0
	var jumps := 0
	for dest in [Vector2(3,0),Vector2(3,3),Vector2(0,0),Vector2(-3,3),
			Vector2(-3,0),Vector2(-6,0),Vector2(-3,-3),Vector2(0,0),
			Vector2(18,18),Vector2(-18,-18),Vector2(18,-12),Vector2.ZERO]:
		if jumps == 0 and dest.length() < 10.0:
			OS.delay_msec(35) # let the background worker finish in an unpaced test
		var p := Vector3(dest.x,0,dest.y)
		bed.stream_ground(p)
		if bed.get_stream_stats().y == 0:
			ready_count += 1
		elif bed.get_stream_stats().y == bed.get_grid_size().x*bed.get_grid_size().y:
			jumps += 1
		cold.stream_ground(Vector3(50,0,50))
		cold.stream_ground(p)
		if bed.get_window_center() != p or bed.get_base_heights() != cold.get_base_heights() or bed.get_moisture_map() != cold.get_moisture_map():
			mismatch += 1
	# Reconfigure and destroy with a job outstanding.
	bed.configure_ground_lut(heights,substrate,Vector2i(65,65),Vector2(64,64),Vector2i(7,7),-1000.0)
	bed.stream_ground(Vector3.RIGHT*3)
	bed.free()
	cold.free()
	print("STREAM prefetched=",ready_count," jumps=",jumps," mismatches=",mismatch)
	quit(0 if ready_count == 8 and jumps == 4 and mismatch == 0 else 1)
