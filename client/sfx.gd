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
var theme := AudioStreamPlayer.new()   ## drums and low strings for a great fight
var theme_job := -1
var theme_wav: AudioStreamWAV
var dread := {}
var fight := 0.0         ## how loud it should be, 0..1
var fury := false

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
	bank["clatter"] = _make(0.6, func(t: float) -> float:  # dry bones, or old bronze, coming together
		var o := 0.0
		for i in 7:
			var s := t - i * 0.075 - 0.02 * sin(i * 5.0)
			if s > 0.0: o += (sin(TAU * (610.0 + 170.0 * (i * 3 % 5)) * s) * 0.5 + randf_range(-1, 1) * 0.45) * exp(-s * 75.0)
		return o * 0.8)
	bank["fall"] = _make(0.5, func(t: float) -> float: return sin(TAU * (150.0 - 150.0 * t) * t) * exp(-t * 9.0) * 0.7 + randf_range(-1, 1) * 0.25 * exp(-t * 14.0))
	bank["creak"] = _make(0.5, func(t: float) -> float: return (fposmod(t * (62.0 + 40.0 * sin(t * 9.0)), 1.0) * 2.0 - 1.0) * 0.22 * sin(PI * t / 0.5) + sin(TAU * 95.0 * t) * exp(-absf(t - 0.42) * 60.0) * 0.5)
	var low := [0.0]
	bank["boom"] = _make(2.2, func(t: float) -> float:
		low[0] = lerpf(low[0], randf_range(-1, 1), lerpf(0.5, 0.03, minf(t * 2.0, 1.0)))
		return clampf(low[0] * 3.2 * exp(-t * 2.4) + sin(TAU * (70.0 - 16.0 * t) * t) * exp(-t * 3.5), -1.0, 1.0))
	var lo := [0.0, 0.0, 0.0]
	bank["whoosh"] = _make(0.5, func(t: float) -> float:  # something heavy going past
		var e := pow(sin(PI * t / 0.5), 2.0)
		lo[0] = lerpf(lo[0], randf_range(-1, 1), 0.05 + 0.30 * e)
		return lo[0] * e * 0.95)
	bank["slip"] = _make(0.35, func(t: float) -> float: return randf_range(-1, 1) * pow(sin(PI * t / 0.35), 2.0) * 0.16 + sin(TAU * (900.0 + 1500.0 * t) * t) * sin(PI * t / 0.35) * 0.05)
	theme.volume_db = -80.0
	add_child(theme)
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
	for i in 16:
		var p := AudioStreamPlayer.new()
		add_child(p)
		pool.append(p)

static func _make(secs: float, f: Callable) -> AudioStreamWAV:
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
	if not bank.has(k): return
	for p in pool:
		if not p.playing:
			p.stream = bank[k]
			p.volume_db = db + linear_to_db(maxf(volume, 0.0001))
			p.pitch_scale = pitch
			p.play()
			return

## The fight's music: composed the first time one is near, on another thread.
func battle(dt: float, near: bool, on: float, fury_: bool) -> void:
	if near and theme_wav == null and theme_job == -1:
		theme_job = WorkerThreadPool.add_task(func() -> void:
			dread = _dread()
			theme_wav = _compose())
	if theme_job >= 0 and WorkerThreadPool.is_task_completed(theme_job):
		WorkerThreadPool.wait_for_task_completion(theme_job)
		theme_job = -2
		bank.merge(dread)
		theme.stream = theme_wav
	if theme.stream == null: return
	if on > 0.0 and not theme.playing: theme.play()
	var to := lerpf(-60.0, -13.0 if not fury_ else -10.5, sqrt(on)) + linear_to_db(maxf(volume, 0.0001))
	theme.volume_db = move_toward(theme.volume_db, maxf(to, -80.0), dt * (26.0 if on > 0.0 else 12.0))
	theme.pitch_scale = lerpf(theme.pitch_scale, 1.07 if fury_ else 1.0, 1.0 - exp(-dt * 0.8))
	if theme.playing and on <= 0.0 and theme.volume_db < -58.0: theme.stop()

func _exit_tree() -> void:
	if theme_job >= 0: WorkerThreadPool.wait_for_task_completion(theme_job)

## The voices and blows of the great foes. Made with the music, when one is first near: together they
## take a second or two, which nobody should have to wait for at the menu.
static func _dread() -> Dictionary:
	var bank := {}
	var lo := [0.0, 0.0, 0.0]
	bank["roar"] = _make(2.0, func(t: float) -> float:  # a throat the size of a door
		var f := 58.0 + 34.0 * sin(PI * minf(t / 1.5, 1.0)) + 5.0 * sin(TAU * 7.0 * t)
		lo[2] = fposmod(lo[2] + f / RATE, 1.0)
		lo[0] = lerpf(lo[0], (lo[2] * 2.0 - 1.0) * 0.8 + randf_range(-1, 1) * 0.9, 0.16)
		lo[1] = lerpf(lo[1], lo[0], 0.5)
		return clampf(lo[1] * 1.7 * (0.6 + 0.4 * sin(TAU * 31.0 * t)) * smoothstep(0.0, 0.18, t) * (1.0 - smoothstep(1.1, 2.0, t)), -1.0, 1.0))
	bank["slam"] = _make(1.1, func(t: float) -> float:
		lo[1] = lerpf(lo[1], randf_range(-1, 1), lerpf(0.5, 0.05, minf(t * 4.0, 1.0)))
		return clampf(sin(TAU * (78.0 - 30.0 * t) * t) * exp(-t * 6.0) + lo[1] * 1.6 * exp(-t * 6.5), -1.0, 1.0))
	bank["steel"] = _make(0.6, func(t: float) -> float:
		return (sin(TAU * 820.0 * t) + 0.7 * sin(TAU * 1370.0 * t) + 0.5 * sin(TAU * 2245.0 * t) + 0.4 * sin(TAU * 3490.0 * t)) * exp(-t * 11.0) * 0.26 + randf_range(-1, 1) * 0.5 * exp(-t * 70.0))
	bank["crack"] = _make(1.5, func(t: float) -> float:  # footing lost: glass and a bell
		var o := randf_range(-1, 1) * 0.8 * exp(-t * 26.0) + sin(TAU * (92.0 - 24.0 * t) * t) * exp(-t * 5.0) * 0.6
		for f: float in [622.0, 1244.0, 1867.0, 2793.0]: o += sin(TAU * f * t) * exp(-t * (3.0 + f * 0.0016)) * 0.16
		return clampf(o, -1.0, 1.0))
	bank["crit"] = _make(1.3, func(t: float) -> float:
		lo[0] = lerpf(lo[0], randf_range(-1, 1), 0.35)
		return clampf(lo[0] * exp(-t * 16.0) + sin(TAU * (64.0 - 14.0 * t) * t) * exp(-t * 4.0) * 0.9 + sin(TAU * 1480.0 * t) * exp(-t * 7.0) * 0.18, -1.0, 1.0))
	bank["tread"] = _make(0.35, func(t: float) -> float: return sin(TAU * (62.0 - 40.0 * t) * t) * exp(-t * 15.0) * 0.9 + randf_range(-1, 1) * 0.16 * exp(-t * 30.0))
	bank["charge"] = _make(1.8, func(t: float) -> float: return (sin(TAU * (110.0 + 60.0 * t * t) * t) + 0.5 * sin(TAU * (221.0 + 120.0 * t * t) * t)) * pow(t / 1.8, 2.0) * 0.5 * (1.0 - smoothstep(1.7, 1.8, t)))
	bank["ice"] = _make(0.9, func(t: float) -> float:
		var o := randf_range(-1, 1) * 0.55 * exp(-t * 20.0)
		for f: float in [1710.0, 2390.0, 3320.0]: o += sin(TAU * f * t) * exp(-t * 9.0) * 0.14
		return o + sin(TAU * 95.0 * t) * exp(-t * 13.0) * 0.5)
	bank["felled"] = _make(5.0, func(t: float) -> float:  # one deep bell and the chord above it
		var o := sin(TAU * 73.4 * t) * exp(-t * 0.8) * 0.45
		for q: Array in [[146.8, 0.0], [220.0, 0.25], [293.7, 0.5], [440.0, 0.75], [587.3, 1.0]]:
			var s: float = t - q[1]
			if s > 0.0: o += (sin(TAU * q[0] * s) + 0.4 * sin(TAU * q[0] * 2.01 * s) * exp(-s * 2.0)) * exp(-s * 0.95) * minf(s * 9.0, 1.0) * 0.13
		return o * (1.0 - smoothstep(4.2, 5.0, t)))
	return bank

## Eight bars, D minor with a flat second: drums, a low string figure, and voices over it.
static func _compose() -> AudioStreamWAV:
	const R := 22050
	const BEAT := 60.0 / 96.0
	var total := int(32.0 * BEAT * R)
	var mix := PackedFloat32Array()
	mix.resize(total)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var drum := func(at: float, amp: float, f: float, fade: float) -> void:
		var o := int(at * BEAT * R)
		var n := int(minf(4.6 / fade, 1.2) * R)
		var low := 0.0
		for i in n:
			var t := float(i) / R
			low += (rng.randf_range(-1, 1) - low) * 0.12
			mix[(o + i) % total] += (sin(TAU * (f * t + 0.35 * (1.0 - exp(-t * 28.0)))) * exp(-t * fade) + low * exp(-t * 24.0) * 1.3) * amp
	var bow := func(at: float, beats: float, midi: float, amp: float, bright: float, swell: float) -> void:
		var o := int(at * BEAT * R)
		var secs := beats * BEAT
		var n := int(secs * R)
		var f := 440.0 * pow(2.0, (midi - 69.0) / 12.0)
		var a := rng.randf()
		var b := rng.randf()
		var y := 0.0
		var da := f * 0.9975 / R
		var db := f * 1.0028 / R
		for i in n:
			a += da
			b += db
			var saw := fposmod(a, 1.0) + fposmod(b, 1.0) - 1.0
			y += (saw - y) * bright
			var t := float(i) / R
			mix[(o + i) % total] += y * amp * minf(t / swell, 1.0) * minf((secs - t) / 0.06, 1.0)
	# drums: the great one on the first beat, answers across the bar
	for bar in 8:
		var b0 := bar * 4.0
		drum.call(b0, 0.62, 52.0, 4.5)
		drum.call(b0 + 1.5, 0.34, 62.0, 7.0)
		drum.call(b0 + 2.0, 0.44, 56.0, 6.0)
		drum.call(b0 + 3.5, 0.30, 70.0, 8.0)
		if bar % 2 == 1:
			for k in 4: drum.call(b0 + 3.0 + k * 0.25, 0.16 + 0.06 * k, 96.0, 13.0)
	var roots := [38, 38, 39, 38, 34, 36, 39, 37]
	for bar in 8:
		var r: int = roots[bar]
		for k in 8:  # the figure underneath
			bow.call(bar * 4.0 + k * 0.5, 0.42, r + [0, 0, 7, 0, 8, 7, 0, 3][k] + (12 if k in [2, 4, 5, 7] else 0), 0.20 if k % 2 == 0 else 0.14, 0.13, 0.012)
		for v: int in [[12, 19, 24, 27], [12, 19, 24, 27], [12, 19, 24, 28], [12, 19, 24, 27], [12, 16, 24, 28], [12, 16, 24, 28], [12, 16, 24, 28], [12, 16, 22, 25]][bar]:
			bow.call(bar * 4.0, 4.0, r + v, 0.050, 0.05, 0.9)
	for q: Array in [[8.0, 2.0, 74], [10.0, 1.0, 75], [11.0, 1.0, 74], [12.0, 3.0, 69], [16.0, 2.0, 70], [18.0, 2.0, 72], [20.0, 3.0, 67], [24.0, 2.0, 75], [26.0, 1.0, 74], [27.0, 1.0, 72], [28.0, 3.5, 73]]:
		bow.call(q[0], q[1], q[2], 0.085, 0.10, 0.22)
		bow.call(q[0], q[1], q[2] - 12, 0.075, 0.08, 0.22)
	var out := PackedByteArray()
	out.resize(total * 2)
	for i in total: out.encode_s16(i * 2, int(tanh(mix[i] * 1.25) * 29000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = R
	s.data = out
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = total
	return s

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
