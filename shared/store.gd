class_name Store
## Crash-safe state files: written beside the target, then renamed over it.

static func save(path: String, data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		push_error("cannot write %s: %s" % [path, error_string(FileAccess.get_open_error())])
		return false
	f.store_var(data)
	f.close()
	return DirAccess.rename_absolute(path + ".tmp", path) == OK

static func load_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	var v: Variant = f.get_var()
	return v if v is Dictionary else {}
