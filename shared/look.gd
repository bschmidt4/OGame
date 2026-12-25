class_name Look
## What a person looks like: one byte per choice, in the order of PARTS. Players choose it in the
## creator, the coordinator keeps it, and region servers pass it on to whoever is near.

## Name, and how many values it has. Shapes run from 0 to 10, with 5 as sculpted.
const PARTS := {
	"build": 2, "tall": 11, "frame": 11, "skin": 10, "hair": 9, "hair_colour": 12, "eyes": 8, "beard": 5,
	"jaw": 11, "nose": 11, "cheeks": 11, "chin": 11, "ears": 11, "marks": 7, "dye": 8,
}
const HAIR := ["crop", "tail", "bob", "braid", "knot", "curls", "locs", "crest", ""]
const HAIR_NAMES := ["Tousled", "Ponytail", "Bob", "Braid", "Topknot", "Curls", "Locs", "Crest", "Shaved"]
const BEARD := ["", "", "moustache", "beard", "long_beard"]
const BEARD_NAMES := ["None", "Stubble", "Moustache", "Full", "Long"]
const MARK_NAMES := ["None", "Freckles", "Scar", "Cheek stripes", "Eye band", "Brow dots", "Chin lines"]
const SHAPES := ["jaw", "nose", "cheeks", "chin", "ears"]  ## also the morph targets of the meshes, in order
## Ten steps across the range of the Monk scale, warmed to suit the light here.
const SKIN: Array[Color] = [Color(0.91, 0.74, 0.62), Color(0.89, 0.70, 0.565), Color(0.86, 0.645, 0.50), Color(0.81, 0.58, 0.42), Color(0.72, 0.49, 0.34), Color(0.62, 0.41, 0.28), Color(0.52, 0.335, 0.23), Color(0.425, 0.27, 0.185), Color(0.335, 0.21, 0.15), Color(0.26, 0.165, 0.125)]
const HAIR_COLOUR: Array[Color] = [Color(0.09, 0.08, 0.09), Color(0.17, 0.11, 0.08), Color(0.30, 0.18, 0.10), Color(0.44, 0.28, 0.16), Color(0.52, 0.23, 0.11), Color(0.66, 0.33, 0.14), Color(0.74, 0.56, 0.30), Color(0.88, 0.76, 0.52), Color(0.70, 0.665, 0.62), Color(0.18, 0.40, 0.46), Color(0.44, 0.24, 0.50), Color(0.72, 0.34, 0.42)]
const EYES: Array[Color] = [Color(0.34, 0.22, 0.12), Color(0.18, 0.11, 0.07), Color(0.46, 0.34, 0.16), Color(0.26, 0.44, 0.28), Color(0.22, 0.44, 0.62), Color(0.40, 0.46, 0.52), Color(0.66, 0.46, 0.12), Color(0.42, 0.30, 0.56)]
const DYE: Array[Color] = [Color(0.18, 0.46, 0.62), Color(0.70, 0.27, 0.20), Color(0.30, 0.48, 0.26), Color(0.50, 0.32, 0.58), Color(0.80, 0.56, 0.20), Color(0.24, 0.32, 0.54), Color(0.86, 0.82, 0.72), Color(0.17, 0.17, 0.19)]

static func at(look: PackedByteArray, part: String) -> int:
	return look[PARTS.keys().find(part)]

static func with(look: PackedByteArray, part: String, v: int) -> PackedByteArray:
	var out := look.duplicate()
	out[PARTS.keys().find(part)] = posmod(v, PARTS[part])
	return out

static func ok(v: Variant) -> bool:
	if not v is PackedByteArray or v.size() != PARTS.size():
		return false
	var i := 0
	for n: int in PARTS.values():
		if v[i] >= n:
			return false
		i += 1
	return true

## Somebody plausible. The same seed always gives the same person.
static func random(seed_ := randi()) -> PackedByteArray:
	var r := RandomNumberGenerator.new()
	r.seed = hash(seed_)
	var d := {}
	for k: String in PARTS:
		d[k] = r.randi() % int(PARTS[k])
	for k: String in ["tall", "frame", "jaw", "nose", "cheeks", "chin"]:
		d[k] = clampi(roundi(r.randfn(5.0, 2.2)), 0, 10)
	d.ears = clampi(roundi(r.randfn(0.0, 1.5)), 0, 10) if r.randf() < 0.8 else r.randi_range(6, 10)
	d.hair_colour = r.randi_range(0, 8) if r.randf() < 0.9 else r.randi_range(9, 11)
	if d.skin > 5 and r.randf() < 0.85:
		d.hair_colour = r.randi_range(0, 2)
	d.beard = r.randi_range(1, 4) if d.build == 0 and r.randf() < 0.5 else 0
	d.marks = r.randi_range(1, 6) if r.randf() < 0.45 else 0
	return PackedByteArray(d.values())
