class_name ManaView
extends Control
## Contadores de maná flotante: clic suma, clic derecho resta.

const CELLS := ["W", "U", "B", "R", "G", "C", "any"]
var over := -1

func _ready() -> void:
	focus_mode = FOCUS_NONE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	Cards.symbol_ready.connect(queue_redraw)
	mouse_exited.connect(func():
		over = -1
		queue_redraw())

func _cell(i: int) -> Rect2:
	var h := (size.y - 22) / 4.0
	return Rect2((i % 2) * size.x / 2, int(i / 2) * h, size.x / 2, h)

func _draw() -> void:
	draw_style_box(UI.box(Color(UI.DEEP, 0.75), 4, 0, 1, Color(UI.LINE, 0.6)), Rect2(Vector2.ZERO, size))
	var p: Dictionary = Game.me.get("pool", {})
	for i in 8:
		var r := _cell(i)
		if over == i:
			draw_style_box(UI.box(UI.RAISED, 3), r.grow(-2))
		if i == 7:
			var n := Purse.total(p)
			draw_string(UI.bold, Vector2(r.position.x, r.get_center().y + 5), Lang.x("Vaciar"), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, UI.TEXT if n > 0 else Color(UI.SOFT, 0.4))
			continue
		var n := count(p, CELLS[i])
		var a := 1.0 if n > 0 else 0.38
		var rad := minf(r.size.y * 0.36, 12.5)
		var at := Vector2(r.position.x + 6 + rad, r.get_center().y)
		draw_set_transform(Vector2.ZERO)
		if CELLS[i] == "any":
			any_pip(self, at, rad, a)
		else:
			var t := Cards.symbol(CELLS[i])
			if t:
				draw_texture_rect(t, Rect2(at - Vector2(rad, rad), Vector2(rad, rad) * 2), false, Color(1, 1, 1, a))
			else:
				draw_circle(at, rad, Color(UI.MANA.get(CELLS[i], UI.MANA[""]), a), true, -1, true)
		draw_string(UI.bold, Vector2(at.x + rad, at.y + 6), str(n), HORIZONTAL_ALIGNMENT_CENTER, r.end.x - at.x - rad, 18, UI.TEXT if n > 0 else Color(UI.SOFT, 0.45))
	var miss := lacking(Game.me)
	var tx := Lang.x("Falta pagar %d" % miss) if miss > 0 else Lang.x("Maná flotante")
	var fs := 14
	while fs > 9 and UI.bold.get_string_size(tx, 0, -1, fs).x > size.x - 6:
		fs -= 1
	draw_string(UI.bold, Vector2(3, size.y - 7), tx, HORIZONTAL_ALIGNMENT_CENTER, size.x - 6, fs, UI.DANGER.lightened(0.25) if miss > 0 else UI.SOFT)

static func count(p: Dictionary, k: String) -> int:
	if k != "any":
		return int(p.get(k, 0))
	var n := 0
	for q in p:
		if q.length() > 1:
			n += int(p[q])
	return n

static func lacking(s: Dictionary) -> int:
	return s.get("owe", []).reduce(func(a, d): return a + int(d.miss), 0)

## Maná de varios colores: un círculo con los cinco.
static func any_pip(on: CanvasItem, at: Vector2, r: float, a := 1.0) -> void:
	on.draw_circle(at + Vector2(0, r * 0.1), r * 1.12, Color(0, 0, 0, 0.7 * a), true, -1, true)
	var i := 0
	for c in ["W", "U", "B", "R", "G"]:
		var pts := PackedVector2Array([at])
		for k in 9:
			pts.append(at + Vector2.from_angle(-PI / 2 + TAU * (i + k / 8.0) / 5.0) * r)
		on.draw_colored_polygon(pts, Color(UI.MANA[c], a))
		i += 1

func _at(p: Vector2) -> int:
	for i in 8:
		if _cell(i).has_point(p):
			return i
	return 8

func _get_tooltip(p: Vector2) -> String:
	var i := _at(p)
	if i == 8:
		return Lang.x("Lo que giras se suma y lo que lanzas se paga solo")
	return Lang.x("Quita todo el maná flotante") if i == 7 else Lang.x("Maná de cualquiera de sus colores. Clic suma, clic derecho resta" if i == 6 else "Clic suma, clic derecho resta")

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var o := _at(e.position)
		if o != over:
			over = o
			queue_redraw()
	elif e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		accept_event()
		var i := _at(e.position)
		if i == 8:
			var l: Array = Purse.owed().map(func(d): return ["He pagado %s de otra forma" % Cards.display_name(d.s, d.n), func(): Purse.settle(d.id)])
			if l.size() > 0:
				UI.menu(self, l, get_global_mouse_position())
		elif i == 7:
			Purse.empty()
		else:
			Purse.add(Purse.ANY if CELLS[i] == "any" else CELLS[i], 1 if e.button_index == MOUSE_BUTTON_LEFT else -1)
