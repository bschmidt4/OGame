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

## JSON for the command line of another process. Windows drops the quotes unless each is escaped.
static func json(v: Variant) -> String:
	var s := JSON.stringify(v)
	return s.replace("\"", "\\\"") if OS.get_name() == "Windows" else s

static func one(a: Dictionary, key: String, fallback: String) -> String:
	return a[key][0] if a.has(key) and a[key].size() > 0 else fallback
