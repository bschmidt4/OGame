class_name Creator
extends PanelContainer
## Where people decide what they look like. Every change shows at once on the figure beside it.

signal done(look: PackedByteArray)

const PAGES := {"Body": ["build", "tall", "frame", "skin"], "Face": ["eyes", "jaw", "cheeks", "nose", "chin", "ears"], "Hair": ["hair", "hair_colour", "beard"], "Marks": ["marks", "dye"]}
const TITLES := {"build": "Build", "tall": "Height", "frame": "Frame", "skin": "Skin", "hair": "Style", "hair_colour": "Colour", "eyes": "Eyes", "beard": "Beard", "jaw": "Jaw", "nose": "Nose", "cheeks": "Cheeks", "chin": "Chin", "ears": "Ears", "marks": "Marks", "dye": "Your colour"}
const ENDS := {"tall": ["shorter", "taller"], "frame": ["slighter", "sturdier"], "jaw": ["narrow", "broad"], "nose": ["small", "large"], "cheeks": ["hollow", "full"], "chin": ["short", "long"], "ears": ["round", "pointed"]}
const NOTES := {"dye": "Worn on your paraglider, your cloak and any face paint."}

var look: PackedByteArray
var stage := Stage.new()
var tabs := HBoxContainer.new()
var rows := VBoxContainer.new()
var page := "Body"

func _init(start: PackedByteArray) -> void:
	look = start if Look.ok(start) else Look.random()

func _ready() -> void:
	add_theme_stylebox_override("panel", Hud._flat(Color(0.09, 0.12, 0.16, 0.86), 18, 22))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	add_child(h)
	stage.custom_minimum_size = Vector2(330, 505)
	stage.sway = 0.12
	stage.tooltip_text = "Drag to turn, scroll to come closer"
	h.add_child(stage)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 370
	v.add_theme_constant_override("separation", 12)
	h.add_child(v)
	var t := Label.new()
	t.text = "Who are you?"
	t.add_theme_font_size_override("font_size", 30)
	t.add_theme_color_override("font_color", Hud.PAPER)
	v.add_child(t)
	v.add_child(tabs)
	for p: String in PAGES:
		tabs.add_child(Menu.button(p, false, func() -> void: _open(p)))
	rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 10)
	v.add_child(rows)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	v.add_child(foot)
	var any := Menu.button("Surprise me", false, func() -> void:
		look = Look.random()
		_open(page))
	var ok := Menu.button("That's me", true, func() -> void: done.emit(look))
	for b: Button in [any, ok]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		foot.add_child(b)
	_open("Body")
	ok.grab_focus.call_deferred()

func _open(p: String) -> void:
	page = p
	stage.close = 0.0 if p == "Body" else 0.92
	for b: Button in tabs.get_children():
		b.modulate = Color.WHITE if b.text == p else Color(1, 1, 1, 0.55)
	for c in rows.get_children():
		rows.remove_child(c)
		c.queue_free()
	for part: String in PAGES[p]:
		_row(part)
	stage.show_look(look)

func pick(part: String, v: int) -> void:
	look = Look.with(look, part, v)
	stage.show_look(look)

func _row(part: String) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	rows.add_child(box)
	var l := Label.new()
	l.text = TITLES[part]
	l.add_theme_color_override("font_color", Hud.TEAL)
	box.add_child(l)
	var v := Look.at(look, part)
	if ENDS.has(part):
		var row := HBoxContainer.new()
		box.add_child(row)
		row.add_child(_small(ENDS[part][0], HORIZONTAL_ALIGNMENT_RIGHT))
		var s := HSlider.new()
		s.max_value = Look.PARTS[part] - 1
		s.value = v
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		s.value_changed.connect(func(x: float) -> void: pick(part, int(x)))
		row.add_child(s)
		row.add_child(_small(ENDS[part][1], HORIZONTAL_ALIGNMENT_LEFT))
	else:
		var colours: Array = {"skin": Look.SKIN, "hair_colour": Look.HAIR_COLOUR, "eyes": Look.EYES, "dye": Look.DYE}.get(part, [])
		var names: Array = {"build": ["A", "B"], "hair": Look.HAIR_NAMES, "beard": Look.BEARD_NAMES, "marks": Look.MARK_NAMES}.get(part, [])
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 5)
		flow.add_theme_constant_override("v_separation", 6)
		box.add_child(flow)
		var group := ButtonGroup.new()
		for i: int in Look.PARTS[part]:
			var b := Button.new()
			b.toggle_mode = true
			b.button_group = group
			b.button_pressed = i == v
			if colours:
				b.custom_minimum_size = Vector2(31, 31)
				b.tooltip_text = "%s %d of %d" % [TITLES[part], i + 1, colours.size()]
				_dress(b, colours[i], 16)
			else:
				b.text = names[i]
				_dress(b, Color(1, 1, 1, 0.10), 8)
			b.pressed.connect(func() -> void: pick(part, i))
			flow.add_child(b)
	if NOTES.has(part):
		var n := _small(NOTES[part], HORIZONTAL_ALIGNMENT_LEFT)
		n.autowrap_mode = TextServer.AUTOWRAP_WORD
		box.add_child(n)

static func _dress(b: Button, c: Color, r: int) -> void:
	for st: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var f := Hud._flat(c if st != "hover" else c.lightened(0.15), r, 9)
		f.set_border_width_all({"pressed": 3, "hover_pressed": 3, "focus": 1}.get(st, 0))
		f.border_color = Hud.PAPER if st != "focus" else Hud.TEAL
		if st == "focus": f.draw_center = false
		b.add_theme_stylebox_override(st, f)

static func _small(t: String, side: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 13)
	l.modulate.a = 0.75
	l.custom_minimum_size.x = 62
	l.horizontal_alignment = side
	return l
