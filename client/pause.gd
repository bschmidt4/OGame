class_name Pause
extends CenterContainer
## Settings, and the way out. The world goes on meanwhile: it is everyone's.

signal changed(key: String, value: Variant)
signal resumed
signal left

const DEFAULTS := {"mouse": 1.0, "sound": 0.8, "fov": 58.0, "invert": false}
var values := {}
var quality := 2
var rays := false

func _init(v: Dictionary, q: int) -> void:
	values = v
	quality = q

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Hud._flat(Color(0.09, 0.12, 0.16, 0.90), 18, 30))
	add_child(p)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 380
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	var t := Label.new()
	t.text = "Resting"
	t.add_theme_font_size_override("font_size", 32)
	t.add_theme_color_override("font_color", Hud.PAPER)
	v.add_child(t)
	var n := Label.new()
	n.text = "The world goes on around you."
	n.add_theme_color_override("font_color", Hud.TEAL)
	v.add_child(n)
	_slider(v, "Look speed", "mouse", 0.2, 3.0, 0.05)
	_slider(v, "Sound", "sound", 0.0, 1.0, 0.05)
	_slider(v, "View angle", "fov", 50.0, 85.0, 1.0)
	var inv := CheckButton.new()
	inv.text = "Invert up and down"
	inv.button_pressed = values.invert
	inv.toggled.connect(func(on: bool) -> void: _pick("invert", on))
	v.add_child(inv)
	var row := HBoxContainer.new()
	v.add_child(row)
	var l := Label.new()
	l.text = "Picture"
	l.custom_minimum_size.x = 104
	row.add_child(l)
	var group := ButtonGroup.new()
	for i in Daylight.LEVELS.size():
		var b := Button.new()
		b.text = Daylight.LEVELS[i].capitalize()
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == quality
		Creator._dress(b, Color(1, 1, 1, 0.10), 8)
		b.pressed.connect(func() -> void: changed.emit("quality", i))
		row.add_child(b)
	if Rays.able():
		var rt := CheckButton.new()
		rt.text = "Ray tracing: real shadows, bounced light, reflections"
		rt.button_pressed = rays
		rt.toggled.connect(func(on: bool) -> void: changed.emit("rays", on))
		v.add_child(rt)
	var go := Menu.button("Back to the world", true, func() -> void: resumed.emit())
	v.add_child(go)
	v.add_child(Menu.button("Leave this world", false, func() -> void: left.emit()))
	go.grab_focus.call_deferred()

func _pick(k: String, x: Variant) -> void:
	values[k] = x
	changed.emit(k, x)

func _slider(v: Control, name_: String, k: String, lo: float, hi: float, step: float) -> void:
	var row := HBoxContainer.new()
	v.add_child(row)
	var l := Label.new()
	l.text = name_
	l.custom_minimum_size.x = 104
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = lo; s.max_value = hi; s.step = step
	s.value = values[k]
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value_changed.connect(func(x: float) -> void: _pick(k, x))
	row.add_child(s)
