extends SceneTree
## Shaded overview of the terrain, straight from the generator: gd --headless -s tests/relief.gd -- --out f.png --size 4096
func _init() -> void:
	var a := Args.parse()
	var w := WorldGen.new()
	var size := float(Args.one(a, "size", "4096"))
	var n := 512
	var st := size / n
	var h := w.height_grid(256 - size / 2, 256 - size / 2, st, n + 1)
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var cliffs := 0
	for j in n:
		for i in n:
			var c := h[j * (n + 1) + i]
			var dx := (h[j * (n + 1) + i + 1] - c) / st
			var dz := (h[(j + 1) * (n + 1) + i] - c) / st
			var ny := 1.0 / sqrt(1 + dx * dx + dz * dz)
			if ny < 0.65: cliffs += 1
			var col := Color(0.2, 0.4, 0.6) if c < 0 else Color(0.45, 0.42, 0.4) if ny < 0.65 else Color(0.3, 0.5, 0.2).lerp(Color(1, 1, 0.9), clampf(c / 260.0, 0, 1))
			img.set_pixel(i, j, col * clampf(0.9 - (dx + dz) * 0.5, 0.35, 1.5))
	img.save_png(Args.one(a, "out", "relief.png"))
	print("cliff share %.1f%%  spawn %.1f" % [100.0 * cliffs / n / n, w.height(256, 256)])
	quit()
