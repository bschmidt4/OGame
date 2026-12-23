extends SceneTree
## Draws the title screen, every page of the character creator, and the settings.
## godot --path . -s tests/creator.gd -- --out DIR

func _init() -> void:
	_run.call_deferred()

func shot(n: String) -> void:
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(Args.one(Args.parse(), "out", "/tmp") + "/" + n + ".png")

func _run() -> void:
	RenderingServer.set_default_clear_color(Color(0.45, 0.62, 0.70))
	var m := Menu.new()
	m.look = Look.random(int(Args.one(Args.parse(), "seed", "11")))
	root.add_child(m)
	await shot("title")
	m._create()
	for p: String in Creator.PAGES:
		m.creator._open(p)
		m.creator.stage.near = m.creator.stage.close
		await shot("creator_" + p.to_lower())
	m.queue_free()
	var p := Pause.new(Pause.DEFAULTS.duplicate(), 2)
	root.add_child(p)
	await shot("pause")
	quit()
