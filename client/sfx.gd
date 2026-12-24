class_name Sfx
extends Node
## Every sound is synthesised at start-up: soft plucks, thuds, wind. No audio files.

const RATE := 22050
var bank := {}
var pool: Array[AudioStreamPlayer] = []
var wind := AudioStreamPlayer.new()
var brook := AudioStreamPlayer.new()
var drops := AudioStreamPlayer.new()
var next_note := 6.0
var volume := 0.8

func _ready() -> void:
	bank["thud"] = _make(0.22, func(t: float) -> float: return sin(TAU * (120.0 - 200.0 * t) * t) * exp(-t * 22.0) + randf_range(-1, 1) * 0.35 * exp(-t * 60.0))
	bank["clink"] = _make(0.3, func(t: float) -> float: return (sin(TAU * 1900.0 * t) + sin(TAU * 2710.0 * t) * 0.6) * exp(-t * 26.0) * 0.4 + randf_range(-1, 1) * 0.3 * exp(-t * 80.0))
	bank["swish"] = _make(0.2, func(t: float) -> float: return randf_range(-1, 1) * sin(PI * t / 0.2) * 0.22)
	bank["pop"] = _make(0.12, func(t: float) -> float: return sin(TAU * (520.0 + 2400.0 * t) * t) * exp(-t * 30.0) * 0.6)
	bank["plop"] = _make(0.45, func(t: float) -> float: return sin(TAU * (190.0 + 900.0 * t) * t) * exp(-t * 17.0) * 0.55 + randf_range(-1, 1) * 0.28 * exp(-t * 11.0) * minf(t * 60.0, 1.0))
	bank["ouch"] = _make(0.25, func(t: float) -> float: return sin(TAU * (260.0 - 420.0 * t) * t) * exp(-t * 14.0) * 0.8)
	bank["growl"] = _make(0.55, func(t: float) -> float:
		var throat := fposmod(t * (74.0 + 26.0 * t), 1.0) * 2.0 - 1.0  # a rough buzz, fluttering
		return (throat * 0.55 + randf_range(-1, 1) * 0.22) * (0.65 + 0.35 * sin(TAU * 27.0 * t)) * sin(PI * pow(t / 0.55, 0.6)) * 0.8)
	bank["hum"] = _make(0.8, func(t: float) -> float: return (sin(TAU * (110.0 + 170.0 * t) * t) + 0.4 * sin(TAU * (331.0 + 510.0 * t) * t)) * sin(PI * t / 0.8) * 0.45)
	bank["fall"] = _make(0.5, func(t: float) -> float: return sin(TAU * (150.0 - 150.0 * t) * t) * exp(-t * 9.0) * 0.7 + randf_range(-1, 1) * 0.25 * exp(-t * 14.0))
	bank["creak"] = _make(0.5, func(t: float) -> float: return (fposmod(t * (62.0 + 40.0 * sin(t * 9.0)), 1.0) * 2.0 - 1.0) * 0.22 * sin(PI * t / 0.5) + sin(TAU * 95.0 * t) * exp(-absf(t - 0.42) * 60.0) * 0.5)
	var low := [0.0]
	bank["boom"] = _make(2.2, func(t: float) -> float:
		low[0] = lerpf(low[0], randf_range(-1, 1), lerpf(0.5, 0.03, minf(t * 2.0, 1.0)))
		return clampf(low[0] * 3.2 * exp(-t * 2.4) + sin(TAU * (70.0 - 16.0 * t) * t) * exp(-t * 3.5), -1.0, 1.0))
	bank["solve"] = _make(1.8, func(t: float) -> float:
		var o := 0.0
		for i in 5:
			var s := t - i * 0.11
			if s > 0.0: o += sin(TAU * [523.25, 659.25, 783.99, 1046.5, 1318.5][i] * s) * exp(-s * 3.5) * 0.3
		return o)
	for i in 10:
		var f: float = 261.63 * pow(2.0, [0, 2, 4, 7, 9, 12, 14, 16, 19, 21][i] / 12.0)
		bank["note%d" % i] = _make(3.0, func(t: float) -> float: return (sin(TAU * f * t) + 0.4 * sin(TAU * f * 2.0 * t) * exp(-t * 3.0) + 0.15 * sin(TAU * f * 3.0 * t) * exp(-t * 6.0)) * exp(-t * 1.7) * 0.4)
	var lp := [0.0]
	var w := _make(4.0, func(t: float) -> float:
		lp[0] = lerpf(lp[0], randf_range(-1, 1), 0.05)
		return lp[0] * (0.6 + 0.4 * sin(TAU * t / 4.0)) * 1.6)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = int(4.0 * RATE)
	wind.stream = w
	wind.volume_db = -60
	add_child(wind)
	wind.play()
	var st := [0.0, 0.0, 0.0]
	var bub := []  # overlapping bubbles, each a rising chirp
	for i in 60:
		bub.append([randf() * 3.0, randf_range(420.0, 1300.0), randf_range(0.03, 0.09)])
	var r := _make(3.0, func(t: float) -> float:
		st[0] = lerpf(st[0], randf_range(-1, 1), 0.22)
		st[1] = lerpf(st[1], st[0], 0.35)
		var o: float = st[1] * 0.55
		for b: Array in bub:
			var s := fposmod(t - b[0], 3.0)
			if s < b[2]: o += sin(TAU * (b[1] + 2600.0 * s) * s) * sin(PI * s / b[2]) * 0.10
		return o)
	r.loop_mode = AudioStreamWAV.LOOP_FORWARD
	r.loop_end = int(3.0 * RATE)
	brook.stream = r
	brook.volume_db = -70
	add_child(brook)
	brook.play()
	var hiss := [0.0, 0.0]
	var d := _make(3.0, func(t: float) -> float:  # a wash of drops, with single ones pattering through
		hiss[0] = lerpf(hiss[0], randf_range(-1, 1), 0.45)
		hiss[1] = maxf(hiss[1] * 0.93, 0.6 if randf() < 0.0022 else 0.0)
		return (hiss[0] * 0.34 + hiss[1] * randf_range(-1, 1) * 0.5) * smoothstep(0.0, 0.06, minf(t, 3.0 - t) + 0.03))
	d.loop_mode = AudioStreamWAV.LOOP_FORWARD
	d.loop_end = int(3.0 * RATE)
	drops.stream = d
	drops.volume_db = -70
	add_child(drops)
	drops.play()
	var roll := [0.0, 0.0]
	bank["thunder"] = _make(4.5, func(t: float) -> float:
		roll[0] = lerpf(roll[0], randf_range(-1, 1), 0.035)
		roll[1] = lerpf(roll[1], randf_range(0.2, 1.0), 0.0009)
		return clampf(roll[0] * 5.5 * roll[1] * minf(t * 6.0, 1.0) * exp(-t * 0.75), -1.0, 1.0))
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		pool.append(p)

func _make(secs: float, f: Callable) -> AudioStreamWAV:
	var n := int(secs * RATE)
	var b := PackedByteArray()
	b.resize(n * 2)
	for i in n:
		b.encode_s16(i * 2, int(clampf(f.call(float(i) / RATE), -1, 1) * 30000))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = b
	return s

func play(k: String, db := -8.0, pitch := 1.0) -> void:
	for p in pool:
		if not p.playing:
			p.stream = bank[k]
			p.volume_db = db + linear_to_db(maxf(volume, 0.0001))
			p.pitch_scale = pitch
			p.play()
			return

## Running water, by how far off the bank is and how rough it runs.
func river(dt: float, bank: float, churn: float) -> void:
	var near := clampf(1.0 - maxf(bank, 0.0) / 45.0, 0.0, 1.0)
	var to := lerpf(-60.0, lerpf(-26.0, -9.0, churn), sqrt(near)) + linear_to_db(maxf(volume, 0.0001))
	brook.volume_db = lerpf(brook.volume_db, maxf(to, -80.0), 1.0 - exp(-dt * 2.5))
	brook.pitch_scale = lerpf(1.0, 0.72, churn)

## Rain on the land, dulled under a roof.
func rain(dt: float, hard: float, indoors: float) -> void:
	var to := lerpf(-60.0, lerpf(-24.0, -13.0, hard) - indoors * 9.0, smoothstep(0.0, 0.15, hard)) + linear_to_db(maxf(volume, 0.0001))
	drops.volume_db = lerpf(drops.volume_db, maxf(to, -80.0), 1.0 - exp(-dt * 1.5))
	drops.pitch_scale = lerpf(1.0, 0.7, indoors)

## Wind grows with speed and height; now and then a few piano-like notes drift by.
func ambient(dt: float, rush: float) -> void:
	wind.volume_db = lerpf(wind.volume_db, lerpf(-34.0, -12.0, clampf(rush, 0, 1)) + linear_to_db(maxf(volume, 0.0001)), 1.0 - exp(-dt * 2.0))
	next_note -= dt
	if next_note <= 0.0:
		play("note%d" % randi_range(0, 9), -19.0)
		next_note = randf_range(0.25, 0.7) if randf() < 0.6 else randf_range(4.0, 13.0)
