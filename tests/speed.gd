extends "res://tests/look.gd"
## How fast the world draws on this machine's graphics card: tests/look.gd's scenes, walking and looking about,
## at each picture quality exactly as the game sets it. Needs a display. Close other games first.
## godot --path . --resolution 1920x1080 -s tests/speed.gd -- --out DIR [--scenes meadow,forest,base] [--levels 0,1,2,3] [--secs 6]
## Prints lines beginning "SPEED"; the milliseconds are for a whole frame, the graphics card's share and the processor's.

func _shoot(n: String, p: Array, out: String, stage := Callable()) -> void:
	var a := Args.parse()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for q: String in Args.one(a, "levels", "0,1,2,3").split(","):
		var level := int(q)
		# the same settings as Game._quality
		day.set_quality(level)
		var on := day.set_rays(level >= 2)
		view.set_rays(day.rays if on else null)
		root.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_4X][level]
		if view.grass_density != [0.35, 0.65, 1.0, 1.25][level]: view.set_grass([0.35, 0.65, 1.0, 1.25][level])
		await super(n, p, out, stage)
		DirAccess.rename_absolute("%s/%s.png" % [out, n], "%s/%s_q%d.png" % [out, n, level])
		var home := cam.position
		var yaw := cam.rotation.y
		var ms := PackedFloat32Array()
		var gpu := 0.0
		var cpu := 0.0
		var secs := float(Args.one(a, "secs", "6"))
		var begun := Time.get_ticks_usec()
		var last := begun
		var skip := 20  # shaders still settling in
		while last - begun < secs * 1e6 or ms.size() < 3:
			var k := (last - begun) / (secs * 1e6)
			cam.rotation.y = yaw + sin(k * TAU) * 1.2
			cam.position = home + Vector3(sin(yaw), 0, cos(yaw)) * -6.0 * sin(k * PI)
			cam.position.y = maxf(home.y, w.height(cam.position.x + view.ox, cam.position.z + view.oz) + 1.2)
			view.update(p[0], p[1], 1.0 / 60)
			await process_frame
			var now := Time.get_ticks_usec()
			if skip > 0 and now - begun < secs * 3e5:
				skip -= 1
			else:
				ms.append((now - last) / 1000.0)
				gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
				cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
			last = now
		var sorted := ms.duplicate()
		sorted.sort()
		var sum := 0.0
		for m: float in ms: sum += m
		var tris := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var mem := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
		print("SPEED %s quality %d rays %s: %.0f fps, frame %.2f ms (slowest 1%% %.2f), card %.2f, processor %.2f, %d k triangles, %d draws, %d MB, %d frames, %s at %s" % [n, level, "on" if on else "off", 1000.0 * ms.size() / sum, sum / ms.size(), sorted[int(sorted.size() * 0.99)], gpu / ms.size(), cpu / ms.size(), tris / 1000, calls, mem >> 20, ms.size(), RenderingServer.get_video_adapter_name(), root.size])
		cam.position = home
		cam.rotation.y = yaw
