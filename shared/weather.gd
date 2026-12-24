class_name Weather
## The weather, as a pure function of place and time: every server and every player works out the
## same sky without a word between them. Fronts drift on one wind and change as they go.

const WIND := Vector2(8.0, 4.0)  ## metres a second; clouds and fronts ride on it
const FRONT := 5200.0
const SOAK := 45.0  ## seconds of steady rain to be wet through
const DOUSE := 0.45  ## rain this hard puts an open fire out
static var fixed := -1.0  ## tests can hold the sky still at this much cloud

## {cover 0..1, rain 0..1, storm 0..1, dust 0..1}. Rain is snow where it is cold enough: see WorldGen.snowiness.
static func at(w: WorldGen, x: float, z: float, now: float, c := Vector2.INF) -> Dictionary:
	if c == Vector2.INF:
		c = w.climate(x, z)
	var cover := sky(w, x, z, now, c)
	var dry := maxf(WorldGen.sandy(c), WorldGen.ashen(c))
	return {
		"cover": cover * (1.0 - 0.55 * dry),
		"rain": smoothstep(0.70, 0.94, cover) * (1.0 - dry),
		"storm": smoothstep(0.88, 1.0, cover) * (1.0 - dry),
		"dust": smoothstep(0.66, 0.92, cover) * WorldGen.sandy(c),
	}

## How much of the sky is cloud.
static func sky(w: WorldGen, x: float, z: float, now: float, c: Vector2) -> float:
	if fixed >= 0.0:
		return fixed
	var a := w.noise(x - now * WIND.x, z - now * WIND.y, FRONT, 501)
	var b := w.noise(x - now * WIND.x * 1.6, z + now * WIND.y * 0.4, FRONT * 0.42, 502)
	return clampf(0.44 + a * 0.95 + b * 0.38 + c.y * 0.12 + WorldGen.fenny(c) * 0.10, 0.10, 1.0)

## Seconds between strokes of lightning in a storm, and where: [seconds since the last, x, z offset]. Shared, like the rest.
static func bolt(w: WorldGen, now: float, storm: float) -> Array:
	var beat := floori(now / 7.0)
	if storm < 0.15 or w.rand01(beat, 0, 503) > storm:
		return [1e9, 0.0, 0.0]
	var a := w.rand01(beat, 1, 503) * TAU
	var far := 250.0 + 1500.0 * w.rand01(beat, 2, 503)
	return [now - (beat + w.rand01(beat, 3, 503) * 0.5) * 7.0, cos(a) * far, sin(a) * far]
