class_name Sfx
extends Node
## Every sound is synthesised at start-up: soft plucks, thuds, wind. No audio files.

const RATE := 22050
var bank := {}
var pool: Array[AudioStreamPlayer] = []
var wind := AudioStreamPlayer.new()
var next_note := 6.0
var volume := 0.8

func _ready() -> void:
	bank["thud"] = _make(0.22, func(t: float) -> float: return sin(TAU * (120.0 - 200.0 * t) * t) * exp(-t * 22.0) + randf_range(-1, 1) * 0.35 * exp(-t * 60.0))
	bank["clink"] = _make(0.3, func(t: float) -> float: return (sin(TAU * 1900.0 * t) + sin(TAU * 2710.0 * t) * 0.6) * exp(-t * 26.0) * 0.4 + randf_range(-1, 1) * 0.3 * exp(-t * 80.0))
	bank["swish"] = _make(0.2, func(t: float) -> float: return randf_range(-1, 1) * sin(PI * t / 0.2) * 0.22)
	bank["pop"] = _make(0.12, func(t: float) -> float: return sin(TAU * (520.0 + 2400.0 * t) * t) * exp(-t * 30.0) * 0.6)
	bank["ouch"] = _make(0.25, func(t: float) -> float: return sin(TAU * (260.0 - 420.0 * t) * t) * exp(-t * 14.0) * 0.8)
	bank["growl"] = _make(0.55, func(t: float) -> float:
		var throat := fposmod(t * (74.0 + 26.0 * t), 1.0) * 2.0 - 1.0  # a rough buzz, fluttering
		return (throat * 0.55 + randf_range(-1, 1) * 0.22) * (0.65 + 0.35 * sin(TAU * 27.0 * t)) * sin(PI * pow(t / 0.55, 0.6)) * 0.8)
	bank["hum"] = _make(0.8, func(t: float) -> float: return (sin(TAU * (110.0 + 170.0 * t) * t) + 0.4 * sin(TAU * (331.0 + 510.0 * t) * t)) * sin(PI * t / 0.8) * 0.45)
	bank["fall"] = _make(0.5, func(t: float) -> float: return sin(TAU * (150.0 - 150.0 * t) * t) * exp(-t * 9.0) * 0.7 + randf_range(-1, 1) * 0.25 * exp(-t * 14.0))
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

## Wind grows with speed and height; now and then a few piano-like notes drift by.
func ambient(dt: float, rush: float) -> void:
	wind.volume_db = lerpf(wind.volume_db, lerpf(-34.0, -12.0, clampf(rush, 0, 1)) + linear_to_db(maxf(volume, 0.0001)), 1.0 - exp(-dt * 2.0))
	next_note -= dt
	if next_note <= 0.0:
		play("note%d" % randi_range(0, 9), -19.0)
		next_note = randf_range(0.25, 0.7) if randf() < 0.6 else randf_range(4.0, 13.0)
