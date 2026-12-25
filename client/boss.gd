class_name Boss
extends Creature
## A great foe on the screen. Every move is a string of poses on the move's own clock, the one the
## server judges blows by (see Bosses), so a blade is where it looks to be when it hurts.
## Lengths are in sculpted metres; the body is drawn BeastRig.SIZE times as large. x is its left.

signal did(what: String, at: Vector3)   ## for sound and shaking: swing, land, step, roar, gust, crack, growl, charge
signal strikes(h: Dictionary)               ## a blow falls (or is about to be seen gathering)

## The knight. h: where the right fist is, d: which way the blade points, two: left hand on the hilt too,
## l: where the left fist is otherwise, hip/lf/rf: hips and feet out of their places, lean/twist/roll/nod.
const REST := {"h": Vector3(-0.44, 1.00, 0.20), "d": Vector3(-0.22, -0.34, -0.90), "l": Vector3(0.40, 0.98, 0.22), "two": 0.0, "hip": Vector3(0, -0.035, 0), "lf": Vector3(0.05, 0, 0.12), "rf": Vector3(-0.05, 0, -0.16),
	"lean": 0.10, "twist": 0.0, "roll": 0.0, "nod": 0.0, "lift": 0.0, "fire": 0.0}
const KNIGHT := {
	"cleave": [[0.34, {"h": Vector3(-0.60, 1.40, -0.12), "d": Vector3(-0.55, 0.38, -0.75), "l": Vector3(0.20, 1.30, 0.55), "twist": -0.75, "lean": 0.04, "hip": Vector3(-0.04, -0.07, -0.07)}],
		[0.62, {"h": Vector3(-0.56, 1.47, -0.26), "d": Vector3(-0.32, 0.34, -0.90), "l": Vector3(0.10, 1.32, 0.60), "twist": -1.05, "lean": 0.0, "hip": Vector3(-0.06, -0.09, -0.11)}],
		[0.79, {"h": Vector3(-0.68, 1.30, 0.22), "d": Vector3(-0.97, 0.05, 0.10), "l": Vector3(0.42, 1.15, 0.25), "twist": -0.50, "lean": 0.12, "hip": Vector3(0, -0.12, 0.02), "lf": Vector3(0.08, 0, 0.34)}, "in"],
		[0.88, {"h": Vector3(-0.12, 1.16, 0.72), "d": Vector3(-0.12, -0.06, 1.0), "l": Vector3(0.52, 1.05, 0.0), "twist": 0.12, "lean": 0.22, "hip": Vector3(0.02, -0.15, 0.10), "lf": Vector3(0.08, 0, 0.44)}, "go"],
		[0.96, {"h": Vector3(0.42, 1.12, 0.54), "d": Vector3(0.92, -0.05, 0.30), "l": Vector3(0.55, 1.05, -0.12), "twist": 0.65, "lean": 0.24, "hip": Vector3(0.04, -0.15, 0.12), "lf": Vector3(0.08, 0, 0.44)}, "go"],
		[1.12, {"h": Vector3(0.52, 1.24, 0.16), "d": Vector3(0.70, 0.22, -0.68), "l": Vector3(0.55, 1.10, -0.20), "twist": 0.95, "lean": 0.18, "hip": Vector3(0.05, -0.13, 0.12), "lf": Vector3(0.08, 0, 0.42)}, "out"],
		[1.38, {"h": Vector3(0.50, 1.24, 0.16), "d": Vector3(0.66, 0.20, -0.72), "l": Vector3(0.52, 1.08, -0.16), "twist": 0.90, "lean": 0.16, "hip": Vector3(0.05, -0.12, 0.10), "lf": Vector3(0.08, 0, 0.38)}], [1.75, {}]],
	"backhand": [[0.26, {"h": Vector3(0.44, 1.42, 0.14), "d": Vector3(0.62, 0.40, -0.68), "l": Vector3(0.52, 1.10, -0.10), "twist": 0.95, "lean": 0.06, "hip": Vector3(0.05, -0.08, -0.02)}],
		[0.44, {"h": Vector3(0.38, 1.48, 0.04), "d": Vector3(0.40, 0.42, -0.82), "l": Vector3(0.50, 1.10, -0.15), "twist": 1.10, "lean": 0.02, "hip": Vector3(0.05, -0.10, -0.05)}],
		[0.52, {"h": Vector3(0.46, 1.26, 0.44), "d": Vector3(0.97, 0.05, 0.22), "l": Vector3(0.50, 1.10, 0.05), "twist": 0.55, "lean": 0.16, "rf": Vector3(-0.08, 0, 0.18)}, "in"],
		[0.58, {"h": Vector3(-0.08, 1.18, 0.76), "d": Vector3(0.05, -0.04, 1.0), "l": Vector3(0.40, 1.20, 0.10), "twist": 0.0, "lean": 0.24, "hip": Vector3(0, -0.15, 0.10), "rf": Vector3(-0.08, 0, 0.30)}, "go"],
		[0.65, {"h": Vector3(-0.62, 1.18, 0.40), "d": Vector3(-0.95, 0.0, 0.25), "l": Vector3(0.30, 1.30, 0.40), "twist": -0.55, "lean": 0.22, "hip": Vector3(-0.03, -0.15, 0.12), "rf": Vector3(-0.08, 0, 0.32)}, "go"],
		[0.82, {"h": Vector3(-0.68, 1.30, -0.04), "d": Vector3(-0.68, 0.18, -0.72), "l": Vector3(0.18, 1.30, 0.52), "twist": -0.95, "lean": 0.14, "hip": Vector3(-0.05, -0.13, 0.10), "rf": Vector3(-0.08, 0, 0.30)}, "out"],
		[1.12, {"h": Vector3(-0.66, 1.28, -0.02), "d": Vector3(-0.66, 0.10, -0.74), "l": Vector3(0.20, 1.28, 0.50), "twist": -0.85, "lean": 0.12, "hip": Vector3(-0.04, -0.11, 0.06), "rf": Vector3(-0.08, 0, 0.20)}], [1.55, {}]],
	"overhead": [[0.36, {"h": Vector3(-0.16, 1.72, 0.26), "d": Vector3(-0.22, 0.92, -0.32), "two": 1.0, "twist": -0.18, "lean": 0.0, "hip": Vector3(0, -0.02, -0.05)}],
		[0.85, {"h": Vector3(-0.04, 2.16, 0.06), "d": Vector3(-0.05, 0.42, -0.90), "two": 1.0, "twist": -0.05, "lean": -0.24, "nod": 0.20, "hip": Vector3(0, 0.0, -0.09), "lf": Vector3(0.05, 0, 0.20)}],
		[0.98, {"h": Vector3(0, 1.98, 0.50), "d": Vector3(0, 0.80, 0.60), "two": 1.0, "lean": 0.08, "hip": Vector3(0, -0.06, 0.04), "lf": Vector3(0.05, 0, 0.42)}, "in"],
		[1.045, {"h": Vector3(0, 1.38, 0.78), "d": Vector3(0, 0.05, 1.0), "two": 1.0, "lean": 0.38, "hip": Vector3(0, -0.18, 0.12), "lf": Vector3(0.05, 0, 0.50)}, "go"],
		[1.09, {"h": Vector3(0, 0.84, 0.70), "d": Vector3(0, -0.36, 0.93), "two": 1.0, "lean": 0.62, "nod": -0.30, "hip": Vector3(0, -0.30, 0.16), "lf": Vector3(0.05, 0, 0.52)}, "go"],
		[1.62, {"h": Vector3(0, 0.82, 0.70), "d": Vector3(0, -0.36, 0.93), "two": 1.0, "lean": 0.60, "nod": -0.32, "hip": Vector3(0, -0.29, 0.15), "lf": Vector3(0.05, 0, 0.52)}], [2.25, {}]],
	"thrust": [[0.36, {"h": Vector3(-0.44, 1.36, -0.30), "d": Vector3(0.10, 0.02, 1.0), "l": Vector3(0.12, 1.36, 0.72), "twist": -0.80, "lean": 0.06, "hip": Vector3(0, -0.14, -0.10), "rf": Vector3(-0.06, 0, -0.34)}],
		[0.72, {"h": Vector3(-0.40, 1.44, -0.46), "d": Vector3(0.12, 0.0, 1.0), "l": Vector3(0.05, 1.38, 0.76), "twist": -1.0, "lean": 0.0, "hip": Vector3(0, -0.20, -0.18), "rf": Vector3(-0.06, 0, -0.42)}],
		[0.88, {"h": Vector3(-0.20, 1.34, 0.42), "d": Vector3(0.04, -0.02, 1.0), "l": Vector3(0.45, 1.20, 0.20), "twist": 0.10, "lean": 0.26, "hip": Vector3(0, -0.20, 0.12), "lf": Vector3(0.05, 0.06, 0.45), "rf": Vector3(-0.06, 0, -0.50)}, "in"],
		[0.97, {"h": Vector3(-0.06, 1.30, 0.88), "d": Vector3(0.0, -0.05, 1.0), "l": Vector3(0.55, 1.05, -0.25), "twist": 0.60, "lean": 0.40, "hip": Vector3(0, -0.25, 0.22), "lf": Vector3(0.05, 0, 0.62), "rf": Vector3(-0.06, 0, -0.56)}, "go"],
		[1.38, {"h": Vector3(-0.08, 1.26, 0.84), "d": Vector3(0.0, -0.08, 1.0), "l": Vector3(0.52, 1.02, -0.20), "twist": 0.55, "lean": 0.38, "hip": Vector3(0, -0.24, 0.20), "lf": Vector3(0.05, 0, 0.58), "rf": Vector3(-0.06, 0, -0.52)}], [1.95, {}]],
	"stomp": [[0.42, {"h": Vector3(-0.66, 1.20, -0.10), "d": Vector3(-0.60, 0.10, -0.78), "l": Vector3(0.62, 1.35, 0.15), "lean": -0.12, "hip": Vector3(0.07, 0.0, -0.05), "rf": Vector3(-0.02, 0.44, 0.30)}],
		[0.68, {"h": Vector3(-0.68, 1.30, -0.12), "d": Vector3(-0.60, 0.16, -0.78), "l": Vector3(0.66, 1.45, 0.12), "lean": -0.20, "nod": 0.25, "hip": Vector3(0.08, 0.02, -0.08), "rf": Vector3(-0.02, 0.62, 0.36)}],
		[0.77, {"h": Vector3(-0.62, 1.02, 0.10), "d": Vector3(-0.60, -0.12, -0.78), "l": Vector3(0.58, 0.95, 0.20), "lean": 0.36, "hip": Vector3(0, -0.24, 0.10), "rf": Vector3(-0.02, 0, 0.40)}, "in"],
		[1.10, {"h": Vector3(-0.62, 1.02, 0.10), "d": Vector3(-0.60, -0.14, -0.78), "l": Vector3(0.56, 0.95, 0.20), "lean": 0.34, "hip": Vector3(0, -0.22, 0.10), "rf": Vector3(-0.02, 0, 0.40)}], [1.60, {}]],
	"round": [[0.50, {"h": Vector3(-0.60, 1.26, -0.20), "d": Vector3(-0.50, 0.05, -0.86), "l": Vector3(0.30, 1.25, 0.50), "twist": -0.85, "lean": 0.14, "hip": Vector3(0, -0.20, 0)}],
		[0.66, {"h": Vector3(-0.68, 1.14, 0.28), "d": Vector3(-0.96, -0.06, 0.20), "l": Vector3(0.60, 1.15, -0.05), "twist": -0.25, "lean": 0.20, "hip": Vector3(0, -0.22, 0)}, "in"],
		[1.05, {"h": Vector3(-0.68, 1.12, 0.34), "d": Vector3(-0.94, -0.04, 0.32), "l": Vector3(0.60, 1.15, -0.05), "twist": 0.10, "lean": 0.22, "hip": Vector3(0, -0.22, 0)}],
		[1.28, {"h": Vector3(-0.60, 1.10, 0.38), "d": Vector3(-0.85, -0.15, 0.50), "twist": 0.10, "lean": 0.18, "hip": Vector3(0, -0.16, 0)}], [1.75, {}]],
	"leap": [[0.45, {"h": Vector3(-0.34, 1.10, -0.10), "d": Vector3(-0.35, 0.20, -0.90), "two": 1.0, "lean": 0.42, "nod": -0.40, "hip": Vector3(0, -0.36, -0.06)}],
		[0.80, {"h": Vector3(-0.32, 1.02, -0.16), "d": Vector3(-0.32, 0.12, -0.94), "two": 1.0, "lean": 0.52, "nod": -0.50, "hip": Vector3(0, -0.45, -0.08)}],
		[0.92, {"h": Vector3(-0.10, 1.80, 0.25), "d": Vector3(-0.10, 0.85, -0.45), "two": 1.0, "lean": 0.0, "hip": Vector3(0, 0.04, 0.04), "lf": Vector3(0.05, 0.10, 0.10), "rf": Vector3(-0.05, 0.05, -0.30), "lift": 0.6}, "in"],
		[1.20, {"h": Vector3(-0.02, 2.18, 0.02), "d": Vector3(0, 0.35, -0.94), "two": 1.0, "lean": -0.22, "nod": 0.30, "hip": Vector3(0, 0.02, 0), "lf": Vector3(0.05, 0.42, 0.28), "rf": Vector3(-0.05, 0.22, -0.30), "lift": 3.6}, "out"],
		[1.42, {"h": Vector3(0, 2.02, 0.44), "d": Vector3(0, 0.85, 0.52), "two": 1.0, "lean": 0.12, "hip": Vector3(0, 0.0, 0.05), "lf": Vector3(0.05, 0.20, 0.36), "rf": Vector3(-0.05, 0.20, -0.36), "lift": 2.3}, "in"],
		[1.55, {"h": Vector3(0, 0.74, 0.66), "d": Vector3(0, -0.34, 0.94), "two": 1.0, "lean": 0.70, "nod": -0.35, "hip": Vector3(0, -0.40, 0.14), "lf": Vector3(0.08, 0, 0.48), "rf": Vector3(-0.08, 0, -0.34), "lift": 0.0}, "in"],
		[1.98, {"h": Vector3(0, 0.74, 0.66), "d": Vector3(0, -0.34, 0.94), "two": 1.0, "lean": 0.66, "nod": -0.35, "hip": Vector3(0, -0.38, 0.13), "lf": Vector3(0.08, 0, 0.48), "rf": Vector3(-0.08, 0, -0.34)}], [2.45, {}]],
	"spin": [[0.62, {"h": Vector3(-0.60, 1.30, -0.22), "d": Vector3(-0.46, 0.18, -0.86), "l": Vector3(0.30, 1.25, 0.50), "twist": -1.0, "lean": 0.10, "hip": Vector3(0, -0.22, 0), "fire": 0.7}],
		[0.80, {"h": Vector3(-0.70, 1.16, 0.26), "d": Vector3(-0.97, -0.03, 0.16), "l": Vector3(0.60, 1.20, -0.05), "twist": -0.2, "lean": 0.18, "hip": Vector3(0, -0.24, 0), "fire": 1.0}, "in"],
		[1.70, {"h": Vector3(-0.70, 1.10, 0.32), "d": Vector3(-0.95, -0.05, 0.30), "l": Vector3(0.60, 1.18, -0.05), "twist": 0.0, "lean": 0.20, "hip": Vector3(0, -0.24, 0), "fire": 1.0}],
		[1.96, {"h": Vector3(-0.50, 0.95, 0.42), "d": Vector3(-0.60, -0.30, 0.72), "twist": 0.15, "lean": 0.28, "hip": Vector3(0, -0.22, 0)}], [2.50, {}]],
	"nova": [[0.70, {"h": Vector3(-0.06, 1.62, 0.44), "d": Vector3(0, -0.98, 0.12), "two": -1.0, "lean": 0.0, "nod": -0.2, "fire": 0.3}],
		[1.95, {"h": Vector3(-0.04, 2.20, 0.30), "d": Vector3(0, -1.0, 0.06), "two": -1.0, "lean": -0.22, "nod": -0.45, "hip": Vector3(0, 0.02, -0.04), "fire": 1.0}],
		[2.12, {"h": Vector3(-0.04, 1.24, 0.46), "d": Vector3(0, -1.0, 0.04), "two": -1.0, "lean": 0.42, "nod": 0.35, "hip": Vector3(0, -0.30, 0.0), "lf": Vector3(0.10, 0, 0.26), "rf": Vector3(-0.10, 0, -0.26), "fire": 1.0}, "in"],
		[3.05, {"h": Vector3(-0.04, 1.20, 0.46), "d": Vector3(0, -1.0, 0.04), "two": -1.0, "lean": 0.46, "nod": 0.40, "hip": Vector3(0, -0.32, 0.0), "lf": Vector3(0.10, 0, 0.26), "rf": Vector3(-0.10, 0, -0.26)}], [3.70, {}]],
	"sleep": [[0.9, {"h": Vector3(-0.03, 1.04, 0.52), "d": Vector3(0, -1.0, 0.0), "two": -1.0, "lean": 0.42, "nod": 0.55, "hip": Vector3(0, -0.52, -0.05), "lf": Vector3(0.10, 0, 0.36), "rf": Vector3(-0.04, 0.05, -0.52)}]],
	"wake": [[0.5, {"h": Vector3(-0.03, 1.04, 0.52), "d": Vector3(0, -1.0, 0.0), "two": -1.0, "lean": 0.36, "nod": 0.10, "hip": Vector3(0, -0.50, -0.05), "lf": Vector3(0.10, 0, 0.36), "rf": Vector3(-0.04, 0.05, -0.52)}],
		[1.7, {"h": Vector3(-0.03, 1.30, 0.50), "d": Vector3(0, -1.0, 0.0), "two": -1.0, "lean": 0.12, "nod": -0.10, "hip": Vector3(0, -0.06, 0), "lf": Vector3(0.10, 0, 0.20), "rf": Vector3(-0.08, 0, -0.20)}],
		[2.2, {"h": Vector3(-0.10, 1.95, 0.42), "d": Vector3(-0.10, -0.95, 0.25), "two": 0.0, "lean": -0.10, "nod": -0.25}],
		[2.6, {"h": Vector3(-0.55, 1.80, 0.40), "d": Vector3(-0.60, 0.55, 0.60), "lean": -0.14, "nod": -0.35, "twist": -0.2, "fire": 0.6}], [3.4, {}]],
	"broken": [[0.35, {"h": Vector3(-0.52, 0.98, 0.42), "d": Vector3(-0.50, -0.20, 0.80), "l": Vector3(0.50, 0.90, 0.35), "lean": 0.05, "nod": 0.3, "hip": Vector3(0, -0.20, -0.10)}],
		[0.75, {"h": Vector3(-0.46, 0.58, 0.44), "d": Vector3(-0.45, -0.18, 0.86), "l": Vector3(0.34, 0.50, 0.58), "lean": 0.62, "nod": 0.45, "hip": Vector3(0, -0.60, -0.10), "lf": Vector3(0.10, 0.03, -0.40), "rf": Vector3(-0.08, 0.03, -0.48)}, "in"],
		[4.7, {"h": Vector3(-0.46, 0.56, 0.44), "d": Vector3(-0.45, -0.18, 0.86), "l": Vector3(0.34, 0.48, 0.58), "lean": 0.68, "nod": 0.50, "hip": Vector3(0, -0.61, -0.10), "lf": Vector3(0.10, 0.03, -0.40), "rf": Vector3(-0.08, 0.03, -0.48)}], [5.5, {}]],
	"rage": [[0.7, {"h": Vector3(-0.40, 1.00, 0.36), "d": Vector3(-0.35, -0.45, 0.80), "l": Vector3(0.36, 0.95, 0.40), "lean": 0.60, "nod": 0.45, "hip": Vector3(0, -0.34, 0), "fire": 0.2}],
		[1.25, {"h": Vector3(-0.74, 1.86, 0.10), "d": Vector3(-0.45, 0.88, 0.05), "l": Vector3(0.80, 1.78, 0.10), "lean": -0.34, "nod": -0.50, "hip": Vector3(0, 0.0, 0), "lf": Vector3(0.10, 0, 0.10), "rf": Vector3(-0.10, 0, -0.10), "fire": 1.0}, "in"],
		[2.5, {"h": Vector3(-0.76, 1.90, 0.08), "d": Vector3(-0.48, 0.86, 0.02), "l": Vector3(0.82, 1.82, 0.08), "lean": -0.38, "nod": -0.55, "lf": Vector3(0.10, 0, 0.10), "rf": Vector3(-0.10, 0, -0.10), "fire": 1.0}], [3.0, {}]],
}
## The wolf: what is added to its gait. lu/lf and ru/rf: a forepaw raised and thrown ahead, left and right.
const WOLF := {
	"snap": [[0.42, {"neck": -0.30, "head": -0.25, "z": -0.16, "crouch": 0.12, "jaw": 0.55}], [0.55, {"neck": 0.34, "head": -0.34, "z": 0.26, "jaw": 1.05, "crouch": 0.02, "pitch": 0.05}, "in"], [0.62, {"neck": 0.44, "head": -0.10, "z": 0.34, "jaw": 0.0, "pitch": 0.08}, "go"], [0.85, {"neck": 0.30, "head": -0.05, "z": 0.16, "jaw": 0.05}], [1.20, {}]],
	"swipe": [[0.38, {"pitch": -0.20, "y": 0.05, "z": -0.08, "ru": 0.44, "rf": 0.06, "yaw": -0.42, "twist": -0.22, "neck": 0.05, "jaw": 0.35, "roll": -0.10}], [0.50, {"pitch": -0.14, "ru": 0.42, "rf": 0.34, "yaw": -0.10, "z": 0.08, "jaw": 0.5}, "in"], [0.60, {"pitch": 0.08, "ru": 0.03, "rf": 0.42, "yaw": 0.55, "twist": 0.20, "z": 0.16, "crouch": 0.08, "jaw": 0.3, "neck": 0.15, "roll": 0.12}, "go"], [0.82, {"ru": 0.0, "rf": 0.30, "yaw": 0.45, "z": 0.10, "crouch": 0.06, "neck": 0.10}], [1.25, {}]],
	"swipe2": [[0.42, {"pitch": -0.26, "y": 0.07, "z": -0.10, "lu": 0.50, "lf": 0.04, "yaw": 0.50, "twist": 0.24, "jaw": 0.4, "roll": 0.12}], [0.60, {"pitch": -0.16, "lu": 0.46, "lf": 0.36, "yaw": 0.10, "z": 0.10, "jaw": 0.6}, "in"], [0.70, {"pitch": 0.10, "lu": 0.03, "lf": 0.46, "yaw": -0.62, "twist": -0.22, "z": 0.20, "crouch": 0.10, "jaw": 0.3, "neck": 0.18, "roll": -0.12}, "go"], [1.05, {"lf": 0.30, "yaw": -0.48, "z": 0.10, "crouch": 0.06}], [1.65, {}]],
	"pounce": [[0.40, {"crouch": 0.20, "z": -0.12, "neck": 0.12, "head": -0.22, "jaw": 0.2, "tail": 0.4}], [0.72, {"crouch": 0.27, "z": -0.17, "neck": 0.16, "head": -0.28, "jaw": 0.35, "tail": 0.6}], [0.86, {"pitch": -0.38, "lu": 0.18, "lf": 0.30, "ru": 0.16, "rf": 0.28, "lift": 1.3, "jaw": 0.8, "neck": -0.05}, "in"], [1.02, {"pitch": -0.10, "lu": 0.16, "lf": 0.42, "ru": 0.14, "rf": 0.42, "lift": 2.1, "jaw": 1.0, "neck": 0.05}, "out"], [1.25, {"pitch": 0.26, "crouch": 0.10, "lf": 0.24, "rf": 0.24, "lift": 0.0, "jaw": 0.9, "neck": 0.40, "head": -0.2}, "in"], [1.50, {"pitch": 0.10, "crouch": 0.18, "neck": 0.24, "jaw": 0.2}], [2.0, {}]],
	"charge": [[0.35, {"neck": 0.46, "head": 0.42, "crouch": 0.08, "z": -0.10, "ru": 0.16, "rf": -0.12}], [0.55, {"neck": 0.50, "head": 0.44, "crouch": 0.10, "z": -0.12, "ru": 0.02, "rf": -0.20}], [0.85, {"neck": 0.52, "head": 0.46, "crouch": 0.14, "z": -0.16}], [1.0, {"neck": 0.40, "head": 0.52, "crouch": 0.02, "pitch": 0.04}, "in"], [1.95, {"neck": 0.36, "head": 0.52, "pitch": 0.04}], [2.12, {"neck": -0.20, "head": 0.0, "pitch": -0.14, "crouch": 0.14, "z": -0.12}, "out"], [2.60, {}]],
	"tail": [[0.32, {"twist": 0.30, "crouch": 0.12, "tail": 0.9, "wag": 0.8, "nyaw": 0.5}], [0.62, {"twist": -0.20, "crouch": 0.10, "tail": 1.1, "wag": -0.9}, "in"], [0.95, {"crouch": 0.12, "tail": 0.6, "wag": -0.4, "neck": 0.1}], [1.45, {}]],
	"hop": [[0.12, {"crouch": 0.20, "neck": 0.05}], [0.32, {"pitch": -0.16, "lift": 0.9, "lu": 0.10, "ru": 0.10}, "out"], [0.55, {"crouch": 0.18, "lift": 0.0, "neck": 0.1, "jaw": 0.2}, "in"], [0.95, {}]],
	"breath": [[0.85, {"neck": -0.62, "head": -0.30, "jaw": 0.25, "pitch": -0.10, "z": -0.10, "fire": 0.8}], [1.02, {"neck": 0.26, "head": -0.06, "jaw": 1.0, "crouch": 0.10, "z": 0.06, "fire": 1.0}, "in"], [2.45, {"neck": 0.30, "head": -0.06, "jaw": 1.0, "crouch": 0.12, "z": 0.06, "fire": 1.0}], [2.70, {"neck": 0.20, "head": 0.0, "jaw": 0.1, "crouch": 0.06}], [3.10, {}]],
	"howl": [[0.35, {"neck": 0.30, "crouch": 0.10}], [0.90, {"neck": -0.95, "head": -0.62, "jaw": 0.55, "pitch": -0.14, "fire": 1.0}], [2.65, {"neck": -1.0, "head": -0.66, "jaw": 0.60, "pitch": -0.15, "fire": 1.0}], [3.40, {}]],
	"quake": [[0.40, {"pitch": -0.34, "y": 0.04, "lu": 0.34, "ru": 0.32, "lf": 0.05, "rf": 0.05, "neck": 0.10}], [0.78, {"pitch": -0.62, "y": 0.08, "z": -0.10, "lu": 0.62, "ru": 0.60, "lf": 0.10, "rf": 0.10, "neck": 0.30, "jaw": 0.7, "fire": 0.8}], [0.95, {"pitch": 0.12, "crouch": 0.14, "lf": 0.14, "rf": 0.14, "neck": 0.30, "jaw": 0.4, "fire": 1.0}, "in"], [1.40, {"pitch": 0.08, "crouch": 0.12, "neck": 0.22}], [2.10, {}]],
	"sleep": [[1.2, {"crouch": 0.34, "neck": 0.80, "head": 0.30, "nyaw": 0.75, "wag": 1.1, "roll": 0.10}]],
	"wake": [[0.6, {"crouch": 0.34, "neck": 0.40, "head": 0.0, "nyaw": 0.2, "wag": 0.6}], [1.5, {"crouch": 0.02, "neck": -0.1}], [2.0, {"neck": -0.75, "head": -0.55, "jaw": 0.55, "pitch": -0.10, "fire": 0.7}], [2.9, {"neck": -0.80, "head": -0.55, "jaw": 0.60, "pitch": -0.10, "fire": 0.7}], [3.4, {}]],
	"broken": [[0.4, {"crouch": 0.10, "neck": 0.5, "roll": 0.18, "jaw": 0.6}], [0.8, {"crouch": 0.30, "neck": 0.78, "head": 0.30, "jaw": 0.35, "roll": 0.10, "nyaw": -0.3, "wag": -0.5}, "in"], [4.7, {"crouch": 0.32, "neck": 0.80, "head": 0.32, "jaw": 0.25, "roll": 0.10, "nyaw": -0.3, "wag": -0.4}], [5.5, {}]],
	"rage": [[0.6, {"crouch": 0.22, "neck": 0.55, "head": 0.2}], [1.2, {"neck": -0.98, "head": -0.66, "jaw": 0.65, "pitch": -0.18, "fire": 1.0}], [2.5, {"neck": -1.0, "head": -0.68, "jaw": 0.70, "pitch": -0.18, "fire": 1.0}], [3.0, {}]],
}

var size := 1.0
var move := ""
var hold := 0.0
var t := 0.0              ## seconds since the move began
var start := {}           ## the pose it began from
var now := {}             ## the pose at this moment
var heat := 0.0
var fire := 0.0
var angry := false
var awake := false
var trail := BossTrail.new()
var sword := Transform3D.IDENTITY   ## of the blade, in our own space
var step_was := 0.0
var sway := Vector2.ZERO  # cloak: how far it lags behind, along and across
var sway_v := Vector2.ZERO
var last_at := Vector3.INF
var cues := []            ## [time, what] still to come in this move
var glare: OmniLight3D
var mouth: CPUParticles3D

func setup(k: String) -> void:
	super.setup(k)
	size = BeastRig.SIZE[k]
	sk.scale = Vector3.ONE * size
	if four: _stand(size)
	mesh.set_instance_shader_parameter("tint", Vector3.ONE)
	mesh.set_instance_shader_parameter("war", Vector4.ZERO)
	mesh.extra_cull_margin = 6.0
	bar.queue_free()
	bar = Sprite3D.new()  # its strength is shown on the HUD instead
	add_child(bar)
	if k == "warden":
		add_child(trail)
	else: trail.free()
	glare = OmniLight3D.new()
	glare.light_color = Color(1.0, 0.58, 0.24) if k == "warden" else Color(0.45, 0.80, 1.0)
	glare.omni_range = 11.0
	glare.light_energy = 0.0
	glare.position.y = 2.6
	add_child(glare)
	now = REST.duplicate() if k == "warden" else {}
	be("sleep")
	t = 99.0

## How high up on it to look, and to strike.
func heart() -> float: return 2.5 if kind == "warden" else 1.9

func table() -> Dictionary: return KNIGHT if kind == "warden" else WOLF

## Which strings of poses serve for a move that has none of its own.
static func alike(m: String) -> String:
	return {"crescent": "cleave", "crescent2": "backhand"}.get(m, m)

## Starts a move (or a state: sleep, wake, broken, rage), from whatever pose the body is in.
func be(m: String, hold_ := 0.0) -> void:
	move = m
	hold = hold_
	t = 0.0
	start = now.duplicate()
	cues = []
	var mv: Dictionary = Bosses.KIND[kind].moves.get(m, {})
	for h: Dictionary in mv.get("hits", []):
		if h.get("phase", 1) > (2 if angry else 1): continue
		if h.kind == "mark": continue
		cues.append([maxf(h.t - (2.0 if m == "nova" else 0.0), 0.0), h])
		match h.kind:
			"arc", "line": cues.append([h.t - 0.10, "swing"] if not h.has("every") else [h.t - 0.05, "gust"])
		if h.kind in ["disc", "line"] and h.dmg > 25.0: cues.append([h.t, "land"])
	match m:
		"wake": cues = [[2.2, "roar"]]
		"rage": cues = [[1.15, "roar"]]
		"howl": cues = [[0.8, "roar"]]
		"broken": cues = [[0.0, "crack"], [0.72, "land"]]
		"nova": cues.append([0.5, "charge"])
	if mv and mv.get("range", [0.0])[0] < 40.0: cues.append([0.05, "growl"])

func clock_() -> float:
	return Bosses.eased(Bosses.KIND[kind].moves.get(move, {}), hold, t)

static func _ease(k: float, how: String) -> float:
	match how:
		"in": return k * k
		"out": return 1.0 - (1.0 - k) * (1.0 - k)
		"go": return k
	return k * k * (3.0 - 2.0 * k)

static func _mix(a: Variant, b: Variant, k: float, dir: bool) -> Variant:
	if a is Vector3:
		if not dir: return (a as Vector3).lerp(b, k)
		var u: Vector3 = (a as Vector3).normalized()
		var v: Vector3 = (b as Vector3).normalized()
		return u.slerp(v, k) if absf(u.dot(v)) < 0.9995 else v
	return lerpf(a, b, k)

func _sample(e: float) -> Dictionary:
	var base: Dictionary = REST if kind == "warden" else {}
	var keys: Array = table().get(alike(move), [])
	var out := {}
	var from := start
	var t0 := 0.0
	var to := base
	var k := 1.0
	for q: Array in keys:
		to = q[1]
		if e < q[0]:
			k = _ease((e - t0) / maxf(q[0] - t0, 0.001), q[2] if q.size() > 2 else "")
			break
		from = q[1]
		t0 = q[0]
		k = 1.0
	var all := base.duplicate()
	all.merge(from)
	all.merge(to)
	for n: String in all:
		var rest_: Variant = base.get(n, 0.0)
		out[n] = _mix(from.get(n, rest_), to.get(n, rest_), k, n == "d")
	return out

func animate(dt: float, act_: int, speed: float, health: float) -> void:
	clock += dt
	if health < hp - 0.0005: hurt = 1.0
	hp = health
	hurt = maxf(hurt - dt * 5.0, 0.0)
	angry = act_ >= 20
	act = act_ % 10
	# the snapshots say what state it is in, for whoever came late or missed the word
	if dying >= 0.0 or t < 0.4: pass
	elif act == 0 and move != "sleep": be("sleep")
	elif act == 4 and move != "broken": be("broken")
	elif act in [1, 2] and move in ["sleep", "broken", "wake", "rage"]: be("")
	awake = act != 0
	t += dt
	var e := clock_()
	var mv: Dictionary = Bosses.KIND[kind].moves.get(move, {})
	if mv and e > mv.len: be("")
	for c: Array in cues.duplicate():
		if e >= c[0]:
			cues.erase(c)
			if c[1] is Dictionary: strikes.emit(c[1])
			else: did.emit(c[1], global_position)
	now = _sample(e)
	pace = lerpf(pace, speed / size, 1.0 - exp(-dt * 7.0))
	if pace < 0.05: pace = 0.0
	var here := global_position if is_inside_tree() else position
	var vel := (here - last_at) / maxf(dt, 0.001) if last_at != Vector3.INF and here.distance_to(last_at) < 4.0 else Vector3.ZERO
	last_at = here
	var spin := 0.0
	if mv.has("whirl"):
		var u := clampf((e - mv.whirl[0]) / (mv.whirl[1] - mv.whirl[0]), 0.0, 1.0)
		spin = TAU * mv.whirl[2] * (u * u * (3.0 - 2.0 * u))
	var flutter := hurt * sin(clock * 46.0) * 0.012
	sk.rotation = Vector3(0, spin + now.get("yaw", 0.0), 0.0 if kind == "warden" else now.get("roll", 0.0))
	sk.position = Vector3(flutter, now.get("lift", 0.0), 0)
	if kind == "warden": _knight(dt, vel)
	else:
		_add = now
		if mv.has("sweep"): _add["nyaw"] = Bosses.swept(mv, e) * smoothstep(0.6, 1.0, e) * smoothstep(2.9, 2.5, e)
		_follow(dt, speed, false)
		if now.get("lift", 0.0) > 0.02 or mv.has("whirl"): gait.place(seat, face, ground)
		_four(dt)
		if move == "breath" and e > 0.98 and e < 2.45:
			if mouth == null:
				mouth = BossFx.breath(1.5)
				add_child(mouth)
				mouth.top_level = true
			if is_inside_tree(): mouth.global_transform = Transform3D(Basis.looking_at(-gaze(), Vector3.UP), tip())
			mouth.emitting = true
		elif mouth: mouth.emitting = false
	fire = lerpf(fire, now.get("fire", 0.0), 1.0 - exp(-dt * 10.0))
	heat = lerpf(heat, (1.0 if angry else 0.0) + fire * 0.6, 1.0 - exp(-dt * 2.5))
	if dying >= 0.0:
		dying += dt
		mesh.set_instance_shader_parameter("fade", clampf((dying - 1.6) / 2.6, 0.0, 1.0))
		if dying > 4.4: queue_free()
	mesh.set_instance_shader_parameter("flash", hurt * hurt * 0.55)
	mesh.set_instance_shader_parameter("fury", 0.0 if kind == "warden" else (0.55 + 0.45 * minf(heat, 1.0)) * float(awake))
	mesh.set_instance_shader_parameter("heat", heat if awake else 0.0)
	glare.light_energy = (0.25 * heat + fire * 1.5) * (1.0 if awake and dying < 1.5 else 0.0)

func fall() -> void:
	dying = 0.0
	be("broken")
	t = 0.0

# ---------------------------------------------------------------- the knight

func _knight(dt: float, vel: Vector3) -> void:
	var d: Dictionary = BeastRig.TWO.warden
	var tall: float = d.th + d.sh
	var going := smoothstep(0.05, 0.6, pace)
	var v := pace / sqrt(9.8 * tall / size)
	var cycle := tall * (1.35 + 1.5 * v)
	var duty := lerpf(0.64, 0.42, smoothstep(0.2, 1.1, v))
	phase = fposmod(phase + pace * dt / cycle, 1.0)
	var w := phase * TAU
	var run := smoothstep(0.5, 1.1, v)
	if going > 0.5 and floorf(phase * 2.0) != step_was:  # you hear him coming
		step_was = floorf(phase * 2.0)
		did.emit("step", global_position)
	# which way the feet travel, for circling
	var way := global_basis.inverse() * vel if is_inside_tree() else Vector3.BACK
	var ahead := Vector2(way.x, way.z).normalized() if vel.length() > 0.3 else Vector2(0, 1)
	var b := sin(clock * 1.25)
	var hips := Vector3(sin(w) * 0.022 * going, d.hip.y - 0.02 * going - absf(cos(w)) * 0.030 * going, 0) + (now.hip as Vector3)
	var lean: float = now.lean + 0.10 * going + 0.20 * run + b * 0.012 - hurt * 0.04
	var twist: float = now.twist
	var c := cos(w) * going
	var qh := Quaternion.from_euler(Vector3(lean * 0.35, twist * 0.28 - 0.10 * c, now.roll))
	var qs := Quaternion.from_euler(Vector3(lean * 0.35, twist * 0.34 + 0.10 * c, 0))
	var qc := Quaternion.from_euler(Vector3(lean * 0.30 - b * 0.012, twist * 0.38 + 0.08 * c, 0))
	sk.set_bone_pose_position(0, hips)
	sk.set_bone_pose_rotation(0, qh)
	sk.set_bone_pose_rotation(Rig.SPINE, qs)
	sk.set_bone_pose_rotation(Rig.CHEST, qc)
	_rot(Rig.NECK, now.nod * 0.4 - lean * 0.35, -twist * 0.42)
	_rot(Rig.HEAD, now.nod * 0.6 - lean * 0.40 + b * 0.01, -twist * 0.42 + sin(clock * 0.6) * 0.05)
	var chest := Transform3D(Basis(qh), hips) * Transform3D(Basis(qs), at[Rig.SPINE].origin - at[0].origin) * Transform3D(Basis(qc), at[Rig.CHEST].origin - at[Rig.SPINE].origin)
	# the blade, and the hands that hold it
	var dir: Vector3 = (now.d as Vector3).normalized()
	var fist: Vector3 = now.h + Vector3(0, b * 0.008 - absf(cos(w)) * 0.02 * going, 0)
	var flat := dir.cross(Vector3.UP)  # its edge leads the way it was last cut: across when level, ahead when raised
	flat = flat.normalized() if flat.length() > 0.15 else Vector3.RIGHT
	var edge := flat.cross(dir).normalized() if absf(dir.y) > 0.75 else flat
	var by := Basis(edge, dir, edge.cross(dir)).orthonormalized()
	sword = Transform3D(by, fist - dir * 0.02)
	sk.set_bone_pose_position(31, sword.origin)
	sk.set_bone_pose_rotation(31, by.get_rotation_quaternion())
	_arm(Rig.R, -1.0, chest, fist, dir)
	var two: float = now.two
	var other: Vector3 = (now.l as Vector3) + Vector3(0, -c * 0.03, -c * 0.10)
	var on := fist - dir * 0.25 if two >= 0.0 else fist - dir * 0.20
	_arm(Rig.L, 1.0, chest, other.lerp(on, absf(two)), dir if absf(two) > 0.5 else Vector3(0, 0.3, 1))
	for i in 2:
		var side := Rig.L if i == 0 else Rig.R
		var s := 1.0 if i == 0 else -1.0
		var u := fposmod(phase + 0.5 * i, 1.0)
		var travel := cycle * duty
		var zed: float
		var up := 0.0
		var tilt := 0.0
		if u < duty:
			zed = lerpf(0.5, -0.5, u / duty) * travel
			tilt = smoothstep(0.6, 1.0, u / duty) * 0.45
			up = tilt * 0.09 * tall
		else:
			var k := (u - duty) / (1.0 - duty)
			zed = lerpf(-0.5, 0.5, smoothstep(-0.02, 0.95, k)) * travel
			up = sin(k * PI) * tall * lerpf(0.13, 0.26, run) + (1.0 - k) * 0.04 * tall
			tilt = lerpf(0.45, -0.2, k) + sin(k * PI) * 0.25
		var plant: Vector3 = now.lf if i == 0 else now.rf
		var foot: Vector3 = at[side + Rig.FOOT].origin + plant * (1.0 - going * 0.8) + Vector3(ahead.x * zed, up, ahead.y * zed) * going
		_shin(side, foot, tilt * going + (0.5 if plant.y > 0.02 and plant.z < 0.0 else 0.0), s)
	# cloak and tabard hang from him and lag behind
	var lag := Vector2(-way.z, -way.x) * 0.055 / size * 2.0
	sway_v += ((lag - sway) * 34.0 - sway_v * 5.5) * dt
	sway += sway_v * dt
	sway = sway.clampf(-1.2, 1.2)
	var wind := sin(clock * 1.7) * 0.05 + sin(clock * 2.9 + 1.0) * 0.03
	var total := lean  # it falls straight down however far he bends
	_rot(BeastRig.TAIL1, -total * 0.75 + clampf(-sway.x, -0.15, 1.1) * 0.8 + wind * 0.5 + 0.03, -twist * 0.3, sway.y * 0.5)
	_rot(BeastRig.TAIL2, clampf(-sway.x, -0.2, 1.0) * 0.7 + wind + 0.05, 0, sway.y * 0.6 + wind * 0.5)
	_rot(BeastRig.NECK2, -lean * 0.35 + clampf(sway.x, -0.4, 0.3) * 0.3 - absf(sin(w)) * 0.25 * going - minf(now.hip.y, 0.0) * -0.9, 0, wind * 0.4)
	trail.feed(dt, sk.transform * sword, size, _cutting())

func _cutting() -> float:
	var e := clock_()
	for h: Dictionary in Bosses.KIND[kind].moves.get(move, {}).get("hits", []):
		if h.kind in ["arc", "line", "disc", "ring"] and e > h.t - 0.22 and e < h.t + 0.10 and move not in ["stomp", "nova"]:
			return 1.0
	return 0.0

## Two bones reach for a point; the elbow is kept down and out.
func _arm(side: int, s: float, chest: Transform3D, fist: Vector3, grip: Vector3) -> void:
	var d: Dictionary = BeastRig.TWO.warden
	var sh := chest * (at[side + Rig.UARM].origin - at[Rig.CHEST].origin)
	var a: float = d.ua
	var b: float = d.fa
	var wrist := fist - (fist - sh).normalized() * 0.085
	var to := wrist - sh
	var l := clampf(to.length(), 0.18, (a + b) * 0.997)
	to = to.normalized()
	var pole := Vector3(0.75 * s, -0.75, -0.55)
	pole = (pole - to * pole.dot(to)).normalized()
	var ca := clampf((a * a + l * l - b * b) / (2.0 * a * l), -1.0, 1.0)
	var elbow := sh + to * a * ca + pole * a * sqrt(1.0 - ca * ca)
	var end := sh + to * l
	var d1 := (elbow - sh).normalized()
	var d2 := (end - elbow).normalized()
	var hinge := d1.cross(d2)
	var x := -hinge.normalized() if hinge.length() > 0.02 else (Vector3.UP.cross(d1)).normalized() * -1.0
	var g1 := Basis(x, -d1, x.cross(-d1)).orthonormalized()
	var g2 := Basis(x, -d2, x.cross(-d2)).orthonormalized()
	var z := (grip - d2 * grip.dot(d2) * 0.55).normalized()
	var y := (-d2 - z * z.dot(-d2))
	y = y.normalized() if y.length() > 0.1 else x.cross(z).normalized()
	if y.cross(z).dot(x) < 0.0 and false: z = -z
	var g3 := Basis(y.cross(z), y, z).orthonormalized()
	var clav := chest.basis
	sk.set_bone_pose_rotation(side + Rig.CLAV, Quaternion.IDENTITY)
	sk.set_bone_pose_rotation(side + Rig.UARM, (clav.inverse() * g1).get_rotation_quaternion())
	sk.set_bone_pose_rotation(side + Rig.FARM, (g1.inverse() * g2).get_rotation_quaternion())
	sk.set_bone_pose_rotation(side + Rig.HAND, (g2.inverse() * g3).get_rotation_quaternion())

## Where its mouth or the tip of its blade is, in the scene.
func tip() -> Vector3:
	if kind == "warden":
		return sk.global_transform * (sword * Vector3(0, 1.9, 0))
	return sk.global_transform * (sk.get_bone_global_pose(BeastRig.HEAD) * Vector3(0, -0.03, 0.24))

func gaze() -> Vector3:
	return (sk.global_basis * sk.get_bone_global_pose(BeastRig.HEAD).basis * Vector3(0, -0.12, 1.0)).normalized()
