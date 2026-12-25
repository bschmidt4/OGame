class_name Hud
extends CanvasLayer
## Everything drawn over the world.

signal craft(i: int)
signal eat(item: String)
signal hold(item: String)
signal wear(item: String)
signal strip(slot: String)
signal stash(item: String, n: int)
signal piece(t: String)
signal travel(way: Vector3i)
signal said(text: String)

const INK := Color(0.10, 0.13, 0.17, 0.78)
const PAPER := Color(0.97, 0.94, 0.86)
const TEAL := Color(0.45, 0.88, 0.92)
const WARM := Color(0.98, 0.80, 0.46)

var paint := Control.new()       # hearts, wheel, compass, prompt
var toasts := VBoxContainer.new()
var chat_log := RichTextLabel.new()
var chat_box := LineEdit.new()
var title := Label.new()
var subtitle := Label.new()
var bag := PanelContainer.new()
var bag_list := VBoxContainer.new()
var craft_list := VBoxContainer.new()
var gear_list := VBoxContainer.new()
var worth := Label.new()
var doll := Stage.new()
var my_look := PackedByteArray()
var box_col := VBoxContainer.new()
var box_list := VBoxContainer.new()
var build_bar := HBoxContainer.new()
var map := PanelContainer.new()
var map_view := Control.new()
var map_tex: ImageTexture
var map_at := Vector2.ZERO       # world position of the map's centre... kept as doubles below
var map_cx := 0.0
var map_cz := 0.0
var map_job := -1
var map_img: Image
var dead_panel := Label.new()
var fade := ColorRect.new()

var me := {}
var stamina := 1.0
var stamina_max := 100.0
var stamina_spent := false
var wheel_show := 0.0
var prompt := ""
var hint := ""
var foe := {}        ## the great foe being fought: title, hp (0..1), broken, fury
var foe_show := 0.0
var foe_was := 1.0   # the part of its strength lost just now, still draining
var foe_hold := 0.0
var foe_last := {"title": "", "hp": 0.0}
var lock_at := Vector2.INF   ## where on the screen the eyes are locked
var verdict := ["", 9.0, Color.WHITE]  ## great words across the middle: text, age, colour
var aimed := {}  # the built piece being looked at: name, hp, full, tip
var heading := 0.0
var where := [0.0, 0.0]
var temp := 15.0
var wet := 0.0
var clock_t := 0.5
var hurt_flash := 0.0
var box_open := {}               # {r, id, inv}
var building := ""
var world: WorldGen
var allies := []
var my_pid := 0

func _ready() -> void:
	var theme := Theme.new()
	theme.default_font_size = 15
	for s: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var b := _flat(Color(1, 1, 1, {"normal": 0.07, "hover": 0.18, "pressed": 0.28, "disabled": 0.03, "focus": 0.0}[s]), 6, 8)
		theme.set_stylebox(s, "Button", b)
	theme.set_color("font_color", "Button", PAPER)
	theme.set_color("font_disabled_color", "Button", Color(PAPER, 0.35))
	theme.set_color("font_color", "Label", PAPER)
	theme.set_stylebox("panel", "PanelContainer", _flat(INK, 14, 18))
	theme.set_stylebox("normal", "LineEdit", _flat(INK, 8, 10))
	var root := Control.new()
	root.theme = theme
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade)
	paint.set_anchors_preset(Control.PRESET_FULL_RECT)
	paint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paint.draw.connect(_paint)
	root.add_child(paint)

	toasts.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	toasts.offset_left = -300; toasts.offset_right = -24; toasts.offset_top = -80
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toasts)
	chat_log.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	chat_log.offset_left = 22; chat_log.offset_top = -230; chat_log.offset_right = 480; chat_log.offset_bottom = -62
	chat_log.scroll_following = true
	chat_log.bbcode_enabled = true
	chat_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chat_log.add_theme_constant_override("outline_size", 5)
	chat_log.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	root.add_child(chat_log)
	chat_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	chat_box.offset_left = 20; chat_box.offset_top = -56; chat_box.offset_right = 480; chat_box.offset_bottom = -20
	chat_box.placeholder_text = "Say something, or /help"
	chat_box.max_length = 240
	chat_box.visible = false
	chat_box.text_submitted.connect(func(t: String) -> void:
		chat_box.visible = false
		chat_box.text = ""
		if t.strip_edges() != "": said.emit(t))
	root.add_child(chat_box)

	for l: Label in [title, subtitle]:
		l.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_constant_override("outline_size", 8)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.35))
		l.modulate.a = 0.0
		root.add_child(l)
	title.offset_top = 128
	title.add_theme_font_size_override("font_size", 46)
	subtitle.offset_top = 188
	subtitle.add_theme_font_size_override("font_size", 17)
	dead_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dead_panel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dead_panel.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dead_panel.text = "You have fallen\n\nPress Space to wake"
	dead_panel.add_theme_font_size_override("font_size", 34)
	dead_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dead_panel.visible = false
	root.add_child(dead_panel)

	_make_bag(root)
	_make_map(root)
	build_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	build_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	build_bar.offset_top = -112; build_bar.offset_bottom = -78
	build_bar.visible = false
	root.add_child(build_bar)
	for t: String in Items.BUILD:
		var b := Button.new()
		b.text = Items.BUILD[t].name
		b.add_theme_font_size_override("font_size", 12)
		b.add_theme_stylebox_override("normal", _flat(INK, 6, 7))
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void: piece.emit(t))
		b.set_meta("t", t)
		build_bar.add_child(b)

static func _flat(c: Color, r: int, pad: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(r)
	s.set_content_margin_all(pad)
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	return s

func _column(parent: Control, head: String, list: VBoxContainer, w: int) -> VBoxContainer:
	var v := VBoxContainer.new()
	var l := Label.new()
	l.text = head
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", TEAL)
	v.add_child(l)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(w, 400)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	v.add_child(sc)
	parent.add_child(v)
	return v

func _make_bag(root: Control) -> void:
	bag.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	bag.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bag.grow_vertical = Control.GROW_DIRECTION_BOTH
	bag.visible = false
	root.add_child(bag)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 26)
	bag.add_child(h)
	_make_doll(h)
	_column(h, "Satchel", bag_list, 290)
	box_col = _column(h, "Storage", box_list, 250)
	_column(h, "Crafting", craft_list, 380)

func _make_map(root: Control) -> void:
	map.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	map.grow_horizontal = Control.GROW_DIRECTION_BOTH
	map.grow_vertical = Control.GROW_DIRECTION_BOTH
	map.visible = false
	root.add_child(map)
	map_view.custom_minimum_size = Vector2(620, 620)
	map_view.clip_contents = true
	map_view.draw.connect(_paint_map)
	map_view.gui_input.connect(_map_click)
	map.add_child(map_view)

func panel_open() -> bool:
	return bag.visible or map.visible or chat_box.visible

func close_panels() -> void:
	bag.visible = false
	map.visible = false
	chat_box.visible = false
	box_open = {}

func toggle_bag() -> void:
	var on := not bag.visible
	close_panels()
	bag.visible = on
	refresh()

func open_box(r: Vector2i, id: String, inv: Dictionary) -> void:
	box_open = {"r": r, "id": id, "inv": inv}
	map.visible = false
	bag.visible = true
	refresh()

func open_chat(text := "") -> void:
	chat_box.visible = true
	chat_box.text = text
	chat_box.grab_focus()
	chat_box.caret_column = text.length()

func refresh() -> void:
	if not bag.visible or me.is_empty():
		return
	for l: VBoxContainer in [bag_list, box_list, craft_list]:
		for c in l.get_children():
			c.queue_free()
	box_col.visible = not box_open.is_empty()
	_dress()
	for k: String in me.inv:
		var d: Dictionary = Items.DEF[k]
		var row := HBoxContainer.new()
		var n := Label.new()
		n.text = "%s  %s" % [d.name, "x%d" % me.inv[k] if me.inv[k] > 1 else ""]
		if me.wear.has(k):
			n.text += "  %d%%" % int(100.0 * (1.0 - float(me.wear[k]) / d.dur))
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.tooltip_text = d.get("tip", "")
		n.mouse_filter = Control.MOUSE_FILTER_STOP
		row.add_child(n)
		if box_open:
			_btn(row, "Store", func() -> void: stash.emit(k, me.inv.get(k, 0)))
		elif d.has("food") or d.has("use"):
			_btn(row, "Eat" if d.has("food") else "Absorb", func() -> void: eat.emit(k))
		elif d.has("slot"):
			_btn(row, "Wear", func() -> void: wear.emit(k))
		elif d.has("dmg"):
			_btn(row, "Stow" if me.held == k else "Hold", func() -> void: hold.emit("" if me.held == k else k))
		bag_list.add_child(row)
	if me.inv.is_empty():
		var n := Label.new()
		n.text = "Nothing yet.\n\nPull flax and shrubs for fibre, pick berries to eat, and strike trees for wood and boulders for stone. Bare hands will do."
		n.autowrap_mode = TextServer.AUTOWRAP_WORD
		n.modulate.a = 0.7
		bag_list.add_child(n)
	if box_open:
		for k: String in box_open.inv:
			var row := HBoxContainer.new()
			var n := Label.new()
			n.text = "%s  x%d" % [Items.DEF[k].name, box_open.inv[k]]
			n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(n)
			_btn(row, "Take", func() -> void: stash.emit(k, -9999))
			box_list.add_child(row)
	for i in Items.RECIPES.size():
		var r: Dictionary = Items.RECIPES[i]
		var row := HBoxContainer.new()
		var n := Label.new()
		n.text = "%s\n%s%s" % [Items.DEF[r.out].name + _worth(Items.DEF[r.out]), Items.label(r.cost), "  (at a %s)" % Items.BUILD[r.at].name.to_lower() if r.has("at") else ""]
		n.add_theme_font_size_override("font_size", 13)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.autowrap_mode = TextServer.AUTOWRAP_WORD
		row.add_child(n)
		var b := _btn(row, "Make", func() -> void: craft.emit(i))
		b.disabled = not Items.has(me.inv, r.cost)
		n.modulate.a = 0.5 if b.disabled else 1.0
		craft_list.add_child(row)

static func _worth(d: Dictionary) -> String:
	return "   armour %d%%, warmth +%d°%s" % [d.armour, d.warm, ", keeps rain out" if d.has("dry") else ""] if d.has("slot") else ""

## Who you are and what you have on, turning slowly.
func _dress() -> void:
	for c in gear_list.get_children():
		c.queue_free()
	if my_look:
		doll.show_look(my_look)
		doll.who.wear(Items.mask(me.gear))
		doll.who.hold(me.held)
	for slot: String in Items.SLOTS:
		var row := HBoxContainer.new()
		var n := Label.new()
		var item: String = me.gear.get(slot, "")
		n.text = "%s:  %s" % [Items.SLOTS[slot], Items.DEF[item].name if item != "" else "nothing"]
		n.modulate.a = 1.0 if item != "" else 0.5
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(n)
		if item != "":
			_btn(row, "Take off", func() -> void: strip.emit(slot))
		gear_list.add_child(row)
	worth.text = "Armour %d%%     Warmth +%d°" % [Items.total(me.gear, "armour"), Items.total(me.gear, "warm")]

func _make_doll(h: HBoxContainer) -> void:
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 230
	h.add_child(col)
	doll.custom_minimum_size = Vector2(230, 270)
	col.add_child(doll)
	worth.add_theme_font_size_override("font_size", 13)
	col.add_child(worth)
	col.add_child(gear_list)

func _btn(row: Control, text: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(f)
	row.add_child(b)
	return b

func toast(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	toasts.add_child(l)
	if toasts.get_child_count() > 7:
		toasts.get_child(0).queue_free()
	var t := l.create_tween()
	t.tween_interval(2.6)
	t.tween_property(l, "modulate:a", 0.0, 0.7)
	t.tween_callback(l.queue_free)

var banners := []  # shown one after another

func banner(a: String, b: String) -> void:
	banners.append([a, b])
	if banners.size() == 1:
		_next_banner()

func _next_banner() -> void:
	title.text = banners[0][0]
	subtitle.text = banners[0][1]
	var t := create_tween()
	t.tween_property(title, "modulate:a", 1.0, 0.9)
	t.parallel().tween_property(subtitle, "modulate:a", 1.0, 0.9)
	t.tween_interval(3.2 if banners[0][1].length() < 70 else 5.5)
	t.tween_property(title, "modulate:a", 0.0, 1.4)
	t.parallel().tween_property(subtitle, "modulate:a", 0.0, 1.4)
	t.tween_callback(func() -> void:
		banners.pop_front()
		if banners: _next_banner())

func add_chat(kind: String, who: String, text: String) -> void:
	var c: String = {"all": "#f6efdc", "ally": "#7fe3b0", "news": "#f3c877", "info": "#8fdcea"}.get(kind, "#ffffff")
	chat_log.push_color(Color(c))
	chat_log.add_text(("%s: " % who if who != "" else "") + text)
	chat_log.pop()
	chat_log.newline()
	if chat_log.get_paragraph_count() > 80:
		chat_log.remove_paragraph(0)

func tick(dt: float) -> void:
	hurt_flash = maxf(hurt_flash - dt * 1.8, 0.0)
	wheel_show = move_toward(wheel_show, 1.0 if stamina < stamina_max - 0.5 else 0.0, dt * 4.0)
	verdict[1] += dt
	foe_show = move_toward(foe_show, 1.0 if foe else 0.0, dt * (1.6 if foe else 0.7))
	if foe:
		if foe.hp < foe_last.get("hp", 1.0) - 0.0005: foe_hold = 0.8
		if foe_last.get("title", "") != foe.title: foe_was = foe.hp
		foe_last = foe.duplicate()
	foe_hold -= dt
	if foe_hold <= 0.0: foe_was = move_toward(foe_was, foe_last.get("hp", 0.0), dt * 0.35)
	foe_was = maxf(foe_was, foe_last.get("hp", 0.0))
	fade.color = Color(0.7, 0.08, 0.05, hurt_flash * 0.32)
	dead_panel.visible = me.get("dead", false)
	build_bar.visible = building != ""
	for b: Button in build_bar.get_children():
		b.modulate = Color(0.5, 1.0, 1.0) if b.get_meta("t") == building else Color.WHITE
	paint.queue_redraw()
	if map.visible:
		map_view.queue_redraw()

func _text(c: Control, p: Vector2, s: String, size: int, col := PAPER, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	var f := ThemeDB.fallback_font
	c.draw_string_outline(f, p, s, align, w, size, 6, Color(0.03, 0.04, 0.06, 0.72 * col.a))
	c.draw_string(f, p, s, align, w, size, col)

func _heart(p: Vector2, r: float, fill: float) -> void:
	var blood := Color(0.94, 0.25, 0.27) if me.get("venom", 0.0) <= 0.0 else Color(0.55, 0.72, 0.18)
	var pts := PackedVector2Array()
	for i in 28:
		var t := TAU * i / 28.0
		pts.append(p + Vector2(16 * pow(sin(t), 3), -(13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t))) * r / 16.0)
	paint.draw_colored_polygon(pts, Color(0.08, 0.05, 0.07, 0.55))
	if fill > 0.05:
		var q := PackedVector2Array()
		var edge := p.x - r + 2.0 * r * fill
		for v in pts:
			q.append(Vector2(minf(v.x, edge), v.y))
		if fill >= 0.99:
			paint.draw_colored_polygon(q, blood)
		else:
			paint.draw_set_transform(Vector2.ZERO)
			for part: PackedVector2Array in Geometry2D.intersect_polygons(pts, PackedVector2Array([p + Vector2(-r - 1, -r - 2), Vector2(edge, p.y - r - 2), Vector2(edge, p.y + r + 2), p + Vector2(-r - 1, r + 2)])):
				paint.draw_colored_polygon(part, blood)
	pts.append(pts[0])
	paint.draw_polyline(pts, Color(1, 1, 1, 0.55), 1.2, true)

func _paint() -> void:
	if me.is_empty():
		return
	var sz := paint.size
	# hearts: 20 health each
	for i in int(me.max_hp / 20.0):
		_heart(Vector2(38 + (i % 12) * 29, 36 + (i / 12) * 28), 11.5, clampf((me.hp - i * 20.0) / 20.0, 0, 1))
	# hunger
	var y := 62.0 + 28.0 * int((me.max_hp / 20.0 - 1) / 12)
	paint.draw_rect(Rect2(28, y, 140, 7), Color(0, 0, 0, 0.45))
	paint.draw_rect(Rect2(28, y, 1.4 * me.hunger, 7), Color(0.95, 0.72, 0.30) if me.hunger > 25 else Color(0.95, 0.40, 0.2))
	# temperature and clock
	var cold: bool = temp < 0.0
	_text(paint, Vector2(sz.x - 180, 40), "%d°  %02d:%02d" % [roundi(temp), int(clock_t * 24), int(fmod(clock_t * 24, 1.0) * 60)], 18, Color(0.6, 0.85, 1.0) if cold else PAPER, HORIZONTAL_ALIGNMENT_RIGHT, 156)
	if cold:
		_text(paint, Vector2(sz.x - 260, 62), "Freezing: get dry by a fire" if wet > 0.4 else "Freezing: find fire or warmer clothes", 13, Color(0.6, 0.85, 1.0), HORIZONTAL_ALIGNMENT_RIGHT, 236)
	elif me.get("venom", 0.0) > 0.0:
		_text(paint, Vector2(sz.x - 260, 62), "Poisoned: a bitter tonic cures it", 13, Color(0.75, 0.95, 0.35), HORIZONTAL_ALIGNMENT_RIGHT, 236)
	elif wet > 0.3:
		_text(paint, Vector2(sz.x - 260, 62), "Soaked" if wet > 0.8 else "Damp", 13, Color(0.6, 0.85, 1.0, 0.85), HORIZONTAL_ALIGNMENT_RIGHT, 236)
	# compass
	var c := Vector2(sz.x * 0.5, 30)
	paint.draw_line(c + Vector2(-170, 10), c + Vector2(170, 10), Color(1, 1, 1, 0.35), 1.0)
	for i in 8:
		var d := wrapf(-heading - i * PI / 4, -PI, PI)
		if absf(d) < 1.15:
			var n: String = ["N", "", "E", "", "S", "", "W", ""][i]
			var px := c.x + sin(-d) * 185.0
			if n != "":
				_text(paint, Vector2(px - 20, c.y + 3), n, 17, Color(PAPER, 1.0 - absf(d) * 0.7), HORIZONTAL_ALIGNMENT_CENTER, 40)
			else:
				paint.draw_line(Vector2(px, c.y + 5), Vector2(px, c.y + 10), Color(1, 1, 1, 0.5), 1.0)
	# stamina wheel beside the figure
	if wheel_show > 0.0:
		var w := Vector2(sz.x * 0.5 + 62, sz.y * 0.5 - 34)
		var laps := int(ceil(stamina_max / 100.0))
		for k in laps:
			var r := 20.0 + k * 7.0
			var part := clampf(minf(stamina_max - k * 100.0, 100.0) / 100.0, 0, 1)
			var have := clampf((stamina - k * 100.0) / 100.0, 0, 1)
			paint.draw_arc(w, r, -PI / 2, -PI / 2 + TAU * part, 40, Color(0, 0, 0, 0.45 * wheel_show), 7.5, true)
			var col := Color(0.95, 0.30, 0.25) if stamina_spent else Color(0.48, 0.90, 0.36) if stamina > 25 else Color(0.98, 0.75, 0.25)
			if have > 0.01:
				paint.draw_arc(w, r, -PI / 2, -PI / 2 + TAU * have, 40, Color(col, wheel_show), 5.5, true)
	if lock_at != Vector2.INF:
		paint.draw_circle(lock_at, 9.0, Color(1, 1, 1, 0.16))
		paint.draw_circle(lock_at, 4.0, Color(1.0, 0.97, 0.88, 0.95))
	else:
		paint.draw_circle(sz * 0.5, 2.2, Color(1, 1, 1, 0.55))
	if foe_show > 0.01: _paint_foe(sz)
	if verdict[1] < 5.5: _paint_verdict(sz)
	if prompt != "":
		var f := ThemeDB.fallback_font
		var pw := f.get_string_size(prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		var p := Vector2(sz.x * 0.5 - pw * 0.5, sz.y * 0.64)
		paint.draw_style_box(_flat(INK, 9, 0), Rect2(p - Vector2(44, 24), Vector2(pw + 60, 36)))
		paint.draw_style_box(_flat(PAPER, 5, 0), Rect2(p - Vector2(34, 17), Vector2(23, 23)))
		paint.draw_string(f, p - Vector2(28, 0), "E", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.1, 0.12, 0.16))
		paint.draw_string(f, p, prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, PAPER)
	if aimed:
		var mid := Vector2(sz.x * 0.5, sz.y * 0.5 - 92)
		_text(paint, mid + Vector2(-150, -8), aimed.name, 14, PAPER, HORIZONTAL_ALIGNMENT_CENTER, 300)
		var part := clampf(aimed.hp / aimed.full, 0.0, 1.0)
		paint.draw_style_box(_flat(Color(INK, 0.7), 4, 0), Rect2(mid + Vector2(-62, 0), Vector2(124, 9)))
		if part > 0.02:
			paint.draw_style_box(_flat(Color(0.93, 0.36, 0.28).lerp(Color(0.56, 0.86, 0.46), part), 3, 0), Rect2(mid + Vector2(-60, 2), Vector2(120 * part, 5)))
		if aimed.tip != "":
			_text(paint, mid + Vector2(-200, 28), aimed.tip, 13, Color(PAPER, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 400)
	if hint != "":
		_text(paint, Vector2(0, sz.y - 26), hint, 13, Color(PAPER, 0.75), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
	if me.held != "":
		_text(paint, Vector2(sz.x - 240, sz.y - 30), Items.DEF[me.held].name, 16, PAPER, HORIZONTAL_ALIGNMENT_RIGHT, 216)

## Its name and strength across the foot of the screen.
func _paint_foe(sz: Vector2) -> void:
	var w := minf(sz.x * 0.56, 900.0)
	var o := Vector2((sz.x - w) * 0.5, sz.y - 92.0)
	var a := foe_show
	_text(paint, o + Vector2(2, -9), foe_last.title, 19, Color(PAPER, a))
	paint.draw_rect(Rect2(o - Vector2(2, 2), Vector2(w + 4, 14)), Color(0.02, 0.02, 0.03, 0.72 * a))
	paint.draw_rect(Rect2(o - Vector2(2, 2), Vector2(w + 4, 14)), Color(0.72, 0.62, 0.40, 0.65 * a), false, 1.0)
	var part := clampf(foe_last.hp, 0.0, 1.0)
	paint.draw_rect(Rect2(o, Vector2(w * clampf(foe_was, 0.0, 1.0), 10)), Color(0.92, 0.74, 0.30, 0.9 * a))
	paint.draw_rect(Rect2(o, Vector2(w * part, 10)), Color(0.62, 0.10, 0.10, a))
	paint.draw_rect(Rect2(o, Vector2(w * part, 4)), Color(0.80, 0.22, 0.18, a))
	if foe_last.get("broken", false):
		_text(paint, o + Vector2(0, -34), "Off balance: strike now", 15, Color(1.0, 0.86, 0.45, a * (0.65 + 0.35 * sin(Time.get_ticks_msec() * 0.009))), HORIZONTAL_ALIGNMENT_CENTER, w)

func say(text: String, col: Color) -> void:
	verdict = [text, 0.0, col]

func _paint_verdict(sz: Vector2) -> void:
	var t: float = verdict[1]
	var a := smoothstep(0.0, 0.9, t) * (1.0 - smoothstep(4.0, 5.4, t))
	var mid := sz.y * 0.44
	for q: Array in [[-86.0, -34.0, 0.0, 0.64], [-34.0, 34.0, 0.64, 0.64], [34.0, 86.0, 0.64, 0.0]]:  # a band of dusk behind the words
		var c0 := Color(0, 0, 0, q[2] * a)
		var c1 := Color(0, 0, 0, q[3] * a)
		paint.draw_polygon(PackedVector2Array([Vector2(0, mid + q[0]), Vector2(sz.x, mid + q[0]), Vector2(sz.x, mid + q[1]), Vector2(0, mid + q[1])]), PackedColorArray([c0, c0, c1, c1]))
	var size := int(minf(sz.x / 19.0, 66.0))
	var f := ThemeDB.fallback_font
	var text: String = " ".join(verdict[0].split("")).replace("   ", "    ")
	var grow := 1.0 + 0.035 * t / 5.0
	var wide := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if wide * grow > sz.x * 0.94: grow = sz.x * 0.94 / wide
	paint.draw_set_transform(Vector2(sz.x * 0.5, mid + size * 0.34), 0.0, Vector2(grow, grow))
	var col: Color = verdict[2]
	paint.draw_string_outline(f, Vector2(-wide * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 14, Color(col, 0.10 * a))
	paint.draw_string(f, Vector2(-wide * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(col, a))
	paint.draw_set_transform(Vector2.ZERO)

# ---------------------------------------------------------------- map

const MAP_PX := 160
const MAP_M := 24.0  # metres per pixel

func toggle_map() -> void:
	var on := not map.visible
	close_panels()
	map.visible = on
	if on:
		_draw_map_async()

func _draw_map_async() -> void:
	if map_job != -1:
		return
	map_cx = snappedf(where[0], 512.0)
	map_cz = snappedf(where[1], 512.0)
	var x0 := map_cx - MAP_PX * MAP_M * 0.5
	var z0 := map_cz - MAP_PX * MAP_M * 0.5
	map_tex = null
	map_job = WorkerThreadPool.add_task(func() -> void: map_img = render_map(world, x0, z0), true)  # someone is waiting: ahead of the terrain queue

## A shaded chart of the land, drawn from the generator.
static func render_map(w: WorldGen, x0: float, z0: float) -> Image:
	var wet := []
	var h := w.height_grid(x0, z0, MAP_M, MAP_PX + 1, wet)
	var n := MAP_PX / 8 + 1
	var cl := PackedVector2Array()
	for j in n:
		for i in n:
			cl.append(w.climate(x0 + i * 8 * MAP_M, z0 + j * 8 * MAP_M))
	var img := Image.create(MAP_PX, MAP_PX, false, Image.FORMAT_RGB8)
	for j in MAP_PX:
		for i in MAP_PX:
			var a := h[j * (MAP_PX + 1) + i]
			var c: Color
			if a < 0.0:
				c = Color(0.42, 0.70, 0.76).lerp(Color(0.22, 0.46, 0.60), smoothstep(0, -10, a))
			else:
				var u := i / 8.0 - i / 8
				var v := j / 8.0 - j / 8
				var k := (j / 8) * n + i / 8
				var k0 := cl[k].lerp(cl[k + 1], u).lerp(cl[k + n].lerp(cl[k + n + 1], u), v)
				var dx := h[j * (MAP_PX + 1) + i + 1] - a
				var dz := h[(j + 1) * (MAP_PX + 1) + i] - a
				c = WorldGen.ground_color(k0, a).lerp(Color(0.93, 0.87, 0.72), 0.30)
				c = c * clampf(1.0 - (dx + dz) * 0.030, 0.62, 1.22)
				if int(a / 20.0) != int((a + dx) / 20.0) or int(a / 20.0) != int((a + dz) / 20.0):
					c = c * 0.86
			if wet and wet[0][j * (MAP_PX + 1) + i] < 0.0:
				c = Color(0.36, 0.64, 0.74)
			img.set_pixel(i, j, c)
	return img

func _map_pos(x: float, z: float) -> Vector2:
	return map_view.size * 0.5 + Vector2(x - map_cx, z - map_cz) / (MAP_PX * MAP_M) * map_view.size.x

## The circles that remember you: [region and quarter, place on the map].
func _ways() -> Array:
	var out := []
	for t: Array in me.get("ways", []):
		var lm := world.circle(Vector2i(t[0], t[1]), t[2])
		if lm: out.append([Vector3i(t[0], t[1], t[2]), _map_pos(lm.x, lm.z)])
	return out

func _paint_map() -> void:
	if map_job != -1 and WorkerThreadPool.is_task_completed(map_job):
		WorkerThreadPool.wait_for_task_completion(map_job)
		map_job = -1
		map_tex = ImageTexture.create_from_image(map_img)
	if map_tex == null:
		_text(map_view, Vector2(0, 310), "Unrolling the map...", 18, PAPER, HORIZONTAL_ALIGNMENT_CENTER, 620)
		return
	map_view.draw_texture_rect(map_tex, Rect2(Vector2.ZERO, map_view.size), false)
	# known land: regions walked
	var known := {}
	for s: Array in me.get("seen", []):
		known[Vector2i(s[0], s[1])] = true
	var ways := _ways()
	var c := Cfg.region_of(map_cx, map_cz)
	var cell := map_view.size.x * Cfg.REGION / (MAP_PX * MAP_M)
	for dz in range(-5, 5):
		for dx in range(-5, 5):
			var r := c + Vector2i(dx, dz)
			var p := _map_pos(r.x * 512.0, r.y * 512.0)
			if not known.has(r):
				map_view.draw_rect(Rect2(p, Vector2(cell, cell)), Color(0.13, 0.17, 0.22, 0.86))
	for t: Array in ways:  # and the land just round a circle that knows you, thinning at the edge
		if not Rect2(Vector2.ZERO, map_view.size).grow(-cell * 0.44).has_point(t[1]):
			continue
		for k in 5:
			var ring := PackedVector2Array()
			var uv := PackedVector2Array()
			for i in 40:
				ring.append(t[1] + Vector2.from_angle(TAU * i / 40.0) * cell * (0.44 - k * 0.03))
				uv.append(ring[i] / map_view.size)
			map_view.draw_colored_polygon(ring, Color(1, 1, 1, 0.4), uv, map_tex)
	for dz in range(-5, 5):
		for dx in range(-5, 5):
			var r := c + Vector2i(dx, dz)
			var p := _map_pos(r.x * 512.0, r.y * 512.0)
			if not known.has(r):
				continue
			map_view.draw_rect(Rect2(p, Vector2(cell, cell)), Color(1, 1, 1, 0.10), false, 1.0)
			_text(map_view, p + Vector2(0, 14), Names.region(world, r), 10, Color(PAPER, 0.9), HORIZONTAL_ALIGNMENT_CENTER, cell)
			for lm: Dictionary in world.landmarks(r):
				var q := _map_pos(lm.x, lm.z)
				var col: Color = {"vault": Color(1.0, 0.62, 0.2), "camp": Color(0.95, 0.35, 0.3), "ruins": Color(0.92, 0.9, 0.82), "stones": WARM, "abbey": Color(0.45, 0.62, 1.0), "rampart": Color(0.80, 0.80, 0.70), "mural": Color(0.25, 0.85, 0.80), "court": Color(1.0, 0.84, 0.25), "lair": Color(0.55, 0.88, 1.0)}[lm.type]
				if lm.type in ["court", "lair"]:  # a great foe
					var s := PackedVector2Array()
					for i in 16: s.append(q + Vector2.from_angle(TAU * i / 16.0) * (9.0 if i % 2 == 0 else 4.5))
					map_view.draw_colored_polygon(s, Color(0, 0, 0, 0.6))
					for i in 16: s[i] = q + (s[i] - q) * 0.78
					map_view.draw_colored_polygon(s, col)
					continue
				if lm.type == "stones":  # a ring of stones, seen as the birds see it
					for i in 7:
						var o := q + Vector2.from_angle(TAU * i / 7.0) * 5.0
						map_view.draw_circle(o, 2.2, Color(0, 0, 0, 0.6))
						map_view.draw_circle(o, 1.4, col)
					continue
				map_view.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -5), q + Vector2(5, 0), q + Vector2(0, 5), q + Vector2(-5, 0)]), Color(0, 0, 0, 0.6))
				map_view.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -3.5), q + Vector2(3.5, 0), q + Vector2(0, 3.5), q + Vector2(-3.5, 0)]), col)
	for t: Array in ways:
		map_view.draw_circle(t[1], 3.0, WARM)
		map_view.draw_arc(t[1], 10, 0, TAU, 24, WARM, 2.0, true)
	if me.get("bed") != null:
		_text(map_view, _map_pos(me.bed[0], me.bed[2]) + Vector2(-5, 5), "⌂", 16)
	for a: Array in allies:
		if a[0] != my_pid:
			map_view.draw_circle(_map_pos(a[2], a[3]), 4.0, Color(0.45, 0.95, 0.62))
			_text(map_view, _map_pos(a[2], a[3]) + Vector2(7, 4), a[1], 11, Color(0.7, 1, 0.8))
	var p := _map_pos(where[0], where[1])
	var f := Vector2(-sin(heading), -cos(heading))
	map_view.draw_colored_polygon(PackedVector2Array([p + f * 11, p + f.rotated(2.5) * 8, p + f.rotated(-2.5) * 8]), Color(1.0, 0.85, 0.25))
	_text(map_view, Vector2(10, map_view.size.y - 28), "Click a ringed stone circle to travel", 11)
	_text(map_view, Vector2(10, map_view.size.y - 12), "◆ orange vault  red camp  white ruins  light blue abbey  grey rampart  teal painted door   ✶ gold or ice: a great foe", 11)

func _map_click(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		for t: Array in _ways():
			if t[1].distance_to(e.position) < 13:
				travel.emit(t[0])
				close_panels()
				return

func _exit_tree() -> void:
	if map_job != -1:
		WorkerThreadPool.wait_for_task_completion(map_job)
