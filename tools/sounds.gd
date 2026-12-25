extends SceneTree
## Writes the game's own sounds out as files, for tools/trailer.py.
## godot --headless --path . -s tools/sounds.gd -- --out DIR

func _init() -> void: go.call_deferred()

func go() -> void:
	var to := Args.one(Args.parse(), "out", "/tmp")
	DirAccess.make_dir_recursive_absolute(to)
	var s: Node = load("res://client/sfx.gd").new()
	root.add_child(s)
	var b: Dictionary = s.bank.duplicate()
	b.merge(s._dread())
	b["wind"] = s.wind.stream
	b["brook"] = s.brook.stream
	b["drops"] = s.drops.stream
	for k: String in b:
		if b[k] is AudioStreamWAV: b[k].save_to_wav(to.path_join("snd_%s.wav" % k))
	quit()
