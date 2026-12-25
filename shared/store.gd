class_name Store
## Crash-safe state files: written beside the target, checked, then renamed over it. The version
## before is kept as .bak, and is what loads if the newest one turns out to be damaged.

static func save(path: String, data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		push_error("cannot write %s: %s" % [path, error_string(FileAccess.get_open_error())])
		return false
	var whole := f.store_var(data)
	f.flush()
	whole = whole and f.get_error() == OK
	f.close()
	if not whole:  # a full disk must not replace a good save with half of one
		push_error("could not write all of %s: is the disk full?" % path)
		DirAccess.remove_absolute(path + ".tmp")
		return false
	if FileAccess.file_exists(path):
		DirAccess.rename_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(path + ".tmp", path) == OK

static func load_file(path: String) -> Dictionary:
	var v := _read(path)
	if v:
		return v
	var older := _read(path + ".bak")
	if FileAccess.file_exists(path):  # there, but unreadable: put it aside, never write over it
		var aside := "%s.damaged-%d" % [path, int(Time.get_unix_time_from_system())]
		DirAccess.rename_absolute(path, aside)
		printerr("%s was damaged and is kept as %s; %s" % [path, aside, "using the save before it" if older else "there is no older save"])
	return older

static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 8 or f.get_32() + 4 > f.get_length():  # its first four bytes say how long it is
		return {}
	f.seek(0)
	var v: Variant = f.get_var()
	return v if v is Dictionary else {}

## Throws out whatever is no longer in the game, from a character's things, a chest or a pack.
static func sift(inv: Dictionary) -> void:
	for k: String in inv.keys():
		if not Items.DEF.has(k): inv.erase(k)

## Brings a character saved by an older game up to date. There used to be towers, kept by region alone, which
## showed the land for a region around; each of them is a stone circle now, kept as [x, z, quarter].
static func renew(state: Dictionary, w: WorldGen) -> void:
	var ways: Array = state.get("ways", [])
	for t: Array in state.get("towers", []):
		var r := Vector2i(t[0], t[1])
		var way := [r.x, r.y, w.way_slot(r)]
		if way not in ways and not w.circle(r, way[2]).is_empty():
			ways.append(way)
		for k in 9:
			var near := [r.x + k % 3 - 1, r.y + k / 3 - 1]
			if near not in state.seen: state.seen.append(near)
	state["ways"] = ways
	sift(state.inv)
	state.erase("towers")
