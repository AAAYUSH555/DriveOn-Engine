extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var bed := preload("res://mud.gd").new()
	root.add_child(bed)
	for i in 8: await process_frame
	for mode in ["rain","sun","settled"]:
		var samples: Array[int] = []
		for rep in 12:
			bed.set_soil_preset(0 if mode == "rain" else 1)
			bed.sync_water()
			if mode == "settled":
				for i in 25: bed.weather_step(2.4,false,1)
			for i in 32:
				await process_frame
				var begin := Time.get_ticks_usec()
				bed.weather_step(0.2,mode=="rain",1)
				var elapsed := Time.get_ticks_usec()-begin
				if rep > 1: samples.append(elapsed)
		samples.sort()
		print("%s idle 5Hz, n=%d CPU us per update median=%d p95=%d mean=%.2f amortized us/120Hz tick=%.3f" % [mode,samples.size(),samples[160],samples[303],float(samples.reduce(func(a,b):return a+b))/samples.size(),float(samples.reduce(func(a,b):return a+b))/samples.size()/24.0])
	print("collision revisions ",bed.get_revision())
	quit()
