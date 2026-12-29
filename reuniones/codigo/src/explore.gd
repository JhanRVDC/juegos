extends Control
## Visor de mazos: buscar en Moxfield y Archidekt sin salir del juego.

signal closed
signal chosen(kind: String, id: String)

var src := 0
var grid: GridContainer
var msg: Label
var q: LineEdit
var n := 0

func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	var m := MarginContainer.new()
	for k in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + k, 40)
	m.set_anchors_preset(PRESET_FULL_RECT)
	add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	m.add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	var t := UI.label("Ver mazos", 34, UI.TEXT, UI.display)
	t.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(t)
	h.add_child(UI.button("Volver", func(): closed.emit()))
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 10)
	v.add_child(r)
	var o := OptionButton.new()
	for x in ["Moxfield", "Archidekt"]:
		o.add_item(x)
	o.item_selected.connect(func(i):
		src = i
		look())
	r.add_child(o)
	q = LineEdit.new()
	q.placeholder_text = "Nombre del mazo o del comandante (en inglés)"
	q.size_flags_horizontal = SIZE_EXPAND_FILL
	q.text_submitted.connect(func(_t): look())
	r.add_child(q)
	r.add_child(UI.button("Buscar", look, true))
	msg = UI.label("", 18, UI.SOFT)
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(msg)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	grid = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	grid.size_flags_horizontal = SIZE_EXPAND_FILL
	sc.add_child(grid)
	look()

func look() -> void:
	n += 1
	var me := n
	for c in grid.get_children():
		c.queue_free()
	msg.text = "Buscando..."
	var t := q.text.strip_edges()
	var l: Array = []
	var r: Dictionary
	if src == 0:
		r = await Cards._web(Cards.moxfield + "/v2/decks/search?pageNumber=1&pageSize=60&sortType=%s&sortDirection=Descending&fmt=commander%s" % ["views" if t == "" else "updated", "" if t == "" else "&filter=" + t.uri_encode()])
		if r.get("json") is Dictionary:
			for d in r.json.get("data", []):
				var u = d.get("createdByUser")
				l.append({"k": "moxfield", "id": str(d.publicId), "n": str(d.name), "by": str(u.get("userName", "")) if u is Dictionary else "", "v": int(d.get("viewCount", 0)), "ci": d.get("colorIdentity", d.get("colors", [])), "b": int(d.get("bracket", 0)) if d.get("bracket") != null else 0})
	else:
		for by in (["name", "commanderName"] if t != "" else [""]):
			r = await Cards._web("https://archidekt.com/api/decks/v3/?deckFormat=3&orderBy=-viewCount" + ("&%s=%s" % [by, t.uri_encode()] if by != "" else ""))
			if r.get("json") is Dictionary:
				for d in r.json.get("results", []):
					if int(d.size) >= 60 and not l.any(func(x): return x.id == str(int(d.id))):
						var cl: Dictionary = d.colors if d.get("colors") is Dictionary else {}
						l.append({"k": "archidekt", "id": str(int(d.id)), "n": str(d.name), "by": str(d.owner.username) if d.get("owner") is Dictionary else "", "v": int(d.viewCount), "ci": ["W", "U", "B", "R", "G"].filter(func(c): return int(cl.get(c, 0)) > 0), "b": int(d.edhBracket) if d.get("edhBracket") != null else 0})
	if me != n or not is_instance_valid(grid):
		return
	if not r.get("json") is Dictionary:
		msg.text = Cards._web_error(r, ["Moxfield", "Archidekt"][src]) if int(r.code) == 0 else "%s no ha dejado buscar (error %d). Prueba con el otro sitio." % [["Moxfield", "Archidekt"][src], int(r.code)]
		return
	msg.text = "Pulsa un mazo para verlo entero y guardarlo." if l.size() > 0 else "No hay mazos con ese nombre."
	for d in l.slice(0, 90):
		grid.add_child(_tile(d))

func _tile(d: Dictionary) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(200, 84)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.clip_contents = true
	b.pressed.connect(func(): chosen.emit(d.k, d.id))
	var y := 10
	for x in [[d.n, 20, UI.TEXT, UI.bold], ["%s, %d visitas%s" % [d.by, d.v, ", bracket %d" % d.b if d.b > 0 else ""], 16, UI.SOFT, UI.body]]:
		var a := UI.label(x[0], x[1], x[2], x[3])
		a.anchor_right = 1
		a.offset_left = 16
		a.offset_right = -110 if y == 10 else -16
		a.offset_top = y
		a.offset_bottom = y + 28
		a.clip_text = true
		a.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.add_child(a)
		y += 32
	var t := Tile.new()
	t.cols = UI.ci_syms(d.ci)
	t.home = true
	t.set_anchors_preset(PRESET_FULL_RECT)
	b.add_child(t)
	return b
