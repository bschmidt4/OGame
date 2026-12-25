extends SceneTree
## Paints the twigs trees are leafed with, and their bark, into client/textures/. Each picture holds a
## few different twigs of one kind (tools/sprig.gd draws them; Foliage.TWIGS says how large they are).
## godot --headless --path . -s tools/leaves.gd -- [--only oak,pine] [--peek DIR]

const N := 1024
const CUT := 0.42  ## what leaf.gdshader takes for solid
var cells := {}
var lock := Mutex.new()

func _init() -> void:
	var a := Args.parse()
	var only := Args.one(a, "only", "")
	var names: Array = Foliage.TWIGS.keys() + ["bark", "bark_ringed"] if only == "" else Array(only.split(","))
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
		"oak":  # leaves crowd in a spiral at the end of every twig
			var a: float = up + [0.0, 0.10, -0.12, 0.05][i]
			s.shoot("oak", foot, a, 350, 118, 5, 9, 4, 4.0)
			for k in 6:
				var side := 1.0 if (k + i) % 2 else -1.0
				s.shoot("oak", foot + Vector2.from_angle(a) * (40 + 46 * k), a + side * r.randf_range(0.70, 1.05), (176 - 20 * k) * r.randf_range(0.7, 1.05), 104, 1, 6, 4, 2.6)
			s.bind()
		"maple":  # in pairs, each pair across the last, on long stalks
			var a: float = up + [0.05, -0.10, 0.12, 0.0][i]
			s.shoot("maple", foot, a, 320, 100, 4, 4, 46, 3.6, true)
			for k in 3:
				for side: float in [-1.0, 1.0]:
					s.shoot("maple", foot + Vector2.from_angle(a) * (40 + 84 * k), a + side * r.randf_range(0.70, 1.0), (150 - 28 * k) * r.randf_range(0.75, 1.05), 90, 1, 3, 38, 2.4, true)
			s.bind()
		"small":
			var a: float = up + [0.05, -0.08, 0.0, 0.1][i]
			s.shoot("small", foot, a, 390, 76, 14, 6, 5, 3.6)
			for k in 9:
				s.shoot("small", foot + Vector2.from_angle(a) * (26 + 38 * k), a + (1.0 if k % 2 else -1.0) * r.randf_range(0.65, 1.0), 186 - 14 * k, 72, 6, 5, 4, 2.4)
			s.bind()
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
		"pine":  # a spray of spruce: long shoots off one stem, each round with needles, with air between them
			var a: float = up + [0.05, -0.07, 0.10, -0.02][i]
			var ends := PackedVector2Array([foot])
			for j in 6: ends.append(ends[-1] + Vector2.from_angle(a + [0.10, 0.02, -0.08, -0.02, 0.06, 0.12][(j + i) % 6]) * 79)
			for layer in 2:  # those beneath are in the others' shade
				for k in 6 + layer:
					var u := (k + 0.4 + 0.5 * layer) / 7.4
					for side: float in [-1.0, 1.0]:
						if layer == 0 and r.randf() < 0.35: continue
						var t := clampf(u + side * 0.035, 0.02, 0.99) * 6.0
						var p := ends[int(t)].lerp(ends[mini(int(t) + 1, 6)], fposmod(t, 1.0))
						var b: float = a + side * r.randf_range(0.62, 1.05)
						var l := lerpf(255, 90, pow(u, 0.85)) * r.randf_range(0.62, 1.08)
						var shade := 0.58 if layer == 0 else 1.0
						var mid := p + Vector2.from_angle(b) * l * 0.55
						if l > 120:
							for z: float in [-1.0, 1.0]:
								var q := p.lerp(mid, r.randf_range(0.5, 0.9))
								s.needles(PackedVector2Array([q, q + Vector2.from_angle(b + z * 0.66) * l * r.randf_range(0.28, 0.44)]), 13, 2.7, 0.78, 2.3, shade * 0.90)
						s.needles(PackedVector2Array([p, mid, mid + Vector2.from_angle(lerp_angle(b, a, 0.4)) * l * 0.45]), 14, 2.7, 0.78, 2.5, shade)
			s.needles(ends, 14, 2.7, 0.72, 3.4, 1.0)
		"cypress":
			if i < 2:  # flat feathers, alternate along the twig
				for layer in 2:
					var a: float = up + [0.05, -0.05][i]
					var stem := PackedVector2Array([foot])
					for j in 8: stem.append(stem[-1] + Vector2.from_angle(a + 0.12 * sin(j * 1.3 + i)) * 55.0)
					for k in 19:
						var u := k / 19.0
						var side := 1.0 if (k + layer) % 2 else -1.0
						var t := u * 7.8 + 0.1
						var p := stem[int(t)].lerp(stem[int(t) + 1], fposmod(t, 1.0))
						var b: float = a + side * r.randf_range(0.62, 1.05)
						var l := lerpf(235, 105, u) * r.randf_range(0.8, 1.1)
						var q := p + Vector2.from_angle(b) * l * 0.5
						s.needles(PackedVector2Array([p, q, q + Vector2.from_angle(b - side * 0.25) * l * 0.5]), 25, 5.2, 1.08, 2.4, 0.64 if layer == 0 else r.randf_range(0.86, 1.02))
					s.curve(stem, 3.4, 1.4, Sprig.BARK)
			else:  # grey moss: curled threads, hanging (this twig's foot is the branch it hangs from)
				for k in 150:
					var x := foot.x + r.randfn(0.0, 0.42) * foot.x
					var l := r.randf_range(0.35, 0.98) * (1.0 - 0.55 * absf(x - foot.x) / foot.x) * foot.y
					var pts := PackedVector2Array([Vector2(x, foot.y - r.randf_range(0, 12))])
					var f := r.randf_range(0.05, 0.11)
					var phase := r.randf() * TAU
					while foot.y - pts[-1].y < l: pts.append(pts[-1] + Vector2(3.4 * cos(pts.size() * f * 7.0 + phase) + (foot.x - pts[-1].x) * 0.008, -9))
					var c := r.randf_range(0.55, 1.05)
					s.curve(pts, 1.9, 0.9, Color(c, c, c))
		"cherry":  # bunches of flowers on long stalks, crowded along the twig, with a few young leaves
			var a: float = up + [0.06, -0.08, 0.02, -0.03][i]
			var spots := []
			for k in 15:
				var u := k / 15.0
				var side := 1.0 if (k + i) % 2 else -1.0
				var p := foot + Vector2.from_angle(a) * (30 + 380 * u)
				var q := p + Vector2.from_angle(a + side * r.randf_range(0.7, 1.2)) * (lerpf(165, 50, u) * r.randf_range(0.5, 1.1))
				s.stroke(p, q, 2.6, 1.6, Color(0.42, 0.26, 0.26))
				spots.append(q)
			spots.append(foot + Vector2.from_angle(a) * 450)
			s.stroke(foot, foot + Vector2.from_angle(a) * 450, 4.0, 1.8, Color(0.42, 0.26, 0.26))
			for q: Vector2 in spots:
				if r.randf() < 0.30:
					for k in 2: s.leaf("cherry", q, a + r.randf_range(-1.4, 1.4), r.randf_range(50, 78), {"short": 0.9, "left": 0.7, "shade": r.randf_range(0.8, 1.0), "hue": Color(0.60, 0.46, 0.22)})
			s.settle()
			for layer in 3:
				for q: Vector2 in spots:
					for k in 5:
						var p := q + Vector2.from_angle(r.randf() * TAU) * r.randf_range(8, 52)
						if layer == 0: s.stroke(q, p, 0.9, 0.8, Color(0.55, 0.62, 0.34))
						s.flower(p, r.randf_range(19, 25), r.randf() * TAU, r.randf_range(0.55, 1.0), [0.72, 0.86, 1.0][layer] * r.randf_range(0.94, 1.03))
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
