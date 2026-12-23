extends SceneTree
## Carves the rock texture used on cliffs and boulders: overlapping chiselled blocks, taller than
## wide, at three sizes. Tiles in both directions. R, G: slope; B: height, dark in the joints; A: each block's own shade.
## godot --headless --path . -s tools/rock.gd

const N := 1024
var bufs := PackedByteArray()
var heights := PackedFloat32Array()
var shades := PackedFloat32Array()
var joints := PackedFloat32Array()
var warp := FastNoiseLite.new()

static func rnd(i: int, j: int, s: int) -> float:
	var h := (i * 374761393 + j * 668265263 + s * 1274126177) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1103515245) & 0x7FFFFFFF
	return float((h ^ (h >> 16)) & 0xFFFF) / 65535.0

## A wrapped gx * gy lattice of blocks: centre, turn, height, four face slopes, shade.
static func lattice(gx: int, gy: int, salt: int) -> PackedFloat32Array:
	var t := PackedFloat32Array()
	for b in gy:
		for a in gx:
			var turn := (rnd(a, b, salt + 2) - 0.5) * 0.9
			t.append_array([rnd(a, b, salt), rnd(a, b, salt + 1), cos(turn), sin(turn), rnd(a, b, salt + 3) * 0.55,
				lerpf(0.6, 2.0, rnd(a, b, salt + 4)), lerpf(0.6, 2.0, rnd(a, b, salt + 5)), lerpf(0.65, 1.4, rnd(a, b, salt + 6)), lerpf(0.65, 1.8, rnd(a, b, salt + 7)), rnd(a, b, salt + 8), rnd(a, b, salt + 9) * 0.5 - 0.25, rnd(a, b, salt + 10) * 0.4 - 0.2])
	return t

## Each block has a broad, tilted face and four bevelled sides; the tallest one wins.
static func blocks(t: PackedFloat32Array, u: float, v: float, gx: int, gy: int) -> Vector3:
	var second := -1e9
	var x := u * gx
	var y := v * gy
	var ix := floori(x)
	var iy := floori(y)
	var top := -1e9
	var who := 0.0
	for cy in range(iy - 2, iy + 3):
		var row := posmod(cy, gy) * gx
		for cx in range(ix - 2, ix + 3):
			var k := (row + posmod(cx, gx)) * 12
			var dx := x - cx - t[k]
			var dy := y - cy - t[k + 1]
			var p := dx * t[k + 2] + dy * t[k + 3]
			var q := dy * t[k + 2] - dx * t[k + 3]
			var h := t[k + 4] - maxf(0.26 + p * t[k + 10] + q * t[k + 11], maxf(p * t[k + 5] if p > 0.0 else -p * t[k + 6], q * t[k + 7] if q > 0.0 else -q * t[k + 8]))
			if h > top:
				second = top
				top = h
				who = t[k + 9]
			elif h > second:
				second = h
	return Vector3(top, who, top - second)

var big := lattice(7, 4, 10)
var mid := lattice(17, 10, 40)
var fine := lattice(46, 30, 70)

func _row(j: int) -> void:
	for i in N:
		var u := float(i) / N
		var v := float(j) / N
		var a := u * TAU
		var b := v * TAU  # noise on a torus, so the bend tiles as well
		var w := Vector2(warp.get_noise_3d(cos(a) * 60 + 200, sin(a) * 60, b * 0.0 + cos(b) * 60) + warp.get_noise_3d(sin(b) * 60, cos(a) * 60, 90), warp.get_noise_3d(cos(b) * 60, sin(b) * 60, sin(a) * 60 + 300)) * 0.022
		var o1 := blocks(big, u + w.x, v + w.y, 7, 4)
		var o2 := blocks(mid, u + w.x * 0.6, v + w.y * 0.6, 17, 10)
		var o3 := blocks(fine, u, v, 46, 30)
		joints[j * N + i] = lerpf(0.62, 1.0, smoothstep(0.0, 0.07, o1.z)) * lerpf(0.84, 1.0, smoothstep(0.0, 0.06, o2.z))
		heights[j * N + i] = o1.x + o2.x * 0.26 + o3.x * 0.05
		shades[j * N + i] = o1.y * 0.55 + o2.y * 0.35 + o3.y * 0.10

func _init() -> void:
	var t := Time.get_ticks_msec()
	warp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	warp.frequency = 0.012
	heights.resize(N * N)
	shades.resize(N * N)
	joints.resize(N * N)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_row, N, -1, true))
	var lo := 1e9
	var hi := -1e9
	for h in heights:
		lo = minf(lo, h)
		hi = maxf(hi, h)
	bufs.resize(N * N * 4)
	for j in N:
		for i in N:
			var k := j * N + i
			var sx := heights[j * N + (i + 1) % N] - heights[j * N + posmod(i - 1, N)]
			var sy := heights[((j + 1) % N) * N + i] - heights[posmod(j - 1, N) * N + i]
			bufs[k * 4] = clampi(int(128.0 - sx * N * 0.5 * 9.0), 0, 255)
			bufs[k * 4 + 1] = clampi(int(128.0 - sy * N * 0.5 * 9.0), 0, 255)
			bufs[k * 4 + 2] = clampi(int((0.35 + 0.65 * (heights[k] - lo) / (hi - lo)) * joints[k] * 255.0), 0, 255)
			bufs[k * 4 + 3] = clampi(int(shades[k] * 255.0), 0, 255)
	var img := Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, bufs)
	var peek: String = Args.one(Args.parse(), "peek", "")
	if peek:
		var see := Image.create(N * 2, N, false, Image.FORMAT_RGB8)
		for j in N:
			for i in N:
				var c := img.get_pixel(i, j)
				see.set_pixel(i, j, Color(c.r, c.g, 0.5))
				see.set_pixel(i + N, j, Color(c.b, c.b, c.a))
		see.save_png(peek)
	img.generate_mipmaps()
	ResourceSaver.save(ImageTexture.create_from_image(img), "res://client/textures/rock.res", ResourceSaver.FLAG_COMPRESS)
	print("rock in %d ms, heights %.2f..%.2f" % [Time.get_ticks_msec() - t, lo, hi])
	quit()
