class_name Menu
extends CanvasLayer
## Title screen: a name, a world address, who you are, and two ways in.

signal looked(look: PackedByteArray)
signal go(name_: String, address: String, host: bool)

var who := LineEdit.new()
var addr := LineEdit.new()
var note := Label.new()
var look := PackedByteArray()  ## set before use
var front: Control
var creator: Creator
var buttons: Array[Button] = []

func _ready() -> void:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(c)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Hud._flat(Color(0.09, 0.12, 0.16, 0.72), 18, 34))
	c.add_child(p)
	front = p
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 380
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	var t := Label.new()
	t.text = "OGame"
	t.add_theme_font_size_override("font_size", 56)
	t.add_theme_color_override("font_color", Hud.PAPER)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var s := Label.new()
	s.text = "One endless world. Everyone in it."
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.add_theme_color_override("font_color", Hud.TEAL)
	v.add_child(s)
	who.placeholder_text = "Your name (3 to 16 letters)"
	who.max_length = 16
	addr.placeholder_text = "World address, such as 203.0.113.5:7700"
	for l: LineEdit in [who, addr]:
		l.add_theme_stylebox_override("normal", Hud._flat(Color(1, 1, 1, 0.09), 8, 12))
		l.custom_minimum_size.y = 42
		v.add_child(l)
	v.add_child(button("Your character", false, _create))
	for b: Array in [["Start a world on this computer", true], ["Join the world at this address", false]]:
		var k := button(b[0], b[1], func() -> void: _press(b[1]))
		v.add_child(k)
		buttons.append(k)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD
	note.add_theme_color_override("font_color", Color(1.0, 0.82, 0.55))
	v.add_child(note)

static func button(text: String, strong: bool, f: Callable) -> Button:
	var k := Button.new()
	k.text = text
	k.custom_minimum_size.y = 44
	k.add_theme_stylebox_override("normal", Hud._flat(Color(0.20, 0.52, 0.60, 0.9) if strong else Color(1, 1, 1, 0.12), 8, 12))
	k.add_theme_stylebox_override("hover", Hud._flat(Color(0.26, 0.64, 0.72, 0.95) if strong else Color(1, 1, 1, 0.22), 8, 12))
	k.pressed.connect(f)
	return k

func _create() -> void:
	front.visible = false
	creator = Creator.new(look)
	front.get_parent().add_child(creator)
	creator.done.connect(func(l: PackedByteArray) -> void:
		look = l
		looked.emit(l)
		creator.queue_free()
		creator = null
		front.visible = true)

func _press(host: bool) -> void:
	if who.text.strip_edges().length() < 3:
		say("Pick a name of at least 3 letters.")
		return
	if not host and addr.text.strip_edges() == "":
		say("Enter the address of a world to join.")
		return
	busy(true)
	say("Starting the world..." if host else "Finding the world...")
	go.emit(who.text.strip_edges(), "127.0.0.1" if host else addr.text.strip_edges(), host)

func busy(on: bool) -> void:
	for b in buttons:
		b.disabled = on

func say(t: String) -> void:
	note.text = t
