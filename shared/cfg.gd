class_name Cfg
## Constants every process must agree on. Bump PROTO when messages change.

const PROTO := 8
const SEED := 20261223
const TERRAIN := 7           ## bump when the generator changes shape: saved buildings would float
const REGION := 512          ## metres per region side; each region is one server
const CHUNK := 64            ## metres per terrain chunk (8x8 chunks per region)
const INTEREST := 160.0      ## how far a client sees entities, and links to neighbours
const HANDOFF_MARGIN := 6.0  ## metres past a border before authority moves (stops ping-pong)
const COORD_PORT := 7700     ## public; COORD_PORT+1 is the servers-only link
const REGION_PORTS := 7710   ## first region port
const REGION_PORT_COUNT := 400
const WATER := 0.0
const LAVA := 30.0          ## level of the fire lakes; only volcanic ground ever dips below it
const DAY := 1440.0          ## seconds per in-game day
const CELL := 4.0            ## building grid
const STOREY := 3.0
const CLAIM_R := 28.0
const REACH := 5.5
const SPAWN := Vector2(256, 256)
const PEACE := 60.0          ## no fighting between players this close to where everyone wakes
const COMMONS := 40.0        ## and no building, so nobody can wall the newcomers in

static func from_spawn(x: float, z: float) -> float:
	return Vector2(x - SPAWN.x, z - SPAWN.y).length()

static func region_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / REGION), floori(z / REGION))

## Metres outside region r (0 when inside).
static func outside(r: Vector2i, x: float, z: float) -> float:
	var lx := x - float(r.x) * REGION
	var lz := z - float(r.y) * REGION
	return maxf(maxf(-lx, lx - REGION), maxf(maxf(-lz, lz - REGION), 0.0))

## Metres from a place inside region r to its nearest border.
static func inside(r: Vector2i, x: float, z: float) -> float:
	var lx := x - float(r.x) * REGION
	var lz := z - float(r.y) * REGION
	return minf(minf(lx, REGION - lx), minf(lz, REGION - lz))

## 0..1, where 0 is midnight and 0.5 is noon. Everyone shares one clock.
static func day_time(unix: float) -> float:
	return fposmod(unix / DAY, 1.0)

static func is_night(t: float) -> bool:
	return t < 0.23 or t > 0.79
