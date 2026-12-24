class_name Bosses
## Every great foe and every attack it knows, as plain numbers. The server judges blows from this and the
## client moves the body by it, so what is seen and what hurts are one and the same.
##
## A move runs on its own clock. `pause` is where it may hang in the air for up to `hold` seconds, to
## catch whoever rolls at the first twitch. `turn` is how long it still follows its target. `drive` is
## ground covered: [from, to, metres]. `leap` lands it on whoever it aimed at when `lock` passed.
## `then` lists what may follow while someone is still near; `range` is how far away it is begun.
## Blows: arc (a sector `a` either side of straight ahead, or behind with `back`), line (`r` long, `w`
## wide), disc (round a point `at` metres ahead), ring (runs outwards at `v`; `low` ones can be jumped,
## `a` narrows it to a sector) and mark (bursts under everyone's feet after `wait`).

const LAG := 0.15          ## blows are judged this long after they fall, by when everyone has seen them
const ROLL := 0.62         ## seconds a dodge lasts...
const SAFE := 0.46         ## ...and how long of it nothing can touch you
const ROLL_COST := 17.0
const SWING_COST := 8.0
const HEAVY_COST := 20.0
const WAIT := [320, 850, 850]        ## milliseconds between swings: light, heavy, falling
const FORCE := [1.0, 2.1, 1.6]       ## what each does to flesh...
const SHOCK := [1.0, 2.7, 2.3]       ## ...and to a great foe's footing
const DOWN := 5.5          ## seconds a broken foe kneels
const CRIT := 3.6          ## the first blow against one that kneels
const EMPTY := 6.0         ## seconds alone before it goes back to sleep
const RISE := 3.4          ## waking up, before it does anything
const RAGE := 3.0          ## the change at half its strength; nothing hurts it meanwhile
const CROWD := 0.6         ## extra strength for each further person

const KIND := {
	"warden": {
		"title": "Orrin, Warden of the Drowned Sun", "fell": "THE DROWNED SUN SETS",
		"hp": 1500.0, "stance": 105.0, "arena": 16.5, "field": 24.0, "notice": 15.0, "body": 1.1, "size": 2.0,
		"walk": 2.1, "run": 6.2, "turn": 2.7, "near": 5.0, "rest": [0.35, 1.25], "rage_at": 0.55, "after_rage": "nova",
		"moves": {
			"cleave": {"len": 1.75, "turn": 0.62, "pause": 0.62, "hold": 0.45, "drive": [[0.70, 0.95, 1.6]], "range": [0.0, 6.5], "weight": 3.0, "then": {"backhand": 0.62},
				"hits": [{"t": 0.92, "kind": "arc", "r": 6.4, "a": 1.45, "dmg": 30.0, "push": 6.0}]},
			"backhand": {"len": 1.55, "turn": 0.38, "drive": [[0.35, 0.62, 1.8]], "then": {"overhead": 0.40, "spin": 0.35},
				"hits": [{"t": 0.60, "kind": "arc", "r": 6.4, "a": 1.45, "dmg": 28.0, "push": 6.0}]},
			"overhead": {"len": 2.25, "turn": 0.85, "pause": 0.85, "hold": 0.85, "drive": [[0.92, 1.10, 1.4]], "range": [1.5, 7.0], "weight": 2.6, "then": {"cleave": 0.25},
				"hits": [{"t": 1.10, "kind": "line", "r": 7.4, "w": 1.5, "dmg": 46.0, "push": 9.0}, {"t": 1.70, "kind": "line", "r": 13.0, "w": 1.3, "dmg": 30.0, "push": 8.0, "phase": 2}]},
			"thrust": {"len": 1.95, "turn": 0.72, "pause": 0.72, "hold": 0.30, "drive": [[0.80, 1.05, 5.0]], "range": [5.5, 11.0], "weight": 3.0, "then": {"cleave": 0.45, "backhand": 0.25},
				"hits": [{"t": 1.02, "kind": "line", "r": 7.0, "w": 1.25, "dmg": 38.0, "push": 10.0}]},
			"stomp": {"len": 1.60, "turn": 0.40, "range": [0.0, 4.0], "weight": 1.6, "then": {"backhand": 0.35},
				"hits": [{"t": 0.78, "kind": "disc", "r": 2.6, "at": 1.0, "dmg": 26.0, "push": 9.0}, {"t": 0.80, "kind": "ring", "v": 13.0, "r": 11.0, "low": true, "dmg": 18.0, "push": 5.0}]},
			"round": {"len": 1.75, "turn": 0.0, "range": [0.0, 5.5], "weight": 5.0, "behind": true, "then": {"cleave": 0.35}, "whirl": [0.55, 1.05, 1.0],
				"hits": [{"t": 0.80, "kind": "arc", "r": 6.0, "a": 3.2, "dmg": 26.0, "push": 8.0}]},
			"leap": {"len": 2.45, "turn": 0.75, "lock": 0.85, "leap": [0.85, 1.55], "range": [8.5, 40.0], "weight": 3.0, "then": {"cleave": 0.35},
				"hits": [{"t": 1.55, "kind": "disc", "r": 4.4, "at": 1.4, "dmg": 48.0, "push": 11.0}, {"t": 1.58, "kind": "ring", "v": 13.0, "r": 14.0, "low": true, "dmg": 20.0, "push": 5.0, "phase": 2}]},
			"spin": {"len": 2.50, "turn": 0.70, "drive": [[0.75, 1.70, 5.0]], "range": [2.0, 8.0], "weight": 2.2, "phase": 2, "whirl": [0.70, 1.70, 2.0],
				"hits": [{"t": 0.95, "kind": "arc", "r": 6.2, "a": 3.2, "dmg": 26.0, "push": 5.0}, {"t": 1.45, "kind": "arc", "r": 6.2, "a": 3.2, "dmg": 30.0, "push": 9.0}]},
			"crescent": {"len": 1.95, "turn": 0.70, "range": [8.0, 40.0], "weight": 3.4, "phase": 2, "then": {"crescent2": 0.7},
				"hits": [{"t": 0.92, "kind": "ring", "v": 17.0, "r": 26.0, "a": 0.62, "dmg": 28.0, "push": 7.0}]},
			"crescent2": {"len": 1.75, "turn": 0.40, "phase": 2, "then": {"leap": 0.4, "thrust": 0.4},
				"hits": [{"t": 0.66, "kind": "ring", "v": 17.0, "r": 26.0, "a": 0.62, "dmg": 28.0, "push": 7.0}]},
			"nova": {"len": 3.70, "turn": 0.5, "range": [0.0, 9.0], "weight": 1.5, "phase": 2,
				"hits": [{"t": 2.20, "kind": "disc", "r": 9.0, "at": 0.0, "dmg": 55.0, "push": 14.0}]},
		},
	},
	"rimefang": {
		"title": "Vharn, the Rimefang", "fell": "THE LONG WINTER BREAKS",
		"hp": 1150.0, "stance": 85.0, "arena": 16.0, "field": 23.0, "notice": 14.0, "body": 1.5, "size": 2.7,
		"walk": 2.6, "run": 9.0, "turn": 3.6, "near": 4.4, "rest": [0.30, 1.05], "rage_at": 0.55, "after_rage": "howl",
		"moves": {
			"snap": {"len": 1.20, "turn": 0.42, "drive": [[0.45, 0.62, 1.8]], "range": [0.0, 5.5], "weight": 3.0, "then": {"swipe": 0.55, "hop": 0.15},
				"hits": [{"t": 0.60, "kind": "line", "r": 4.9, "w": 1.35, "dmg": 26.0, "push": 5.0}]},
			"swipe": {"len": 1.25, "turn": 0.40, "drive": [[0.42, 0.62, 1.5]], "range": [0.0, 5.0], "weight": 2.6, "then": {"swipe2": 0.68},
				"hits": [{"t": 0.60, "kind": "arc", "r": 4.9, "a": 1.25, "dmg": 24.0, "push": 5.0}]},
			"swipe2": {"len": 1.65, "turn": 0.45, "pause": 0.45, "hold": 0.55, "drive": [[0.50, 0.72, 2.0]], "then": {"pounce": 0.30, "hop": 0.35, "snap": 0.2},
				"hits": [{"t": 0.70, "kind": "arc", "r": 5.1, "a": 1.25, "dmg": 30.0, "push": 8.0}]},
			"pounce": {"len": 2.00, "turn": 0.72, "pause": 0.65, "hold": 0.60, "lock": 0.72, "leap": [0.75, 1.25], "range": [5.0, 14.0], "weight": 3.0, "then": {"swipe": 0.45, "tail": 0.15},
				"hits": [{"t": 1.25, "kind": "disc", "r": 3.3, "at": 1.6, "dmg": 38.0, "push": 9.0}]},
			"charge": {"len": 2.60, "turn": 0.80, "drive": [[0.90, 1.95, 17.0]], "range": [9.0, 40.0], "weight": 3.0, "then": {"tail": 0.35},
				"hits": [{"t": 0.95, "to": 1.95, "kind": "body", "r": 2.2, "at": 1.6, "dmg": 34.0, "push": 12.0}]},
			"tail": {"len": 1.45, "turn": 0.0, "range": [0.0, 6.0], "weight": 5.0, "behind": true, "then": {"swipe": 0.35, "hop": 0.35},
				"hits": [{"t": 0.62, "kind": "arc", "r": 6.0, "a": 1.5, "back": true, "dmg": 22.0, "push": 9.0}]},
			"hop": {"len": 0.95, "turn": 0.90, "drive": [[0.12, 0.55, -7.0]], "range": [0.0, 3.5], "weight": 1.0, "then": {"breath": 0.35, "pounce": 0.35}, "hits": []},
			"breath": {"len": 3.10, "turn": 0.80, "range": [3.0, 9.0], "weight": 1.8, "sweep": [0.95, 2.45, 0.75],
				"hits": [{"t": 1.05, "to": 2.45, "every": 0.32, "kind": "arc", "r": 9.5, "a": 0.34, "dmg": 11.0, "push": 2.0, "chill": true}]},
			"howl": {"len": 3.40, "turn": 0.6, "range": [4.0, 40.0], "weight": 2.4, "phase": 2,
				"hits": [{"t": 1.00, "kind": "mark", "wait": 0.95, "r": 2.1, "dmg": 28.0, "push": 6.0}, {"t": 1.55, "kind": "mark", "wait": 0.95, "r": 2.1, "dmg": 28.0, "push": 6.0}, {"t": 2.10, "kind": "mark", "wait": 0.95, "r": 2.1, "dmg": 28.0, "push": 6.0}]},
			"quake": {"len": 2.10, "turn": 0.55, "range": [0.0, 7.0], "weight": 2.0, "phase": 2, "then": {"pounce": 0.3},
				"hits": [{"t": 0.95, "kind": "disc", "r": 3.4, "at": 1.4, "dmg": 34.0, "push": 9.0}, {"t": 0.97, "kind": "ring", "v": 12.0, "r": 15.0, "low": true, "dmg": 20.0, "push": 5.0}]},
		},
	},
}

## Where in the drawn-out part of a move the clock stands, `t` seconds after it began.
static func eased(mv: Dictionary, hold: float, t: float) -> float:
	if hold <= 0.0 or not mv.has("pause") or t < mv.pause:
		return t
	return maxf(mv.pause, t - hold)

## Metres driven forward since the start of the move.
static func driven(mv: Dictionary, e: float) -> float:
	var d := 0.0
	for g: Array in mv.get("drive", []):
		var k := clampf((e - g[0]) / (g[1] - g[0]), 0.0, 1.0)
		d += g[2] * k
	return d

## How far a sweeping breath has swung from straight ahead.
static func swept(mv: Dictionary, e: float) -> float:
	if not mv.has("sweep"): return 0.0
	return lerpf(-mv.sweep[2], mv.sweep[2], smoothstep(mv.sweep[0], mv.sweep[1], e))

## Whether a blow catches a body standing at `to` (metres from the middle of the attacker, x right and
## y ahead) and `high` above the floor. Bodies are taken to be 0.35 m wide.
static func catches(h: Dictionary, to: Vector2, high: float, reach := 0.0, was := 0.0) -> bool:
	const FAT := 0.35
	if high > 5.5: return false
	match h.kind:
		"arc":
			if to.length() > h.r + FAT: return false
			if to.length() < 0.9: return true
			var a := absf(atan2(to.x, -to.y if h.get("back", false) else to.y))
			return a <= h.a + FAT / to.length()
		"line":
			return to.y > -0.6 and to.y < h.r + FAT and absf(to.x) < h.w + FAT and high < 4.0
		"disc", "body":
			return to.distance_to(Vector2(0, h.get("at", 0.0))) < h.r + FAT and high < 4.0
		"ring":
			var d := to.length()
			if d > h.r or d < was - FAT - 0.25 or d > reach + FAT: return false
			if h.has("a") and absf(atan2(to.x, to.y)) > h.a + FAT / maxf(d, 0.5): return false
			return high < (0.45 if h.get("low", false) else 2.4)
	return false

## What one swing does to a great foe's footing.
static func shock(item: Dictionary, style: int) -> float:
	return item.get("shock", 4.0 + item.get("dmg", 5) * 0.12) * SHOCK[style]
