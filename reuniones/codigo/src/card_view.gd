class_name CardView
extends Control
## Una carta en pantalla.

const RATIO := 1.396

var data := {}
var owner_pid := ""
var zone := ""
var hide_face := false
var selected := false
var stack := 0
var buried := false   # tapada en un montón
var table: Node
var pic := TextureRect.new()
var over := Control.new()
var under := Control.new()
var _tw: Tween
var _down := Vector2.ZERO

func _init() -> void:
	under.set_anchors_preset(PRESET_FULL_RECT)
	under.mouse_filter = MOUSE_FILTER_IGNORE
	under.draw.connect(_shadow)
	add_child(under)
	pic.set_anchors_preset(PRESET_FULL_RECT)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.mouse_filter = MOUSE_FILTER_IGNORE
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(pic)
	over.set_anchors_preset(PRESET_FULL_RECT)
	over.mouse_filter = MOUSE_FILTER_IGNORE
	over.draw.connect(_paint)
	add_child(over)

func _ready() -> void:
	pic.material = UI.rounded_shader()
	Cards.image_ready.connect(_img)
	Cards.web_ready.connect(func(k): if k.begins_with("back"): refresh())
	Cards.card_ready.connect(func(id): if id == data.get("s", ""): refresh())
	mouse_entered.connect(_hover)

func _img(k: String) -> void:
	if data.get("s", "") != "" and k.begins_with(data.s):
		refresh()

func faced() -> bool:
	return not hide_face and not (data.get("fd", false) and data.get("s", "") == "")

func setup(d: Dictionary, p: String, z: String) -> void:
	data = d
	owner_pid = p
	zone = z
	refresh()

func refresh() -> void:
	over.z_index = 1 if alert() else 0
	if hide_face or data.get("fd", false):
		pic.texture = Cards.back_of(data.get("o", owner_pid))
	elif data.has("x"):
		pic.texture = null
	else:
		var big: Texture2D = Cards.image(data.get("s", ""), int(data.get("f", 0)), "big") if zone == "preview" else null
		pic.texture = big if big else Cards.image(data.get("s", ""), int(data.get("f", 0)))
	over.queue_redraw()

func place(pos: Vector2, sz: Vector2, rot: float, animate := true) -> void:
	size = sz
	pivot_offset = sz / 2
	if _tw:
		_tw.kill()
	if animate and is_inside_tree():
		_tw = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tw.tween_property(self, "position", pos, 0.18)
		_tw.tween_property(self, "rotation", rot, 0.18)
	else:
		position = pos
		rotation = rot
	over.queue_redraw()

const ALERT := Color("ffd21f")

func alert() -> bool:
	return zone in ["bf", "gy"] and owner_pid == Game.pid and Watch.missed(data.get("u", "")).size() > 0

func _alert_at() -> Vector2:
	# siempre arriba a la derecha, también con la carta girada
	var m := size.x * 0.15
	return Vector2(m, m) if data.get("t", false) and zone == "bf" else Vector2(size.x - m, m)

func on_alert(p: Vector2) -> bool:
	return p.distance_to(_alert_at()) < size.x * 0.2

func _hover() -> void:
	if table:
		table.hovered = self
		if not hide_face:
			table.preview(data)

func _shadow() -> void:
	if zone == "" or zone == "preview":
		return
	var b := UI.box(Color(0, 0, 0, 0.5), int(size.x * 0.06))
	b.shadow_color = Color(0, 0, 0, 0.42)
	b.shadow_size = int(clampf(size.x * 0.05, 2, 7))
	b.shadow_offset = Vector2(0, size.x * 0.025).rotated(-rotation)
	under.draw_style_box(b, Rect2(Vector2.ZERO, size))

func lift(on: bool) -> void:
	z_index = 1 if on else 0
	for c in [pic, over, under]:
		create_tween().tween_property(c, "position:y", -size.y * 0.12 if on else 0.0, 0.09)

func _paint() -> void:
	var s := size
	if pic.texture == null:
		over.draw_style_box(UI.box(Color("d9d2bd"), int(s.x * 0.05)), Rect2(Vector2.ZERO, s))
		var n: String = Cards.display_name(data.get("s", ""), data.get("n", ""))
		var fs := maxi(9, int(s.x * 0.12))
		over.draw_multiline_string(UI.bold, Vector2(s.x * 0.07, fs * 1.3), n, HORIZONTAL_ALIGNMENT_LEFT, s.x * 0.88, fs, 2, UI.INK)
		var fc: Dictionary = data.x if data.has("x") else Cards.face(data.get("s", ""), int(data.get("f", 0)))
		var ink := UI.INK
		over.draw_multiline_string(UI.bold, Vector2(s.x * 0.07, s.y * 0.27), str(fc.get("type", "")), HORIZONTAL_ALIGNMENT_LEFT, s.x * 0.88, int(fs * 0.8), 2, ink)
		if s.x > 130:
			over.draw_multiline_string(UI.body, Vector2(s.x * 0.07, s.y * 0.40), str(fc.get("text", "")), HORIZONTAL_ALIGNMENT_LEFT, s.x * 0.88, int(s.x * 0.058), 14, ink)
	var u := s.x / 100.0
	if zone == "bf":
		if data.get("t", false):
			# girada: las etiquetas se siguen leyendo derechas
			s = Vector2(size.y, size.x)
			over.draw_set_transform(size / 2 + (-s / 2).rotated(-PI / 2), -PI / 2)
		var f: Dictionary = data.x if data.has("x") else ({} if data.get("fd", false) else Cards.face(data.get("s", ""), int(data.get("f", 0))))
		var c: Dictionary = data.get("c", {})
		var p := str(f.get("p", ""))
		var t := str(f.get("t", ""))
		if data.get("fd", false) and int(data.get("r", 0)) == 0:
			p = "2"
			t = "2"
		var turned: Dictionary = Aura.becomes(data, owner_pid) if zone == "bf" else {}
		if turned.has("p") and p == "":
			p = str(turned.p)
			t = str(turned.t)
		if p != "" or t != "":
			var ex := Combat.extra(data) + (Aura.bonus(data, owner_pid) if zone == "bf" else Vector2i.ZERO)
			if p.is_valid_int():
				p = str(int(p) + ex.x)
			if t.is_valid_int():
				t = str(int(t) + ex.y)
			_badge(p + "/" + t, Vector2(s.x, s.y), Vector2(1, 1), Color("f3efe2") if ex == Vector2i.ZERO else UI.LIGHT, UI.INK, 21 * u)
		var y := s.y * 0.30
		for k in c:
			var col := {"+1/+1": Color("57a866"), "-1/-1": Color("8f4f6e"), "lealtad": Color("4a6fa5")}
			var tx: String = ("%d" % int(c[k])) if k in ["+1/+1", "-1/-1", "lealtad"] else "%s %d" % [k, int(c[k])]
			if k == "+1/+1":
				tx = "+%d" % int(c[k])
			elif k == "-1/-1":
				tx = "-%d" % int(c[k])
			_badge(tx, Vector2(0, y), Vector2(0, 0), col.get(k, Color("7a5c3a")), Color.WHITE, 19 * u)
			y += 25 * u
		var got: Array = Aura.gained(data, owner_pid) if zone == "bf" and not buried and Game.is_creature(data) else []
		for i in mini(got.size(), 4):
			_badge(Aura.label(got[i]) if i < 3 or got.size() == 4 else "+%d" % (got.size() - 3), Vector2(0, y), Vector2(0, 0), Color("2f6f73"), Color.WHITE, 15 * u)
			y += 20 * u
		for k in [["creature", "Criatura"], ["enchantment", "Encantamiento"], ["artifact", "Artefacto"]]:
			if turned.has(k[0]) and not buried:
				_badge(Lang.x(k[1]), Vector2(0, y), Vector2(0, 0), Color("7a4f8f"), Color.WHITE, 15 * u)
				y += 20 * u
		if stack > 1 and (stack > 2 or data.has("px")):
			_badge("x%d" % stack, Vector2(s.x, 0), Vector2(1, 0), UI.INK, Color.WHITE, 21 * u)
		if data.has("atk"):
			_badge("Ataca a " + Game.pname(data.atk), Vector2(s.x / 2, 0), Vector2(0.5, 0), UI.DANGER, Color.WHITE, 15 * u)
		if data.get("note", "") != "":
			_badge(data.note, Vector2(s.x / 2, s.y * 0.62), Vector2(0.5, 0), UI.INK, Color.WHITE, 15 * u)
		if data.has("o") and data.o != owner_pid:
			_badge("de " + Game.pname(data.o), Vector2(0, s.y), Vector2(0, 1), UI.INK, UI.TEXT, 14 * u)
		if data.get("nu", false):
			_badge("No endereza", Vector2(s.x / 2, s.y * 0.78), Vector2(0.5, 0), UI.INK, UI.TEXT, 14 * u)
		over.draw_set_transform(Vector2.ZERO)
		s = size
	if alert():
		sign_at(over, _alert_at(), maxf(9.0, 17 * u), data.get("t", false) and zone == "bf")
	if selected:
		var b := UI.box(Color.TRANSPARENT, int(s.x * 0.05), 0, maxi(2, int(3 * u)), UI.LIGHT)
		b.draw_center = false
		over.draw_style_box(b, Rect2(Vector2.ZERO, s).grow(2))

## El aviso de trigger olvidado: solo un signo de exclamación amarillo.
static func sign_at(c: Control, q: Vector2, r: float, turned := false) -> void:
	c.draw_circle(q + Vector2(0, r * 0.1), r * 1.2, Color(0, 0, 0, 0.45), true, -1, true)
	c.draw_circle(q, r * 1.1, UI.INK, true, -1, true)
	c.draw_circle(q, r * 0.94, ALERT, true, -1, true)
	var fs := maxi(11, int(r * 1.7))
	c.draw_set_transform(q, -PI / 2 if turned else 0.0)
	c.draw_string(UI.bold, Vector2(-r, fs * 0.34), "!", HORIZONTAL_ALIGNMENT_CENTER, r * 2, fs, UI.INK)
	c.draw_set_transform(Vector2.ZERO)

func _badge(t: String, at: Vector2, anchor: Vector2, bg: Color, fg: Color, fs: float) -> void:
	t = Lang.x(t)
	var f := maxi(11, int(fs))
	var w := UI.bold.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, f).x
	w = minf(w, size.x * 1.25)
	var r := Rect2(at - Vector2(w + f * 0.6, f * 1.15) * anchor, Vector2(w + f * 0.6, f * 1.15))
	over.draw_style_box(UI.box(bg, int(f * 0.25)), r)
	over.draw_string(UI.bold, r.position + Vector2(f * 0.3, f * 0.9), t, HORIZONTAL_ALIGNMENT_LEFT, w, f, fg)

func _gui_input(e: InputEvent) -> void:
	if not e is InputEventMouseButton or table == null:
		return
	if e.button_index == MOUSE_BUTTON_MIDDLE and e.pressed:
		if data.has("u"):
			Game.highlight(data.u)
		accept_event()
	elif e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
		table.card_menu(self)
		accept_event()
	elif e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_down = get_global_mouse_position()
			if e.double_click:
				table.card_double(self)
		elif _down.distance_to(get_global_mouse_position()) < 8:
			table.card_click(self, e.ctrl_pressed or e.shift_pressed, e.position)
		accept_event()

func _get_drag_data(p: Vector2):
	if table == null or not owner_pid == Game.pid:
		return null
	return table.start_drag(self, p)

func _can_drop_data(p: Vector2, d) -> bool:
	return table != null and table.can_drop_card(self, d, p)

func _drop_data(p: Vector2, d) -> void:
	table.drop_on_card(self, d, p)
