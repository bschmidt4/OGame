class_name Args
## Parses "--key value value" user arguments into {key: [values]}.

static func parse() -> Dictionary:
	var out := {}
	var key := ""
	for s in OS.get_cmdline_user_args():
		if s.begins_with("--"):
			key = s.substr(2)
			out[key] = []
		elif key != "":
			out[key].append(s)
	return out

static func one(a: Dictionary, key: String, fallback: String) -> String:
	return a[key][0] if a.has(key) and a[key].size() > 0 else fallback
