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
var art: Texture2D   # ilustración propia de una ficha, dentro del marco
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
	Cards.web_ready.connect(func(k): if k.begins_with("back") or data.has("im") and k.ends_with(data.im): refresh())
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
	art = null
	var own: Texture2D = null if hide_face or data.get("fd", false) else Cards.own_art(data)
	if hide_face or data.get("fd", false):
		pic.texture = Cards.back_of(data.get("o", owner_pid))
	elif own:
		pic.texture = own if data.get("imf", false) else null
		art = null if data.get("imf", false) else own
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
	if art:
		_framed()
	elif pic.texture == null:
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
		var eng: bool = data.has("eng")
		var turned: Dictionary = Aura.becomes(data, owner_pid) if zone == "bf" and not eng else {}
		if eng:
			p = str(data.vp[0]) if data.has("vp") else ""
			t = str(data.vp[1]) if data.has("vp") else ""
		if turned.has("p") and p == "":
			p = str(turned.p)
			t = str(turned.t)
		var based: bool = not eng and (data.has("bp") or data.has("bt") or p != "" and Combat.base(data, Vector2i(-99, -99)).x != -99)
		if zone == "bf" and not eng and (p.contains("*") or t.contains("*")):
			var st := More.star(data)
			p = str(st.get("p", p))
			t = str(st.get("t", t))
		if based:
			var nb := Combat.base(data, Vector2i.ZERO)
			p = str(nb.x)
			t = str(nb.y)
		if p != "" or t != "":
			var ex := Vector2i.ZERO if eng else Combat.extra(data) + (Aura.bonus(data, owner_pid) if zone == "bf" else Vector2i.ZERO)
			if p.is_valid_int():
				p = str(int(p) + ex.x)
			if t.is_valid_int():
				t = str(int(t) + ex.y)
			_badge(p + "/" + t, Vector2(s.x, s.y), Vector2(1, 1), Color("f3efe2") if ex == Vector2i.ZERO and not based else UI.LIGHT, UI.INK, 21 * u)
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
		var got: Array = Aura.gained(data, owner_pid) if zone == "bf" and not eng and not buried and Game.is_creature(data) else []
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
		var low := s.y
		var what := mark()
		if what != "" and not buried:
			low -= _mark(what, s, u)
		if data.has("o") and data.o != owner_pid:
			_badge("de " + Game.pname(data.o), Vector2(0, low), Vector2(0, 1), UI.INK, UI.TEXT, 14 * u)
		if data.get("nu", false):
			_badge("No endereza", Vector2(s.x / 2, s.y * 0.78), Vector2(0.5, 0), UI.INK, UI.TEXT, 14 * u)
		over.draw_set_transform(Vector2.ZERO)
		s = size
	if alert():
		sign_at(over, _alert_at(), maxf(9.0, 17 * u), data.get("t", false) and zone == "bf")
	if data.has("can"):
		var g := UI.box(Color.TRANSPARENT, int(s.x * 0.05), 0, maxi(2, int(3.4 * u)), Color("ffcf4a") if int(data.can) == 2 else Color("5fd38a"))
		g.draw_center = false
		over.draw_style_box(g, Rect2(Vector2.ZERO, s).grow(2))
	if selected:
		var b := UI.box(Color.TRANSPARENT, int(s.x * 0.05), 0, maxi(2, int(3 * u)), UI.LIGHT)
		b.draw_center = false
		over.draw_style_box(b, Rect2(Vector2.ZERO, s).grow(2))

## "copia", "ficha" o "": lo que no es una carta de verdad del mazo.
func mark() -> String:
	if data.has("was") or data.get("cp", false):
		return "copia"
	if data.get("k", false) and not (data.has("x") and str(data.x.get("type", "")) == "Emblem"):
		return "ficha"
	return ""

const COPY := Color("58c4d0")
const TOKEN := Color("e9e2d0")

## Borde de color y una etiqueta con dibujo: dos cartas para las copias, una moneda para las fichas.
func _mark(what: String, s: Vector2, u: float) -> float:
	var col := COPY if what == "copia" else TOKEN
	var b := UI.box(Color.TRANSPARENT, int(s.x * 0.05), 0, maxi(2, int(2.4 * u)), col)
	b.draw_center = false
	over.draw_style_box(b, Rect2(Vector2.ZERO, s))
	var f := maxi(11, int(13 * u))
	var h := f * 1.35
	var t := Lang.x("Copia" if what == "copia" else "Ficha") if s.x > 74 else ""
	var w := h * 1.05 + (UI.bold.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, f).x + f * 0.45 if t != "" else 0.0)
	over.draw_style_box(UI.box(col, int(f * 0.2)), Rect2(0, s.y - h, w, h))
	var c := Vector2(h * 0.52, s.y - h * 0.5)
	if what == "copia":
		var q := Vector2(h * 0.36, h * 0.5)
		over.draw_rect(Rect2(c - q / 2 + Vector2(-h * 0.1, -h * 0.07), q), UI.INK, false, maxf(1.0, h * 0.07))
		over.draw_rect(Rect2(c - q / 2 + Vector2(h * 0.1, h * 0.07), q), UI.INK)
	else:
		over.draw_circle(c, h * 0.3, UI.INK, true, -1, true)
		over.draw_circle(c, h * 0.17, col, true, -1, true)
	if t != "":
		over.draw_string(UI.bold, Vector2(h * 1.02, s.y - h * 0.5 + f * 0.35), t, HORIZONTAL_ALIGNMENT_LEFT, -1, f, UI.INK)
	return h + 2

## El aviso de trigger olvidado: solo un signo de exclamación amarillo.
static func sign_at(c: Control, q: Vector2, r: float, turned := false) -> void:
	c.draw_circle(q + Vector2(0, r * 0.1), r * 1.2, Color(0, 0, 0, 0.45), true, -1, true)
	c.draw_circle(q, r * 1.1, UI.INK, true, -1, true)
	c.draw_circle(q, r * 0.94, ALERT, true, -1, true)
	var fs := maxi(11, int(r * 1.7))
	c.draw_set_transform(q, -PI / 2 if turned else 0.0)
	c.draw_string(UI.bold, Vector2(-r, fs * 0.34), "!", HORIZONTAL_ALIGNMENT_CENTER, r * 2, fs, UI.INK)
	c.draw_set_transform(Vector2.ZERO)

## Una ficha con ilustración propia: marco, nombre, tipo y, si lo tiene, su texto.
func _framed() -> void:
	var s := size
	var f: Dictionary = data.x if data.has("x") else Cards.face(data.get("s", ""), int(data.get("f", 0)))
	var txt := str(f.get("text", f.get("or", "")))
	var m := s.x * 0.045
	var bar := s.x * 0.115
	over.draw_style_box(UI.box(Color("1c1815"), int(s.x * 0.05)), Rect2(Vector2.ZERO, s))
	var top := Rect2(m, m, s.x - 2 * m, bar)
	var bottom := s.y * (0.60 if txt != "" else 0.865)
	var box := Rect2(m, top.end.y + m * 0.4, s.x - 2 * m, bottom - top.end.y - m * 0.8)
	# la imagen llena el hueco; lo que sobra se recorta por el centro, algo más por abajo
	var ts := art.get_size()
	var k := minf(ts.x / box.size.x, ts.y / box.size.y)
	var cut := box.size * k
	over.draw_texture_rect_region(art, box, Rect2((ts - cut) * Vector2(0.5, 0.3), cut))
	var n: String = Cards.display_name(data.get("s", ""), data.get("n", ""))
	var paper := Color("d9d2bd")
	for r in [[top, n, 0.092], [Rect2(m, bottom, s.x - 2 * m, bar * 0.9), str(f.get("type", "")).trim_prefix("Token "), 0.072]]:
		over.draw_style_box(UI.box(paper, int(s.x * 0.02)), r[0])
		var fs := maxi(8, int(s.x * r[2]))
		var room: float = r[0].size.x - s.x * 0.05
		var w := UI.bold.get_string_size(r[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if w > room:
			fs = maxi(7, int(fs * room / w))
		over.draw_string(UI.bold, Vector2(m + s.x * 0.025, r[0].position.y + r[0].size.y * 0.5 + fs * 0.34), r[1], HORIZONTAL_ALIGNMENT_LEFT, room, fs, UI.INK)
	if txt != "":
		var y := bottom + bar * 0.9 + m * 0.4
		var tb := Rect2(m, y, s.x - 2 * m, s.y - y - m)
		over.draw_style_box(UI.box(paper.lightened(0.25), int(s.x * 0.02)), tb)
		if s.x > 130:
			var fs := int(s.x * 0.066)
			while fs > 8 and UI.body.get_multiline_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, tb.size.x - s.x * 0.05, fs).y > tb.size.y - fs * 0.6:
				fs -= 1
			over.draw_multiline_string(UI.body, tb.position + Vector2(s.x * 0.025, fs * 1.15), txt, HORIZONTAL_ALIGNMENT_LEFT, tb.size.x - s.x * 0.05, fs, 9, UI.INK)
	if zone != "bf" and str(f.get("p", "")) != "":
		_badge("%s/%s" % [f.p, f.get("t", "")], s, Vector2(1, 1), Color("f3efe2"), UI.INK, s.x * 0.12)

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
