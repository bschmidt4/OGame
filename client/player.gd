class_name Player
extends CharacterBody3D
## Movement: run, sprint, jump, climb almost anything, swim. All of it spends stamina,
## and running out leaves you spent until the wheel refills.

signal fell(damage: float)
signal drowning
signal rolled
signal landed
signal hushed  ## the lock was lost

const RUN := 5.4
const SPRINT := 8.6
const GRAVITY := 21.0
const JUMP := 8.2
const CLIMB := 2.5
const CLIMBABLE := 1
const SOLID := 3

var avatar := Avatar.new()
var pivot := Node3D.new()
var shake := 0.0  # 0..1, from blasts nearby
var cam := Camera3D.new()
var yaw := 0.0
var pitch := -0.18
var zoom := 5.6
var fov := 58.0
var was := Vector3.ZERO       ## where and how we stood before the last step: drawn frames fall between two of them
var was_yaw := 0.0
var pace := 0.0               ## how fast the ground, wall or water goes by
var stepped := -9             ## when that was
var drift := Vector3.ZERO     ## how fast the camera's own point is moving
var since_look := 0.0         ## since the player last turned the view
var mode := Avatar.IDLE   # reported to others as the animation
var climbing := false
var wall := Vector3.ZERO  # normal of the surface being climbed
var mantle := 0.0
var lunge := 0.0
var stamina := 100.0
var max_stamina := 100.0
var spent := false
var since_use := 0.0
var facing := 0.0
var air_time := 0.0
var fall_speed := 0.0
var drown_clock := 0.0
var push_time := 0.0
var let_go := 0.0
var water := PackedFloat64Array([1e6, 0.0, 0.0, 0.0, 0.0])  # the river here: see Rivers.at
var frozen := true
var attack_time := 0.0
var heavy := false         ## the swing under way is a great one
var plunge := false        ## a blow that falls with us
var roll := 0.0            ## seconds left of a dodge
var roll_dir := Vector3.ZERO
var want_roll := 0.0       ## a press just before we are free still counts
var stagger := 0.0
var busy := 0.0            ## eating: slow, and no rolling out of it
var target: Node3D         ## what the eyes are locked on
var tall := 1.2            ## how high up on it to look
var auto: Variant = null  # scripted input for tests: {move: Vector2, jump, sprint}

func _ready() -> void:
	collision_layer = 4
	collision_mask = SOLID
	floor_max_angle = deg_to_rad(47)
	floor_snap_length = 0.45
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	add_child(cs)
	add_child(avatar)
	pivot.top_level = true
	add_child(pivot)
	cam.fov = 58
	cam.near = 0.08
	cam.far = 5200
	pivot.add_child(cam)
	cam.make_current()
	avatar.ground = _floor_under

## Height of the floor beside us, for planting feet.
func _floor_under(off: Vector3) -> float:
	var hit := _ray(position + off + Vector3.UP * 0.5, Vector3.DOWN * 0.95, SOLID)
	return hit.position.y - position.y if hit and is_on_floor() else NAN

func look(rel: Vector2, sens: float) -> void:
	if target: return
	since_look = 0.0
	yaw -= rel.x * sens
	pitch = clampf(pitch - rel.y * sens, -1.35, 0.95)

func _pressed(a: String) -> bool:
	return auto.get(a, false) if auto != null else (Input.is_action_pressed(a) and not frozen)

func _just(a: String) -> bool:
	if auto != null:
		var v: bool = auto.get(a, false)
		if v:
			auto[a] = false
		return v
	return Input.is_action_just_pressed(a) and not frozen

func _spend(x: float) -> void:
	stamina -= x
	since_use = 0.0
	if stamina <= 0.0:
		stamina = 0.0
		spent = true

func _ray(from: Vector3, dir: Vector3, mask: int) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir, mask, [get_rid()]))

func step(dt: float) -> void:
	was = position
	was_yaw = rotation.y
	stepped = Engine.get_physics_frames()
	avatar.position = Vector3.ZERO  # it measures its own speed, so not from where it was last drawn
	avatar.rotation.y = 0.0
	var move: Vector2 = auto.get("move", Vector2.ZERO) if auto != null else (Vector2.ZERO if frozen else Input.get_vector("left", "right", "forward", "back"))
	var wish := Basis(Vector3.UP, yaw) * Vector3(move.x, 0, move.y)
	since_use += dt
	attack_time = maxf(attack_time - dt, 0.0)
	busy = maxf(busy - dt, 0.0)
	stagger = maxf(stagger - dt, 0.0)
	want_roll = maxf(want_roll - dt, 0.0)
	if not climbing and _just("drop"): want_roll = 0.22
	let_go = maxf(let_go - dt, 0.0)
	var in_water := position.y < water_level() - 1.15
	if climbing or in_water or mantle > 0.0:
		roll = 0.0
		plunge = false
		avatar.plunging = false
	if mantle > 0.0:
		_mantle(dt)
	elif climbing:
		_climb(dt, move)
	elif in_water:
		_swim(dt, wish)
	else:
		_walk(dt, wish)
	if since_use > 0.7 and (is_on_floor() or in_water and move == Vector2.ZERO) and not climbing:
		stamina = minf(stamina + dt * (34.0 if not spent else 24.0), max_stamina)
		if stamina >= max_stamina:
			spent = false
	rotation.y = lerp_angle(rotation.y, facing, 1.0 - exp(-dt * 13.0))
	var sp := velocity.length() if climbing else Vector2(velocity.x, velocity.z).length()
	var turn := wrapf(yaw + PI - rotation.y, -PI, PI)
	if target: turn = wrapf(atan2(target.global_position.x - global_position.x, target.global_position.z - global_position.z) - rotation.y, -PI, PI)
	var see := Vector2(clampf(turn, -1.1, 1.1), clampf(pitch + 0.15, -0.6, 0.6)) if absf(turn) < 2.0 and attack_time <= 0.0 and roll <= 0.0 else Vector2.ZERO
	avatar.look = avatar.look.lerp(see, 1.0 - exp(-dt * 5.0))
	pace = sp
	avatar.guarding = target != null
	avatar.over = clampf(1.0 - mantle / 0.62, 0.01, 1.0) if mantle > 0.0 else 0.0

## Height of the water over our heads or under our feet: a river's if we are in one, else the sea's.
func water_level() -> float:
	return maxf(water[1], Cfg.WATER) if water[0] < 1.0 else Cfg.WATER

func _walk(dt: float, wish: Vector3) -> void:
	var on_floor := is_on_floor()
	if roll > 0.0:
		_tumble(dt)
		return
	if want_roll > 0.0 and on_floor and not spent and attack_time < 0.10 and stagger <= 0.12 and busy <= 0.0:
		_start_roll(wish)
		return
	if stagger > 0.0: wish *= 0.12
	var sprint := _pressed("sprint") and wish.length() > 0.3 and not spent and on_floor and attack_time <= 0.0 and busy <= 0.0
	var top := RUN
	if sprint:
		top = SPRINT
		_spend(dt * 11.0)
	if attack_time > 0.0:
		top *= 0.22 if heavy else 0.45
	if busy > 0.0:
		top *= 0.42
	if on_floor:  # wading
		top *= lerpf(1.0, 0.55, clampf((water_level() - position.y) / 1.15, 0.0, 1.0))
	var flat := Vector3(velocity.x, 0, velocity.z)
	flat = flat.move_toward(wish * maxf(top, flat.length() if not on_floor else 0.0), dt * (20.0 if stagger > 0.0 else 46.0 if on_floor else 11.0))
	velocity.y -= GRAVITY * dt
	if on_floor and stagger <= 0.0 and attack_time <= 0.0 and _just("jump"):
		velocity.y = JUMP
		floor_snap_length = 0.0
	velocity.x = flat.x
	velocity.z = flat.z
	if target and not sprint:
		facing = atan2(target.global_position.x - global_position.x, target.global_position.z - global_position.z)
	elif wish.length() > 0.1 and stagger <= 0.0:
		facing = atan2(wish.x, wish.z)
	fall_speed = maxf(-velocity.y, 0.0)
	if (on_floor or air_time < 0.15) and velocity.y <= 0.0 and flat.length() > 0.5:
		_step_up(flat.normalized(), dt)
	move_and_slide()
	floor_snap_length = 0.45
	if is_on_floor():
		if plunge:
			plunge = false
			avatar.plunging = false
			attack_time = 0.42
			landed.emit()
		if air_time > 0.2 and fall_speed > 17.0:
			fell.emit((fall_speed - 17.0) * 6.5)
		air_time = 0.0
	else:
		air_time += dt
	mode = Avatar.HIT if stagger > 0.05 else Avatar.AIR if air_time > 0.16 or not is_on_floor() and velocity.y > 3.0 else Avatar.SPRINT if sprint else Avatar.RUN if flat.length() > 0.6 else Avatar.IDLE
	# pushing into something steep starts a climb
	if wish.length() > 0.4 and not spent and let_go <= 0.0 and not plunge and (target == null or air_time > 0.05):
		var dir := wish.normalized()
		var hit := _ray(position + Vector3.UP * 0.95, dir * 0.75, SOLID)
		if hit and hit.normal.y < 0.68 and hit.normal.y > -0.35 and hit.collider.collision_layer & CLIMBABLE and dir.dot(-hit.normal) > 0.35:
			push_time += dt
			if push_time > (0.0 if air_time > 0.05 else 0.14):
				climbing = true
				wall = hit.normal
				velocity = Vector3.ZERO
				air_time = 0.0
				push_time = 0.0
		else:
			push_time = 0.0
	else:
		push_time = 0.0

func _start_roll(wish: Vector3) -> void:
	want_roll = 0.0
	roll = Bosses.ROLL
	roll_dir = wish.normalized() if wish.length() > 0.2 else Vector3(-sin(facing), 0, -cos(facing)) if target else Vector3(sin(facing), 0, cos(facing))
	facing = atan2(roll_dir.x, roll_dir.z)
	rotation.y = facing
	attack_time = 0.0
	avatar.swing = 0.0
	_spend(Bosses.ROLL_COST)
	mode = Avatar.ROLL
	rolled.emit()

## Quick at first, then gathering the feet.
func _tumble(dt: float) -> void:
	roll -= dt
	var k := 1.0 - roll / Bosses.ROLL
	var v := lerpf(9.6, 3.4, smoothstep(0.25, 1.0, k))
	velocity = Vector3(roll_dir.x * v, velocity.y - GRAVITY * dt, roll_dir.z * v)
	facing = atan2(roll_dir.x, roll_dir.z)
	_step_up(roll_dir, dt)
	move_and_slide()
	air_time = 0.0 if is_on_floor() else air_time + dt
	mode = Avatar.ROLL
	if roll <= 0.0 or air_time > 0.25:
		roll = 0.0
		mode = Avatar.RUN

## Knocked back by a blow. A hard one takes our balance for a moment.
func shove(push: Vector3) -> void:
	if roll > 0.0 or push.length() < 0.5: return
	if climbing: _release()
	velocity = Vector3(push.x, maxf(velocity.y, 0.0), push.z)
	if push.length() > 4.0:
		stagger = clampf(push.length() * 0.045, 0.22, 0.55)
		attack_time = 0.0
		avatar.swing = 0.0
		plunge = false
		avatar.plunging = false

## Lifts the feet over stairs, kerbs and rubble too low to climb.
func _step_up(dir: Vector3, dt: float) -> void:
	var from := position + dir * 0.5 + Vector3.UP * 0.62
	var hit := _ray(from, Vector3.DOWN * 0.6, SOLID)
	if not hit or hit.normal.y < 0.75:
		return
	var rise: float = hit.position.y - position.y
	if rise < 0.06 or rise > 0.52 or not test_move(global_transform, dir * 0.12):
		return
	var lift := Vector3.UP * minf(rise + 0.03, dt * 7.0)
	if not test_move(global_transform, lift):
		position += lift
		velocity.y = 0.0

func _climb(dt: float, move: Vector2) -> void:
	mode = Avatar.CLIMB
	if _just("drop") or spent:
		_release()
		return
	var into := -wall
	var hit := _ray(position + Vector3.UP * 0.95 + wall * 0.35, into * 1.5, SOLID)
	if not hit:
		hit = _ray(position + Vector3.UP * 0.35 + wall * 0.35, into * 1.5, SOLID)
		if hit and move.y < 0.1:
			_start_mantle()  # hands are over the edge, feet are not
			return
	if not hit or not hit.collider.collision_layer & CLIMBABLE:
		_release()
		return
	wall = wall.slerp(hit.normal, 1.0 - exp(-dt * 12.0)).normalized() if wall.dot(hit.normal) < 0.999 else hit.normal
	if wall.y > 0.72:  # it levelled out: stand up
		climbing = false
		return
	var side := Vector3.UP.cross(wall).normalized()
	var up := wall.cross(side).normalized()
	var v := side * move.x + up * -move.y
	if lunge > 0.0:
		lunge -= dt
		v = v.normalized() * 2.6 if v.length() > 0.1 else up * 2.6
	elif _just("jump"):
		if move.y > 0.5:  # kick away from the wall
			velocity = wall * 5.0 + Vector3.UP * 5.0
			climbing = false
			let_go = 0.35
			return
		lunge = 0.32
		_spend(17.0)
	velocity = v * CLIMB
	if move.length() > 0.1 and lunge <= 0.0:
		_spend(dt * 6.5)
	since_use = 0.0
	# stay pressed against the surface
	var gap: float = (position + Vector3.UP * 0.95 - hit.position).dot(wall)
	velocity += wall * (0.42 - gap) * 9.0
	facing = atan2(into.x, into.z)
	move_and_slide()
	if is_on_floor() and move.y > 0.1:
		climbing = false
	elif move.y < -0.1 and not _ray(position + Vector3.UP * 1.75 + wall * 0.3, into * 1.6, SOLID) and not _ray(position + Vector3.UP * 1.2 + wall * 0.3, into * 1.2, SOLID):
		_start_mantle()

func _release() -> void:
	climbing = false
	let_go = 0.4
	velocity = wall * 1.5

func _start_mantle() -> void:
	climbing = false
	mantle = 0.62

func _mantle(dt: float) -> void:
	mode = Avatar.CLIMB
	mantle -= dt
	var into := Vector3(-wall.x, 0, -wall.z).normalized()
	velocity = Vector3.UP * 4.2 if mantle > 0.28 else into * 3.6 + Vector3.UP * 0.8
	move_and_slide()
	if mantle <= 0.0 or (mantle < 0.24 and is_on_floor()):
		mantle = 0.0
		velocity = into * 1.5

func _swim(dt: float, wish: Vector3) -> void:
	mode = Avatar.SWIM
	air_time = 0.0
	var fast := _pressed("sprint") and not spent
	var flat := Vector3(velocity.x, 0, velocity.z).lerp(wish * (4.6 if fast else 2.9) + Vector3(water[2], 0, water[3]) * (0.7 + 2.2 * water[4]), 1.0 - exp(-dt * 4.0))
	velocity = Vector3(flat.x, maxf((water_level() - 1.32 - position.y) * 5.0, -9.0), flat.z)
	if spent:
		velocity *= 0.4
		drown_clock += dt
		if drown_clock > 1.6:
			drown_clock = 0.0
			drowning.emit()
	elif wish.length() > 0.1:
		_spend(dt * (8.0 if fast else 3.2))
	if wish.length() > 0.1:
		facing = atan2(wish.x, wish.z)
	move_and_slide()
	# climb out where the shore is steep
	if wish.length() > 0.4 and not spent:
		var hit := _ray(position + Vector3.UP * 1.2, wish.normalized() * 0.8, CLIMBABLE)
		if hit and hit.normal.y < 0.68:
			climbing = true
			wall = hit.normal

## Moves the limbs. Once for every drawn frame, unlike `step`.
func act(dt: float, dead := false) -> void:
	avatar.animate(dt, Avatar.DEAD if dead else mode, 0.0 if dead else pace)

## Stands the body where it is between two steps, so that it glides however fast the screen is. Returns that place.
func _between() -> Vector3:
	var k := Engine.get_physics_interpolation_fraction() if Engine.get_physics_frames() - stepped <= 1 and was.distance_to(position) < 2.0 else 1.0
	var at := was.lerp(position, k)
	avatar.global_position = at
	avatar.rotation.y = lerp_angle(was_yaw, rotation.y, k) - rotation.y
	return at

## Draws x after `to` as a damped spring would, arriving in about `time` without overshooting. Returns [place, speed].
static func ease_to(x: float, to: float, speed: float, time: float, dt: float) -> Array[float]:
	var w := 2.0 / time
	var fade := exp(-w * dt)
	var gap := x - to
	var t := (speed + w * gap) * dt
	return [to + (gap + t) * fade, (speed - w * t) * fade]

## Our body leads and the view follows: loosely along the ground, more loosely still up and down, so that steps and
## jumps don't jolt it. It never falls far behind.
func _follow(eye: Vector3, dt: float) -> void:
	if pivot.position.distance_to(eye) > 8.0:
		pivot.position = eye
		drift = Vector3.ZERO
		return
	var side := 0.09 if target else 0.17
	var rise := 0.12 if target or velocity.y < -9.0 else 0.34 if air_time > 0.0 else 0.24
	for i in 3:
		var e := ease_to(pivot.position[i], eye[i], drift[i], rise if i == 1 else side, dt)
		pivot.position[i] = e[0]
		drift[i] = e[1]
	var off := pivot.position - eye
	var flat := Vector2(off.x, off.z).limit_length(1.7)
	pivot.position = eye + Vector3(flat.x, clampf(off.y, -1.3, 1.6), flat.y)

func update_camera(dt: float) -> void:
	var eye := _between() + Vector3.UP * (1.45 if mode != Avatar.SWIM else 1.7)
	_follow(eye, dt)
	since_look += dt
	if auto == null and target == null and since_look > 1.2 and not climbing:  # comes round behind us by itself on a long curve
		var across := velocity.dot(Basis(Vector3.UP, yaw).x) / RUN
		yaw -= clampf(across, -1.0, 1.0) * 0.45 * smoothstep(1.2, 2.4, since_look) * dt
	if target and (not is_instance_valid(target) or not target.is_inside_tree() or target.global_position.distance_to(global_position) > 36.0):
		target = null
		hushed.emit()
	var room := 0.0
	if target:  # keep both of us in the picture
		var to := target.global_position + Vector3.UP * tall - pivot.global_position
		var flat := Vector2(to.x, to.z).length()
		if flat > 0.6:
			yaw = lerp_angle(yaw, atan2(-to.x, -to.z), 1.0 - exp(-dt * 9.0))
		pitch = lerpf(pitch, clampf(atan2(to.y, maxf(flat, 2.5)) * 0.55 - 0.16, -0.9, 0.42), 1.0 - exp(-dt * 7.0))
		room = clampf(tall - 0.6, 0.0, 2.2) * 0.8
	var soft := 1.0 - exp(-dt * 26.0)  # takes the edge off the mouse, too quickly to feel late
	pivot.rotation = Vector3(lerpf(pivot.rotation.x, pitch, soft), lerp_angle(pivot.rotation.y, yaw, soft), 0)
	var aside := _ray(eye, pivot.position - eye, SOLID) if pivot.position.distance_to(eye) > 0.05 else {}  # trailing us round a corner, it must not end up in the wall
	if aside:
		pivot.position = aside.position.lerp(eye, 0.25)
		drift = Vector3.ZERO
	var want := room + zoom + (0.6 if mode == Avatar.SPRINT else 0.0)
	var back := pivot.basis.z
	var hit := _ray(pivot.position, back * (want + 0.3), SOLID)
	if hit:
		want = maxf(pivot.position.distance_to(hit.position) - 0.3, 0.5)
	cam.position.z = want if want < cam.position.z else lerpf(cam.position.z, want, 1.0 - exp(-dt * 3.2))
	cam.fov = lerpf(cam.fov, fov + (7.0 if mode == Avatar.SPRINT else 0.0), 1.0 - exp(-dt * 2.6))
	var dry := water_level() + 0.25  # the camera stays out of the water
	if cam.global_position.y < dry and position.y > dry - 2.5:
		cam.global_position.y = dry
	shake = maxf(shake - dt * 1.6, 0.0)
	cam.h_offset = sin(Time.get_ticks_msec() * 0.061) * shake * shake * 0.35
	cam.v_offset = cos(Time.get_ticks_msec() * 0.083) * shake * shake * 0.35
	avatar.visible = cam.position.z > 0.9
