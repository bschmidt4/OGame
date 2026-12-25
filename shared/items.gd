class_name Items
## Every item, recipe, harvest table and loot table.

const DEF := {
	"wood": {"name": "Wood"}, "stone": {"name": "Stone"}, "fiber": {"name": "Flax fibre"},
	"hide": {"name": "Hide"}, "resin": {"name": "Cypress resin"}, "bitterroot": {"name": "Bitterroot", "food": 2}, "fang": {"name": "Mirejaw fang"}, "iron_ore": {"name": "Iron ore"}, "iron": {"name": "Iron ingot"},
	"shard": {"name": "Ancient shard"},
	"core": {"name": "Ancient core", "use": "core", "tip": "Absorb: +20 health and +20 stamina"},
	"berry": {"name": "Sunberries", "food": 8, "heal": 4}, "mushroom": {"name": "Mosscap", "food": 6, "heal": 8},
	"raw_meat": {"name": "Raw meat", "food": 6}, "meat": {"name": "Seared meat", "food": 35, "heal": 20},
	"cherry": {"name": "Cherries", "food": 7, "heal": 3}, "fish": {"name": "Raw fish", "food": 5}, "grilled_fish": {"name": "Grilled fish", "food": 30, "heal": 25},
	"tonic": {"name": "Bitter tonic", "food": 4, "heal": 10, "cure": 240, "tip": "Cures poison and keeps it off for 4 minutes"},
	"stew": {"name": "Hearty stew", "food": 60, "heal": 60, "warm": 300},
	"axe": {"name": "Stone axe", "chop": 2, "dmg": 9, "dur": 80}, "pick": {"name": "Stone pick", "mine": 2, "dmg": 8, "dur": 80},
	"sword": {"name": "Flint sword", "dmg": 16, "dur": 60}, "torch": {"name": "Torch", "dmg": 5, "dur": 200, "light": true},
	"iron_axe": {"name": "Iron axe", "chop": 4, "dmg": 14, "dur": 240}, "iron_pick": {"name": "Iron pick", "mine": 4, "dmg": 12, "dur": 240},
	"iron_sword": {"name": "Iron sword", "dmg": 28, "dur": 180}, "ancient_blade": {"name": "Ancient blade", "dmg": 45, "dur": 260, "light": true},
	"flax_shirt": {"name": "Flax shirt", "slot": "body", "armour": 2, "warm": 4},
	"hide_jerkin": {"name": "Hide jerkin", "slot": "body", "armour": 8, "warm": 8},
	"iron_cuirass": {"name": "Iron cuirass", "slot": "body", "armour": 20, "warm": 3},
	"flax_trousers": {"name": "Flax trousers", "slot": "legs", "armour": 2, "warm": 3},
	"hide_trousers": {"name": "Hide trousers", "slot": "legs", "armour": 6, "warm": 5},
	"iron_greaves": {"name": "Iron greaves", "slot": "legs", "armour": 14, "warm": 2},
	"foot_wraps": {"name": "Foot wraps", "slot": "feet", "armour": 1, "warm": 2},
	"hide_boots": {"name": "Hide boots", "slot": "feet", "armour": 4, "warm": 4},
	"fur_hood": {"name": "Fur hood", "slot": "head", "armour": 3, "warm": 7},
	"iron_helm": {"name": "Iron helm", "slot": "head", "armour": 10, "warm": 1},
	"cloak": {"name": "Warm cloak", "slot": "back", "armour": 2, "warm": 11},
	"rain_cape": {"name": "Resin cape", "slot": "back", "armour": 1, "warm": 4, "dry": 100, "tip": "Keeps the rain out"},
	"fang_spear": {"name": "Fang spear", "dmg": 23, "dur": 140},
	"sunstone": {"name": "Drowned sunstone", "tip": "Still warm. Orrin's strength can be hammered into a blade"},
	"rimeheart": {"name": "Rimeheart", "tip": "It will not thaw. Vharn's cold can be set in a glaive"},
	"sun_blade": {"name": "Blade of the Drowned Sun", "dmg": 62, "dur": 340, "shock": 16.0, "light": true, "tip": "Breaks a great foe's footing faster than anything else"},
	"rime_glaive": {"name": "Rimefang glaive", "dmg": 52, "dur": 340, "shock": 10.0, "tip": "Long and quick"},
	"rod": {"name": "Fishing rod", "dmg": 2, "dur": 40, "tip": "Hold it and strike at open water; strike again when the float goes under"},
}

## Everything that can be worn. The order is part of the network format: only ever add to the end.
const WORN: Array[String] = ["flax_shirt", "hide_jerkin", "iron_cuirass", "flax_trousers", "hide_trousers", "iron_greaves", "foot_wraps", "hide_boots", "fur_hood", "iron_helm", "cloak", "rain_cape"]
const SCALP := 11  ## in the baked bodies this bit marks the scalp; garments from here on hide no skin
const SLOTS := {"head": "Head", "body": "Body", "legs": "Legs", "feet": "Feet", "back": "Back"}

## People wake with nothing but their underwear.
const START := {}

const RECIPES := [
	{"out": "axe", "n": 1, "cost": {"wood": 5, "stone": 3}},
	{"out": "pick", "n": 1, "cost": {"wood": 5, "stone": 5}},
	{"out": "sword", "n": 1, "cost": {"wood": 4, "stone": 8, "fiber": 2}},
	{"out": "torch", "n": 1, "cost": {"wood": 3, "fiber": 1}},
	{"out": "rod", "n": 1, "cost": {"wood": 4, "fiber": 5}},
	{"out": "foot_wraps", "n": 1, "cost": {"fiber": 4}},
	{"out": "flax_trousers", "n": 1, "cost": {"fiber": 8}},
	{"out": "flax_shirt", "n": 1, "cost": {"fiber": 8}},
	{"out": "hide_boots", "n": 1, "cost": {"hide": 2, "fiber": 2}, "at": "workbench"},
	{"out": "hide_trousers", "n": 1, "cost": {"hide": 3, "fiber": 3}, "at": "workbench"},
	{"out": "hide_jerkin", "n": 1, "cost": {"hide": 4, "fiber": 4}, "at": "workbench"},
	{"out": "fur_hood", "n": 1, "cost": {"hide": 3, "fiber": 2}, "at": "workbench"},
	{"out": "cloak", "n": 1, "cost": {"hide": 5, "fiber": 8}, "at": "workbench"},
	{"out": "rain_cape", "n": 1, "cost": {"hide": 3, "fiber": 6, "resin": 6}, "at": "workbench"},
	{"out": "meat", "n": 1, "cost": {"raw_meat": 1}, "at": "campfire"},
	{"out": "grilled_fish", "n": 1, "cost": {"fish": 1}, "at": "campfire"},
	{"out": "tonic", "n": 1, "cost": {"bitterroot": 2, "berry": 1}, "at": "campfire"},
	{"out": "stew", "n": 1, "cost": {"raw_meat": 1, "mushroom": 2, "berry": 2}, "at": "campfire"},
	{"out": "iron", "n": 1, "cost": {"iron_ore": 2, "wood": 2}, "at": "furnace"},
	{"out": "iron_axe", "n": 1, "cost": {"wood": 8, "iron": 4}, "at": "workbench"},
	{"out": "iron_pick", "n": 1, "cost": {"wood": 8, "iron": 4}, "at": "workbench"},
	{"out": "iron_sword", "n": 1, "cost": {"wood": 4, "iron": 6, "hide": 2}, "at": "workbench"},
	{"out": "fang_spear", "n": 1, "cost": {"wood": 6, "fang": 2, "resin": 2}, "at": "workbench"},
	{"out": "iron_helm", "n": 1, "cost": {"iron": 5, "hide": 1}, "at": "workbench"},
	{"out": "iron_greaves", "n": 1, "cost": {"iron": 7, "hide": 2}, "at": "workbench"},
	{"out": "iron_cuirass", "n": 1, "cost": {"iron": 10, "hide": 2}, "at": "workbench"},
	{"out": "ancient_blade", "n": 1, "cost": {"iron": 8, "shard": 6}, "at": "workbench"},
	{"out": "sun_blade", "n": 1, "cost": {"sunstone": 1, "iron": 14, "shard": 6}, "at": "workbench"},
	{"out": "rime_glaive", "n": 1, "cost": {"rimeheart": 1, "iron": 10, "shard": 6}, "at": "workbench"},
]

## Harvest nodes: hits needed, tool that helps, drops per hit, seconds until regrowth.
const NODES := {
	"oak": {"hp": 8, "tool": "chop", "drop": {"wood": 3}, "back": 900}, "pine": {"hp": 8, "tool": "chop", "drop": {"wood": 3}, "back": 900},
	"maple": {"hp": 8, "tool": "chop", "drop": {"wood": 3}, "back": 900}, "cactus": {"hp": 4, "tool": "chop", "drop": {"fiber": 2}, "back": 900},
	"rock": {"hp": 8, "tool": "mine", "drop": {"stone": 3}, "back": 1200},
	"ore": {"hp": 10, "tool": "mine", "drop": {"iron_ore": 1, "stone": 1}, "back": 1800, "must": true},
	"palm": {"hp": 8, "tool": "chop", "drop": {"wood": 3, "fiber": 1}, "back": 900}, "snag": {"hp": 6, "tool": "chop", "drop": {"wood": 2}, "back": 900},
	"glowcap": {"hp": 5, "drop": {"mushroom": 3, "fiber": 1}, "back": 900}, "dome": {"hp": 24, "tool": "mine", "drop": {"stone": 3}, "back": 2400},
	"boulder": {"hp": 24, "tool": "mine", "drop": {"stone": 3}, "back": 2400}, "shrub": {"hp": 1, "drop": {"wood": 1, "fiber": 1}, "back": 600},
	"berry": {"hp": 1, "drop": {"berry": 4}, "back": 600}, "mushroom": {"hp": 1, "drop": {"mushroom": 2}, "back": 600},
	"cypress": {"hp": 10, "tool": "chop", "drop": {"wood": 3, "resin": 1}, "back": 1200}, "cherry": {"hp": 7, "tool": "chop", "drop": {"wood": 2, "cherry": 2}, "back": 900},
	"bamboo": {"hp": 5, "tool": "chop", "drop": {"wood": 2, "fiber": 2}, "back": 600}, "bitterroot": {"hp": 1, "drop": {"bitterroot": 2}, "back": 900},
	"flax": {"hp": 1, "drop": {"fiber": 3}, "back": 600},
}

## wind: seconds of warning before a blow lands. reach: how close it comes to start one.
const MOBS := {
	"deer": {"name": "Deer", "hp": 30, "speed": 7.0, "dmg": 0, "aggro": 0.0, "wind": 0.5, "reach": 2.0, "drop": {"raw_meat": 2, "hide": 1}},
	"boar": {"name": "Boar", "hp": 40, "speed": 5.0, "dmg": 9, "aggro": 7.0, "wind": 0.6, "reach": 2.0, "drop": {"raw_meat": 2, "hide": 1}},
	"wolf": {"name": "Wolf", "hp": 45, "speed": 6.4, "dmg": 12, "aggro": 20.0, "wind": 0.5, "reach": 2.2, "drop": {"raw_meat": 1, "hide": 2}},
	"mirejaw": {"name": "Mirejaw", "hp": 85, "speed": 5.2, "dmg": 16, "aggro": 13.0, "wind": 0.7, "reach": 2.6, "venom": 24.0, "swims": true, "drop": {"raw_meat": 2, "hide": 3, "fang": 1}},
	"skeleton": {"name": "Risen skeleton", "hp": 50, "speed": 4.6, "dmg": 11, "aggro": 16.0, "wind": 0.6, "reach": 2.0, "drop": {"fiber": 2, "iron_ore": 1}},
	"giant": {"name": "Hill giant", "hp": 150, "speed": 3.8, "dmg": 24, "aggro": 18.0, "wind": 0.95, "reach": 3.2, "drop": {"iron_ore": 4, "hide": 2}},
	"cyclops": {"name": "Cyclops", "hp": 170, "speed": 3.4, "dmg": 26, "aggro": 18.0, "wind": 1.05, "reach": 3.3, "drop": {"iron_ore": 5, "hide": 2}},
	"soldier": {"name": "Ancient soldier", "hp": 90, "speed": 3.6, "dmg": 18, "aggro": 6.0, "wind": 0.85, "reach": 2.6, "drop": {"shard": 1, "iron_ore": 2}},
	# great foes: how they fight is in Bosses
	"warden": {"name": "Orrin, Warden of the Drowned Sun", "hp": 1500, "speed": 6.2, "dmg": 30, "aggro": 15.0, "wind": 0.9, "reach": 6.4, "drop": {"sunstone": 1, "core": 1, "shard": 5}},
	"rimefang": {"name": "Vharn, the Rimefang", "hp": 1150, "speed": 9.0, "dmg": 26, "aggro": 14.0, "wind": 0.6, "reach": 4.9, "drop": {"rimeheart": 1, "core": 1, "hide": 6}},
}

const LOOT := {
	"abbey": {"shard": 3, "iron": 4, "stew": 1}, "mural": {"shard": 3, "iron": 5},
	"court": {"iron": 8, "shard": 4, "stew": 2}, "lair": {"iron": 6, "shard": 3, "hide": 6, "stew": 2},
	"small": {"shard": 1, "iron_ore": 4, "berry": 5}, "ruins": {"iron_ore": 6, "fiber": 8, "stew": 1},
	"stones": {"shard": 2, "iron": 3}, "camp": {"iron": 4, "meat": 3, "hide": 3}, "vault": {"core": 1, "shard": 4, "iron": 5},
}

## Buildable pieces. "deploy" pieces stand freely; the rest snap to the grid.
const BUILD := {
	"foundation": {"name": "Foundation", "cost": {"wood": 6}, "hp": 750}, "wall": {"name": "Wall", "cost": {"wood": 4}, "hp": 180},
	"doorway": {"name": "Doorway", "cost": {"wood": 4}, "hp": 180}, "door": {"name": "Door", "cost": {"wood": 6}, "hp": 120}, "window": {"name": "Window", "cost": {"wood": 4}, "hp": 180},
	"floor": {"name": "Floor", "cost": {"wood": 4}, "hp": 150}, "stairs": {"name": "Stairs", "cost": {"wood": 5}, "hp": 150},
	"roof": {"name": "Roof", "cost": {"wood": 4, "fiber": 2}, "hp": 150},
	"campfire": {"name": "Campfire", "cost": {"wood": 6, "stone": 4}, "hp": 60, "deploy": true},
	"workbench": {"name": "Workbench", "cost": {"wood": 15, "stone": 4}, "hp": 120, "deploy": true},
	"furnace": {"name": "Furnace", "cost": {"stone": 25}, "hp": 250, "deploy": true},
	"chest": {"name": "Storage chest", "cost": {"wood": 12, "fiber": 4}, "hp": 120, "deploy": true},
	"bed": {"name": "Bedroll", "cost": {"hide": 2, "fiber": 6}, "hp": 60, "deploy": true},
	"totem": {"name": "Claim totem", "cost": {"wood": 20, "stone": 20}, "hp": 400, "deploy": true},
	"keg": {"name": "Blast keg", "cost": {"wood": 8, "iron": 2, "shard": 2}, "hp": 20, "deploy": true},
}
const GRID := ["foundation", "wall", "doorway", "door", "window", "floor", "stairs", "roof"]
const STATIONS := ["campfire", "workbench", "furnace"]

## What a piece is made of. Each step is stronger; only a blast gets through iron.
const TIERS := [
	{"name": "Wood", "hp": 1.0, "cost": {}}, {"name": "Stone", "hp": 3.0, "cost": {"stone": 8}}, {"name": "Iron", "hp": 8.0, "cost": {"iron": 4}},
]
const PURSE := {"wood": 20, "stone": 20, "iron": 6, "fiber": 8, "hide": 2, "shard": 2}  ## the most one repair or upgrade can cost
const BITE := 1.5           ## seconds a fish stays on the hook
const BLAST := 300.0        ## a keg: one wooden wall, two for stone, five for iron
const FUSE := 8.0

static func full_hp(s: Dictionary) -> float:
	return BUILD[s.t].hp * TIERS[s.get("mat", 0)].hp if BUILD.has(s.t) else 1e9

## The next material for a piece, or -1. Doors go from wood straight to iron.
static func next_tier(s: Dictionary) -> int:
	var m: int = s.get("mat", 0)
	return -1 if s.t not in GRID or m == 2 else 2 if s.t == "door" else m + 1

## What it takes to make a damaged piece whole again: half of what the damaged part cost.
static func mend_cost(s: Dictionary) -> Dictionary:
	var out := {}
	var m: int = s.get("mat", 0)
	var cost: Dictionary = TIERS[m].cost if m else BUILD[s.t].cost
	for k: String in cost:
		out[k] = ceili(cost[k] * 0.5 * clampf(1.0 - s.hp / full_hp(s), 0.0, 1.0))
	return out

## Damage one swing does to a built thing. Axes bite wood and picks bite stone, both slowly: a wooden
## wall is about 90 seconds and three stone axes, a stone one five minutes with iron picks.
static func siege(s: Dictionary, chop: int, mine: int, dmg: float) -> float:
	if s.t not in GRID and s.t != "totem":
		return dmg
	match int(s.get("mat", 0)):
		0: return chop * 0.375 if chop > 1 else 0.0
		1: return 0.75 if mine > 2 else 0.25 if mine > 1 else 0.0
	return 0.0

static func has(inv: Dictionary, cost: Dictionary) -> bool:
	for k: String in cost:
		if inv.get(k, 0) < cost[k]:
			return false
	return true

static func take(inv: Dictionary, cost: Dictionary) -> void:
	for k: String in cost:
		inv[k] = inv.get(k, 0) - cost[k]
		if inv[k] <= 0:
			inv.erase(k)

static func give(inv: Dictionary, gain: Dictionary) -> void:
	for k: String in gain:
		inv[k] = mini(inv.get(k, 0) + gain[k], 9999)

## Adds wear to a pile of tools. Wear is kept as one sum per kind, so no use is ever lost by handing
## tools about: once the sum is a whole tool's worth, that tool is gone.
static func wear_in(inv: Dictionary, wear: Dictionary, more: Dictionary) -> void:
	for k: String in more:
		var sum: int = wear.get(k, 0) + more[k]
		while sum >= DEF[k].get("dur", 100) and inv.has(k):
			sum -= DEF[k].get("dur", 100)
			take(inv, {k: 1})
		if inv.has(k) and sum > 0:
			wear[k] = sum
		else:
			wear.erase(k)

## What someone wears ({slot: item}) as one bit per garment.
static func mask(gear: Dictionary) -> int:
	var m := 0
	for item: String in gear.values():
		m |= 1 << WORN.find(item)
	return m

## Adds up "armour" (percent of a blow kept off) or "warm" (degrees) over everything worn.
static func total(gear: Dictionary, what: String) -> int:
	var n := 0
	for item: String in gear.values():
		n += DEF[item].get(what, 0)
	return n

static func label(cost: Dictionary) -> String:
	var parts := PackedStringArray()
	for k: String in cost:
		parts.append("%d %s" % [cost[k], DEF[k].name])
	return ", ".join(parts)
