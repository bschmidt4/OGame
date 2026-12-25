class_name Wake
## The paths that whoever walks here leaves in the grass. Each path is a line of places with the way its walker was
## going; client/shaders/wake.gdshaderinc parts the blades to both sides of it, lays them the way they were run over,
## and lets them swing back up with time.

const LIFE := 3.8     ## seconds until the last blade stands again
const WIDE := 32      ## texels: one for the whole, then the paths one after another
const LONG := 19      ## places on the nearest walker's path; the others share what is left
const SHORT := 6
const APART := 1.1    ## metres between places, closer in turns
const FAR := 16.0     ## metres from the eye beyond which nobody's path is worth telling

var paths := {}       # key -> {at: [[place, way, age]..] newest first, way, was, size}
var tex: ImageTexture
var _im := Image.create(WIDE, 2, false, Image.FORMAT_RGBAF)

func _init() -> void:
	tex = ImageTexture.create_from_image(_im)
	RenderingServer.global_shader_parameter_set("wake", tex)

## Somebody stands at p this frame.
func tread(key: String, p: Vector3, dt: float, size := 1.0) -> void:
	if not paths.has(key) or paths[key].was.distance_to(p) > 4.0:  # new here, or put somewhere else
		paths[key] = {"at": [[p, Vector2.ZERO, 0.0]], "way": Vector2.ZERO, "was": p, "size": size}
	var w: Dictionary = paths[key]
	if dt > 0.0:
		var speed := Vector2(p.x - w.was.x, p.z - w.was.z) / dt
		w.way = w.way.lerp((speed / 5.5).limit_length(1.25), 1.0 - exp(-dt * 9.0))
	w.was = p
	w.seen = true
	var at: Array = w.at
	if at.size() < 2: at.append([p, w.way, 0.0])
	at[0] = [p, w.way, 0.0]
	var gone := p.distance_to(at[1][0])
	if gone > APART or gone > 0.22 and at[1][1].length() > 0.1 and absf(at[1][1].angle_to(w.way)) > 0.35: at.push_front([p, w.way, 0.0])

## Lets time pass and tells the card. eye: where it matters most.
func flow(dt: float, eye: Vector3) -> void:
	var near := []
	for k: String in paths.keys():
		var w: Dictionary = paths[k]
		if not w.get("seen", false) and not w.at.is_empty(): w.at[0][2] += dt  # gone or far away: it fades where it ended
		w.seen = false
		for i in range(1, w.at.size()): w.at[i][2] += dt
		while w.at and w.at[-1][2] > LIFE and (w.at.size() == 1 or w.at[-2][2] > LIFE): w.at.pop_back()
		if w.at.is_empty(): paths.erase(k)
		else: near.append([w.was.distance_to(eye), w])
	near = near.filter(func(n: Array) -> bool: return n[0] < FAR)
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var o := 1
	var box := Rect2(eye.x, eye.z, 0, 0)
	for n: Array in near:
		var w: Dictionary = n[1]
		var room := mini(LONG if o == 1 else SHORT, WIDE - 1 - o)
		if room < 2: break
		var along := 0.0
		var last := mini(w.at.size(), room)
		for i in last:
			var s: Array = w.at[i]
			if i > 0: along += s[0].distance_to(w.at[i - 1][0])
			# a path longer than there is room for ends sooner, not all at once
			var age := maxf(s[2], LIFE * along / (APART * (room - 1.0)) if w.at.size() > room - 2 else 0.0)
			_im.set_pixel(o, 0, Color(s[0].x, s[0].y, s[0].z, age))
			_im.set_pixel(o, 1, Color(s[1].x, s[1].y, w.size, 0.0))
			box = box.expand(Vector2(s[0].x, s[0].z))
			o += 1
		_im.set_pixel(o, 0, Color(0, 0, 0, 99.0))  # the line breaks here
		o += 1
	var mid := box.get_center()
	_im.set_pixel(0, 0, Color(mid.x, mid.y, box.size.length() * 0.5 + 1.6 if o > 1 else -1.0, o))
	tex.update(_im)

## The scene's origin has moved.
func slide(d: Vector3) -> void:
	for w: Dictionary in paths.values():
		w.was += d
		for s: Array in w.at: s[0] += d
