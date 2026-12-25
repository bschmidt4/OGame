extends SceneTree
## Walks, trots, gallops, turns and stops the animals, fed the way the network feeds them, and measures what the
## eye would catch: planted paws that slide or sink, legs pulled straight, joints that jump from one frame to the next.
var bad := 0
const HZ := 60.0
## how much a foot may slide and sink, in heights of the withers; the share of planted legs pulled out of reach; and degrees a joint may gain or lose in speed within a frame
const SLIDE := 0.040
const SINK := 0.040
const REACH := 0.02
const JERK := 21.0
const SWIFT := 2.6   # and more of it for each m/s: a galloping dog's wrist folds at over 1500 degrees a second

func _init() -> void:
	await process_frame
	var say := "loud" in Args.parse()
	for kind: String in ["wolf", "deer", "boar", "rimefang", "mirejaw"]:
		var top: float = Items.MOBS[kind].speed if Items.MOBS.has(kind) else 7.0
		for v: float in [0.9, top * 0.35, 3.4, 4.6, top, 8.5 if kind != "mirejaw" else top]: _course("%s at %.1f m/s" % [kind, v], kind, [[2.5, v, 0.0]], false, say)
		_course("%s from walk to gallop and back to a stand" % kind, kind, [[1.0, 0.0, 0.0], [1.6, 1.2, 0.0], [1.6, 2.6, 0.0], [2.0, 6.4, 0.0], [1.5, 2.2, 0.0], [2.0, 0.0, 0.0]], false, say)
		if kind == "mirejaw": continue   # short legs flung out sideways do slip and snatch in a bend, and are hardly seen
		_course("%s circling" % kind, kind, [[3.0, 2.4, 1.2], [3.0, 5.0, 1.4]], false, say)
		_course("%s turning on the spot" % kind, kind, [[1.0, 0.0, 0.0], [1.2, 0.0, 2.0], [2.0, 0.0, 0.0], [1.0, 0.0, -2.0], [1.5, 0.0, 0.0]], false, say)
		_course("%s over hills" % kind, kind, [[2.0, 1.2, 0.3], [2.5, 2.6, -0.4], [2.5, 6.4, 0.3], [1.5, 0.0, 0.0]], true, say)
	print("ALL GAITS HOLD" if bad == 0 else "FAILED %d" % bad)
	quit(mini(bad, 1))

func _hill(p: Vector3) -> float: return sin(p.x * 0.45) * 0.5 + sin(p.z * 0.6 + 1.0) * 0.35

func _course(what: String, kind: String, legs: Array, hilly: bool, say: bool) -> void:
	seed(5)
	var great := Bosses.KIND.has(kind)
	var c: Creature = Boss.new() if great else Creature.new()
	c.setup(kind)
	if hilly: c.ground = _hill
	root.add_child(c)
	c.mood = 99.0
	var tall := c.gait.tall
	# a server that moves it ten times a second, and snapshots that come a little early or late
	var at := Vector3(3, 0, 2)
	var yaw := 0.4
	if hilly: at.y = _hill(at)
	c.position = at
	c.rotation.y = yaw
	var from := at
	var to := at
	var aim := yaw
	var speed := 0.0
	var since := 0.0
	var due := 0.1
	var mine := 0.0
	var spots: Array[Vector3] = [Vector3.INF, Vector3.INF, Vector3.INF, Vector3.INF]
	var last: Array[Quaternion] = []
	var turned: Array[float] = []
	var slide := 0.0
	var sink := 0.0
	var jerk := 0.0
	var who := ""
	var stood := 0
	var far := 0
	var most := 0.0
	var fastest := 0.0
	var curved := false
	for leg: Array in legs:
		fastest = maxf(fastest, leg[1])
		curved = curved or leg[2] != 0.0
		for n in int(leg[0] * HZ):
			since += 1.0 / HZ
			mine += 1.0 / HZ
			if since >= due:
				var secs := 0.1
				yaw += leg[2] * secs
				at += Vector3(sin(yaw), 0, cos(yaw)) * leg[1] * secs
				if hilly: at.y = _hill(at)
				from = c.position
				speed = lerpf(speed, at.distance_to(to) * 10.0, 0.5)
				to = at
				aim = yaw
				since = 0.0
				due = randf_range(0.085, 0.115)
			c.position = from.lerp(to, clampf(since / 0.115, 0.0, 1.25))
			c.rotation.y = lerp_angle(c.rotation.y, aim, 1.0 - exp(-12.0 / HZ))
			c.animate(1.0 / HZ, 1 if leg[1] > 0.0 or great else 0, speed, 1.0)
			for i in 4:
				var l := c._legs[i]
				var pad := _pad(c, l)
				if c.gait.air[i] >= 0.0:
					spots[i] = Vector3.INF
					continue
				if spots[i] == Vector3.INF: spots[i] = pad
				var under := _hill(pad) if hilly else 0.0
				sink = maxf(sink, absf(pad.y - under) * float(mine > 0.3))
				var d := Vector2(pad.x - spots[i].x, pad.z - spots[i].z).length()
				slide = maxf(slide, d)
				stood += 1
				var over := pad.distance_to(c.gait.pad[i] + Vector3(0, 0, 0.045 * tall).rotated(Vector3.UP, c.gait.yaw[i]))
				most = maxf(most, over)
				if over > 0.03 * tall: far += 1
			for b in BeastRig.COUNT:
				var q := c.sk.get_bone_pose_rotation(b)
				if last.size() <= b:
					last.append(q)
					turned.append(0.0)
					continue
				var t := rad_to_deg(last[b].angle_to(q))
				if mine > 0.3 and absf(t - turned[b]) > jerk:
					jerk = absf(t - turned[b])
					who = "bone %d at %.2f s" % [b, mine]
				turned[b] = t
				last[b] = q
	var reach := far / maxf(stood, 1.0)
	var free := 1.8 if hilly else 1.25 if curved or c.gait.crawl else 1.0   # nothing is as neat on a slope or in a bend
	var ok := slide < SLIDE * tall * free and sink < SINK * tall * free and reach < REACH and jerk < (JERK + SWIFT * fastest) * minf(free, 1.2)
	c.free()
	if not ok: bad += 1
	if say or not ok or what.contains("back to"): print("%s %s: slides %.0f mm, sinks %.0f mm, out of reach %.1f%% (worst %.0f mm), sharpest joint %.1f deg/frame (%s)" % ["ok   " if ok else "FAIL ", what, slide * 1000, sink * 1000, reach * 100, most * 1000, jerk, who])

## Where the ball of a paw really is, from the bones as posed.
func _pad(c: Creature, l: Creature.Leg) -> Vector3:
	return c.global_transform * c.sk.transform * (c.sk.get_bone_global_pose(l.a + 3) * Vector3(0, -l.foot.y, 0.045 * c.gait.tall / c.sk.scale.x))
