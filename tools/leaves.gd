extends SceneTree
## Paints the twigs trees are leafed with, and their bark, into client/textures/. Each picture holds a
## few different twigs of one kind (tools/sprig.gd draws them; Foliage.TWIGS says how large they are).
## godot --headless --path . -s tools/leaves.gd -- [--only ivy,palm] [--peek DIR]

const N := 1024
const CUT := 0.42  ## what leaf.gdshader takes for solid
var cells := {}
var lock := Mutex.new()

func _init() -> void:
	var a := Args.parse()
	var only := Args.one(a, "only", "")
	var names: Array = ["ivy", "cane", "palm", "bark", "bark_ringed"] if only == "" else Array(only.split(","))
	var work := []
	for n: String in names:
		if n in Foliage.TWIGS:
			for i: int in Foliage.TWIGS[n].cells.size(): work.append([n, i])
	var t := Time.get_ticks_msec()
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(func(i: int) -> void:
		var r: Rect2 = Foliage.TWIGS[work[i][0]].cells[work[i][1]]
		var s := Sprig.new(int(r.size.x * N), int(r.size.y * N), 11 + work[i][1] * 7)
		draw(s, work[i][0], work[i][1])
		var l := s.levels(CUT)
		lock.lock()
		cells["%s%d" % work[i]] = l
		lock.unlock(), work.size(), -1, true))
	for n: String in names:
		var im := _atlas(n) if n in Foliage.TWIGS else _bark(n)
		if a.has("peek"):
			var see := im.duplicate()
			see.convert(Image.FORMAT_RGBA8)
			see.save_png("%s/%s.png" % [Args.one(a, "peek", "."), n])
			for k: String in cells:
				if k.begins_with(n): print("  %s covers %.2f of its card" % [k, Sprig.cover(cells[k][0][2], CUT)])
		im.compress(Image.COMPRESS_BPTC)
		_save(im, "leaf_" + n if n in Foliage.TWIGS else n)
		if n in Foliage.TWIGS:
			im = _atlas(n, true)
			im.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_NORMAL)
			_save(im, "leaf_%s_n" % n)
	print("%d ms" % (Time.get_ticks_msec() - t))
	quit()

func _save(im: Image, name: String) -> void:
	ResourceSaver.save(ImageTexture.create_from_image(im), "res://client/textures/%s.res" % name, ResourceSaver.FLAG_COMPRESS)
	print("%s: %d kB on the card, format %d" % [name, im.get_data().size() / 1024, im.get_format()])

## Puts the twigs of one kind side by side at every size: their colours, or half as large the way they face.
func _atlas(n: String, facing := false) -> Image:
	var all := PackedByteArray()
	var level := 1 if facing else 0
	var size := N >> level
	while size > 0:
		var px := PackedByteArray()
		px.resize(size * size * 4)
		if facing: px.fill(128)
		for i: int in Foliage.TWIGS[n].cells.size():
			var r: Rect2 = Foliage.TWIGS[n].cells[i]
			var ls: Array = cells["%s%d" % [n, i]]
			var l: Array = ls[mini(level, ls.size() - 1)]
			var at := Vector2i(r.position * size)
			for y in mini(l[1], size - at.y):
				for x in mini(l[0], size - at.x):
					var o := ((at.y + y) * size + at.x + x) * 4
					var k: int = y * l[0] + x
					if facing:
						for c in 2: px[o + c] = clampi(roundi(127.5 + l[3][k * 2 + c] * 127.5), 0, 255)
					else:
						for c in 4: px[o + c] = clampi(roundi(l[2][k * 4 + c] * 255.0), 0, 255)
		all.append_array(px)
		size /= 2
		level += 1
	return Image.create_from_data(N / (2 if facing else 1), N / (2 if facing else 1), true, Image.FORMAT_RGBA8, all)

func draw(s: Sprig, n: String, i: int) -> void:
	var r := s.rng
	var foot := Vector2(s.w * 0.5, s.h) / Sprig.SS
	var up := -PI * 0.5
	match n:
		"ivy":  # two rows along a creeping stem, every leaf turned to face out
			var a: float = up + [0.08, -0.08, 0.0, 0.05][i]
			for k in 3:
				var from := foot + Vector2((k - 1) * 14.0, 0)
				var b: float = a + (k - 1) * 0.42
				var len_ := 400.0 if k == 1 else 300.0
				var pts := PackedVector2Array([from])
				for j in 9: pts.append(pts[-1] + Vector2.from_angle(b + 0.35 * sin(j * 1.1 + i + k)) * len_ / 9)
				s.twigs.append([pts, 3.2, Color(0.62, 0.42, 0.44)])
				for j in range(1, 10):
					var side := 1.0 if j % 2 else -1.0
					var u := j / 9.0
					var q := pts[j] + Vector2.from_angle(b + side * 1.1) * 20.0
					s.stems.append([pts[j], q, 0.0])
					s.leaf("ivy", q, b + side * r.randf_range(0.5, 1.0), lerpf(88, 48, u * u) * r.randf_range(0.85, 1.1), {"up": 0.1 + r.randf(), "shade": r.randf_range(0.72, 1.0), "hue": s._hue(), "left": r.randf_range(0.8, 1.0), "right": r.randf_range(0.8, 1.0), "bend": r.randf_range(-0.05, 0.05)})
			s.bind()
		"cane":  # fans of three to seven blades at the ends of thin twigs
			var a: float = up + [0.1, -0.1, 0.05, -0.04][i]
			for k in 15:
				var u := k / 15.0
				var side := 1.0 if (k + i) % 2 else -1.0
				var p := foot + Vector2.from_angle(a) * 370 * u
				var b: float = a + side * r.randf_range(0.55, 1.0) * (1.0 - 0.6 * u)
				var q := p + Vector2.from_angle(b) * lerpf(150, 60, u) * r.randf_range(0.6, 1.1)
				s.twigs.append([PackedVector2Array([p, q]), 1.7, Color(0.95, 0.88, 0.55)])
				var n_ := r.randi_range(4, 6)
				for j in n_:
					s.leaf("cane", q - Vector2.from_angle(b) * 9.0 * absf(j - n_ * 0.5), b + (j - (n_ - 1) * 0.5) * r.randf_range(0.30, 0.42), r.randf_range(112, 168), {"up": r.randf_range(-1, 1), "bend": r.randf_range(-0.12, 0.12), "shade": r.randf_range(0.68, 1.02), "hue": s._hue()})
			s.twigs.append([PackedVector2Array([foot, foot + Vector2.from_angle(a) * 380]), 2.6, Color(0.95, 0.88, 0.55)])
			s.bind()
		"palm":  # one frond: leaflets down both sides, longest in the middle
			for layer in 2:
				for k in 78:
					var u := (k + 0.5 * layer) / 78.0
					var side := 1.0 if (k + layer) % 2 else -1.0
					var l := foot.x * 1.16 * pow(sin(PI * clampf(0.10 + u * 0.86, 0.0, 1.0)), 0.62)
					s.leaf("blade", foot + Vector2(0, -8 - (foot.y - 60) * u), up + side * lerpf(1.18, 0.42, u) + r.randf_range(-0.06, 0.06), l, {"up": layer + r.randf(), "bend": side * -0.08 + r.randf_range(-0.04, 0.04), "shade": (0.66 if layer == 0 else 0.96) * r.randf_range(0.9, 1.05), "hue": s._hue()})
			s.settle()
			s.stroke(foot, Vector2(foot.x, 40), 5.5, 1.5, Color(1.0, 0.92, 0.62))

# ---------------------------------------------------------------- bark

const B := 512
## Tiles both ways. R, G: slope; B: how light, dark in the cracks; A: patches of another shade.
func _bark(n: String) -> Image:
	var ringed := n == "bark_ringed"
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.016
	var high := PackedFloat32Array()
	var tone := PackedFloat32Array()
	high.resize(B * B)
	tone.resize(B * B)
	var on := func(u: float, v: float, su: float, sv: float, o: float) -> float:  # noise that wraps
		return noise.get_noise_3d(cos(u * TAU) * su + o, sin(u * TAU) * su, cos(v * TAU) * sv) * 0.5 + noise.get_noise_3d(sin(v * TAU) * sv, cos(u * TAU) * su + o, sin(u * TAU) * su + 70.0) * 0.5
	for y in B:
		for x in B:
			var u := float(x) / B
			var v := float(y) / B
			var h := 0.0
			if ringed:  # smooth, banded, with rows of corky slits
				h = 0.5 + 0.22 * on.call(u, v, 14.0, 190.0, 0.0) + 0.10 * on.call(u, v, 60.0, 260.0, 40.0)
				var row: float = v * 17.0 + 0.6 * on.call(u, v, 30.0, 20.0, 9.0)
				var slit := smoothstep(0.32, 0.0, absf(fposmod(row, 1.0) - 0.5)) * smoothstep(0.10, 0.34, on.call(u, floorf(row) / 17.0, 85.0, 400.0, 20.0))
				h += slit * 0.35
			else:  # long ridges that part and join again, cut across here and there
				var warp: float = on.call(u, v, 26.0, 60.0, 0.0) * 0.16 + on.call(u, v, 60.0, 150.0, 30.0) * 0.05
				var a := absf(sin((u + warp) * PI * 9.0))
				var b := absf(sin((u - warp * 1.3 + 0.31) * PI * 7.0 + 1.0))
				var ridge := minf(pow(a, 0.62), pow(b, 0.62) + 0.18)
				var cross := smoothstep(0.02, 0.16, absf(on.call(u, v, 34.0, 210.0, 60.0)))
				h = ridge * (0.80 + 0.20 * cross) + 0.20 * on.call(u, v, 160.0, 330.0, 15.0)
			high[y * B + x] = h
			tone[y * B + x] = 0.5 + 0.9 * on.call(u, v, 22.0, 45.0, 120.0)
	var px := PackedByteArray()
	px.resize(B * B * 4)
	for y in B:
		for x in B:
			var o := y * B + x
			var steep := 3.2 if ringed else 5.0
			px[o * 4] = clampi(int(128.0 - (high[y * B + (x + 1) % B] - high[y * B + posmod(x - 1, B)]) * steep * 128.0), 0, 255)
			px[o * 4 + 1] = clampi(int(128.0 - (high[((y + 1) % B) * B + x] - high[posmod(y - 1, B) * B + x]) * steep * 128.0), 0, 255)
			px[o * 4 + 2] = clampi(int(high[o] * 255.0), 0, 255)
			px[o * 4 + 3] = clampi(int(tone[o] * 255.0), 0, 255)
	var im := Image.create_from_data(B, B, false, Image.FORMAT_RGBA8, px)
	im.generate_mipmaps()
	return im
