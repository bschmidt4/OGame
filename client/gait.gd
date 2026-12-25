class_name Gait
extends RefCounted
## Where an animal's four feet are. A foot on the ground is pinned to the spot it came down on, and one
## in the air is on its way to where it will be needed: so nothing slides, whatever the body does above.
## Which foot moves when, how long it stands and how far a stride goes come from measured dogs (Maes and
## others 2008, "Steady locomotion in dogs"), against speed relative to the height of the withers.

enum { WALK, TROT, GALLOP }
## When each foot comes down, in parts of a stride: LF RF LH RH. The walk goes round one side and then the
## other, the trot in diagonal pairs, and the gallop round in a ring, with a flight after each pair.
static var LANDS: Array[PackedFloat32Array] = [[0.16, 0.66, 0.0, 0.5], [0.5, 0.0, 0.0, 0.5], [0.15, 0.34, 0.86, 0.695]]
const TOGETHER := 0.64   ## the middle of the flight in which a galloping body is bunched up
const SPREAD := 0.5      ## a standing animal that wants to turn or tidy its feet does so at this many strides a second, and more

## Per kind: the relative speeds at which it breaks into a trot and a gallop; its stride against a dog's; how near
## the middle line the feet fall at each gait; how high they are lifted, in heights of the withers.
const KIND := {
	"wolf": {"gaits": Vector2(0.72, 1.62), "stride": 0.95, "track": Vector3(0.45, 0.22, 0.60), "lift": Vector3(0.085, 0.120, 0.170)},
	"rimefang": {"gaits": Vector2(0.72, 1.55), "stride": 0.95, "track": Vector3(0.70, 0.50, 0.75), "lift": Vector3(0.085, 0.115, 0.170)},
	"deer": {"gaits": Vector2(0.86, 1.50), "stride": 1.00, "track": Vector3(0.55, 0.40, 0.55), "lift": Vector3(0.090, 0.140, 0.200)},
	"boar": {"gaits": Vector2(0.72, 1.60), "stride": 0.84, "track": Vector3(0.70, 0.55, 0.65), "lift": Vector3(0.060, 0.095, 0.130)},
	"mirejaw": {"gaits": Vector2(99, 99), "stride": 1.0, "track": Vector3.ONE, "lift": Vector3(0.10, 0.1, 0.1)},
}

var tall := 1.0           ## height of the withers in the scene
var crawl := false
var gait := WALK
var weight := Vector3(1, 0, 0)     ## how much of each gait shows in the body, eased
var phase := randf()
var beat := 0.0           ## strides a second
var duty := 0.7           ## the part of a stride a foot stands
var going := 0.0          ## 0 standing, 1 travelling
var off := PackedFloat32Array(LANDS[0])
var pad := PackedVector3Array()    ## where each foot is, in the scene
var base := PackedFloat32Array()   ## the height of the ground beneath it
var yaw := PackedFloat32Array()    ## which way it points
var air := PackedFloat32Array([-1.0, -1.0, -1.0, -1.0])  ## how far through its swing, or -1 on the ground
var stood := PackedFloat32Array([0.5, 0.5, 0.5, 0.5])    ## how far through its stance
var rooted := false       ## told to stay put, wherever the feet are
var spent := PackedByteArray([0, 0, 0, 0])   ## set by whoever poses the leg: it is stretched as far back as it goes, so the foot must leave
var _home := PackedVector3Array()  # beneath the joint it hangs from, as sculpted
var _from := PackedVector3Array()
var _to := PackedVector3Array()
var _turn := PackedFloat32Array()
var _rest := PackedByteArray([0, 0, 0, 0])   # has it stood since its last step?
var _hurry := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])  # a step out of turn, and how long it takes
var _level := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])   # the height it expects to land at,
var _left := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])   # when in its cycle it left the ground
var _led := PackedByteArray([0, 0, 0, 0])   # is it going to a place it was sent?
var _spot := PackedVector3Array([Vector3.INF, Vector3.INF, Vector3.INF, Vector3.INF])  # and where that was felt for
var _k: Dictionary

func setup(kind: String, at: Array[Transform3D], size: float) -> void:
	_k = KIND[kind]
	crawl = kind == "mirejaw"
	tall = at[BeastRig.L + BeastRig.SCAP].origin.y * size
	if crawl: off = PackedFloat32Array([0.42, 0.92, 0.0, 0.5])
	for i in 4:
		var foot := at[(BeastRig.L if i % 2 == 0 else BeastRig.R) + (BeastRig.FHOOF if i < 2 else BeastRig.HHOOF)].origin * size
		_home.append(Vector3(foot.x, 0, foot.z))
		pad.append(_home[i])
		_from.append(_home[i])
		_to.append(_home[i])
		base.append(0.0)
		yaw.append(0.0)
		_turn.append(0.0)

## Puts all four feet beneath a body that stands at `here`, facing `face`.
func place(here: Vector3, face: float, ground: Callable) -> void:
	for i in 4:
		pad[i] = here + _home[i].rotated(Vector3.UP, face)
		pad[i].y = ground.call(pad[i]) if ground.is_valid() else here.y
		base[i] = pad[i].y
		yaw[i] = face
		air[i] = -1.0

## The body was moved by something other than its feet: they go with it.
func shift(by: Vector3) -> void:
	for i in 4:
		pad[i] += by
		_from[i] += by
		_to[i] += by
		base[i] += by.y

## Sends a foot somewhere at once, out of its turn: `ahead` of where it would stand, within `secs`.
func leap(i: int, here: Vector3, face: float, ahead: float, secs: float) -> void:
	air[i] = 0.0
	_from[i] = pad[i]
	_hurry[i] = secs
	_led[i] = 1
	_to[i] = here + (_home[i] + Vector3(0, 0, ahead)).rotated(Vector3.UP, face)
	_to[i].y = base[i]
	_turn[i] = yaw[i]

func step(dt: float, here: Vector3, face: float, vel: Vector3, spin: float, slow: float, ground: Callable) -> void:
	var speed := Vector2(vel.x, vel.z).length()
	var v := speed / sqrt(9.8 * tall)   # as a pendulum of its height would feel it
	going = move_toward(going, smoothstep(0.03, 0.22, v), dt * 5.0)
	var g: Vector2 = _k.gaits
	var sticky := 0.93   # a gait is given up later than it is taken up, so it never dithers
	gait = GALLOP if v > g.y * (sticky if gait == GALLOP else 1.0) else TROT if v > g.x * (sticky if gait >= TROT else 1.0) else WALK
	var goal := Vector3(float(gait == WALK), float(gait == TROT), float(gait == GALLOP))
	weight = weight.lerp(goal, 1.0 - exp(-dt * 7.0))
	duty = (minf(0.165 + 0.72 * exp(-v), 0.74 - 0.12 * (1.0 - going)) if not crawl else lerpf(0.66, 0.38, minf(v * 0.5, 1.0))) + slow * 0.05
	var stride: float = tall * ((0.65 + 1.42 * v) * _k.stride if not crawl else 1.25 + 0.40 * v)
	beat = (speed + (absf(spin) * _home[2].length() if crawl else 0.0)) / stride   # wide feet have a long way round
	# a standing animal steps only to bring its feet back beneath it
	var moving := v > 0.05
	var astray := false
	var aloft := false
	if not moving:
		for i in 4:
			aloft = aloft or air[i] >= 0.0
			astray = astray or _stray(i, here, face) > 0.10
	if moving or astray or aloft: beat = maxf(beat, SPREAD + minf(absf(spin) * 0.8, 1.5) * (1.0 - going) + 0.4 * float(astray))
	var on := beat * dt
	phase = fposmod(phase + on, 1.0)
	if not crawl:   # one gait's footfall slides into the next's, never so fast that a foot would run backwards
		var lands := LANDS[gait]
		for i in 4: off[i] = fposmod(off[i] + clampf(wrapf(lands[i] - off[i], -0.5, 0.5), -on * 0.35, on * 0.35), 1.0)
	var track: Vector3 = _k.track
	var narrow := lerpf(1.0, track.dot(weight), going)
	for i in 4:
		var u := fposmod(phase - off[i], 1.0)
		if air[i] < 0.0:
			stood[i] = minf(u / duty, 1.0) if _rest[i] == 1 or u < duty else 0.0
			if u < duty * 0.9: _rest[i] = 1
			var out := _stray(i, here, face)
			var torn := not rooted and out > (0.6 if crawl else 0.48 if moving else 0.28)
			if rooted: pass
			elif spent[i] == 1 and stood[i] > 0.45: u = maxf(u, duty)
			elif (torn or spent[i] == 1) and (u < duty or _rest[i] == 0):   # the body has left faster than the foot's turn came: it comes now, and the rhythm mends itself later
				off[i] = fposmod(phase - duty, 1.0)
				u = duty
				_rest[i] = 1
			if u < duty or _rest[i] == 0 or not moving and (out < 0.045 or rooted): continue
			air[i] = 0.0
			_from[i] = pad[i]
			_turn[i] = yaw[i]
			_spot[i] = Vector3.INF
			_hurry[i] = 0.0
			_led[i] = 0
			u = fposmod(phase - off[i], 1.0)
			_left[i] = u - 0.05
		_rest[i] = 0
		var left := (1.0 - u) if u >= _left[i] else 0.0
		if _hurry[i] > 0.0: air[i] += dt / _hurry[i]
		elif left > 0.0: air[i] += (1.0 - air[i]) * (on / (left + on))   # it lands as its turn comes round, whatever has changed meanwhile
		else: air[i] += dt / 0.06
		if _led[i] == 0:
			# aim for where the body will be half way through the stance to come
			var till := left / beat + duty * 0.5 / beat if moving else 0.10
			var home := _home[i]
			home.x *= narrow
			if not crawl: home.z += (0.0 if i < 2 else 0.04) * tall * going
			var aim := here + vel.rotated(Vector3.UP, spin * till * 0.5) * till + home.rotated(Vector3.UP, face + spin * till)
			if i >= 2 and gait != GALLOP and moving and slow < 0.5:   # wolves set the hind foot in the print of the fore
				var gap := (_from[i - 2] if air[i - 2] >= 0.0 else pad[i - 2]) - aim
				gap.y = 0.0
				aim += gap * smoothstep(0.16, 0.08, gap.length() / tall)
			aim.y = _level[i]
			var first := _spot[i] == Vector3.INF   # feeling for the ground is dear: once a step, or twice if it turned out to lead elsewhere
			if first or air[i] > 0.5 and Vector2(aim.x - _spot[i].x, aim.z - _spot[i].z).length() > 0.12 * tall:
				aim.y = clampf(ground.call(aim), here.y - 0.7 * tall, here.y + 0.7 * tall) if ground.is_valid() else here.y   # it may be swimming
				_level[i] = aim.y
				_spot[i] = aim
			_to[i] = aim if first else _to[i].lerp(aim, 1.0 - exp(-dt * 30.0))
			_turn[i] = face + spin * till
		var k := minf(air[i], 1.0)
		var s := k * k * (3.0 - 2.0 * k) + 0.25 * k * (1.0 - k) * (1.0 - k) * going
		pad[i] = _from[i].lerp(_to[i], s)
		base[i] = pad[i].y
		yaw[i] = lerp_angle(yaw[i], _turn[i], minf(k * k, 1.0))
		if k >= 1.0:
			air[i] = -1.0
			stood[i] = 0.0
			_hurry[i] = 0.0

## How far a foot is from where it would like to stand, in heights of the withers.
func _stray(i: int, here: Vector3, face: float) -> float:
	var d := pad[i] - here - _home[i].rotated(Vector3.UP, face)
	return Vector2(d.x, d.z).length() / tall

## 0 as a foot leaves the ground, 1 at the height of its swing, 0 as it lands softly. Early or late, by `lean`.
const SOFT := 2.0
static func arc(k: float, lean: float) -> float:
	return pow(k, lean) * pow(1.0 - k, SOFT) * pow(lean + SOFT, lean + SOFT) / (pow(lean, lean) * pow(SOFT, SOFT)) if k > 0.0 and k < 1.0 else 0.0
