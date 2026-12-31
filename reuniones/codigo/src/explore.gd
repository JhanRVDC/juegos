extends Control
## Visor de mazos: los guardados en el ordenador, Moxfield y Archidekt.

signal closed
signal chosen(kind: String, id: String)

const SRC := ["Guardados", "Moxfield", "Archidekt"]
var src := 0
var bracket := 0
var grid: GridContainer
var sc: ScrollContainer
var msg: Label
var pick: OptionButton
var more: Button
var q: LineEdit
var n := 0
var found: Array = []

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
	var t := UI.label("Explorar mazos", 34, UI.TEXT, UI.display)
	t.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(t)
	h.add_child(UI.button("Volver", func(): closed.emit()))
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 10)
	v.add_child(r)
	pick = OptionButton.new()
	for x in SRC:
		pick.add_item(x)
	pick.item_selected.connect(func(i):
		src = i
		look())
	r.add_child(pick)
	var br := OptionButton.new()
	br.add_item("Cualquier bracket")
	for i in range(1, 6):
		br.add_item("Bracket %d" % i)
	br.item_selected.connect(func(i):
		bracket = i
		look())
	r.add_child(br)
	q = LineEdit.new()
	q.placeholder_text = "Nombre del mazo o del comandante (en inglés)"
	q.size_flags_horizontal = SIZE_EXPAND_FILL
	q.text_submitted.connect(func(_t): look())
	q.text_changed.connect(func(_t): if src == 0: look())
	r.add_child(q)
	r.add_child(UI.button("Buscar", look, true))
	msg = UI.label("", 18, UI.SOFT)
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(msg)
	sc = ScrollContainer.new()
	sc.size_flags_vertical = SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 14)
	sc.add_child(col)
	grid = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	grid.size_flags_horizontal = SIZE_EXPAND_FILL
	col.add_child(grid)
	more = UI.button("Ver más", _more)
	more.visible = false
	col.add_child(more)
	# las fotos se piden al llegar a ellas, no todas de golpe
	var tm := Timer.new()
	tm.wait_time = 0.15
	tm.autostart = true
	tm.timeout.connect(_photos)
	add_child(tm)
	if Pack.load_all().is_empty():
		src = 1
		pick.select(1)
	look()

func look() -> void:
	n += 1
	var me := n
	for c in grid.get_children():
		c.queue_free()
	more.visible = false
	var t := q.text.strip_edges()
	if src == 0:
		_show(Pack.find(t, bracket), "%d mazos de Archidekt guardados en tu ordenador. Copia del %s." % [Pack.load_all().get("decks", []).size(), Pack.day()])
		return
	msg.text = "Buscando..."
	var l: Array = []
	var r: Dictionary
	if src == 1:
		r = await Cards._web(Cards.moxfield + "/v2/decks/search?pageNumber=1&pageSize=60&sortType=%s&sortDirection=Descending&fmt=commander%s" % ["views" if t == "" else "updated", "" if t == "" else "&filter=" + t.uri_encode()])
		if r.get("json") is Dictionary:
			for d in r.json.get("data", []):
				var u = d.get("createdByUser")
				var mc := str(d.get("mainCardId", ""))
				l.append({"k": "moxfield", "id": str(d.publicId), "n": str(d.name), "by": str(u.get("userName", "")) if u is Dictionary else "", "v": int(d.get("viewCount", 0)), "ci": d.get("colorIdentity", d.get("colors", [])), "b": int(d.get("bracket", 0)) if d.get("bracket") != null else 0, "url": "https://assets.moxfield.net/cards/card-%s-art_crop.webp" % mc if mc.length() > 2 and mc != "<null>" else ""})
	else:
		for by in (["name", "commanderName"] if t != "" else [""]):
			r = await Cards._web("https://archidekt.com/api/decks/v3/?deckFormat=3&orderBy=-viewCount" + ("&edhBracket=%d" % bracket if bracket > 0 else "") + ("&%s=%s" % [by, t.uri_encode()] if by != "" else ""))
			if r.get("json") is Dictionary:
				for d in r.json.get("results", []):
					if int(d.size) >= 60 and not l.any(func(x): return x.id == str(int(d.id))):
						var cl: Dictionary = d.colors if d.get("colors") is Dictionary else {}
						var ft := Combat.rx("([0-9a-f]{8}-[0-9a-f-]{27})_art_crop").search(str(d.get("featured", "")))
						l.append({"k": "archidekt", "id": str(int(d.id)), "n": str(d.name), "by": str(d.owner.username) if d.get("owner") is Dictionary else "", "v": int(d.viewCount), "ci": ["W", "U", "B", "R", "G"].filter(func(c): return int(cl.get(c, 0)) > 0), "b": int(d.edhBracket) if d.get("edhBracket") != null else 0, "art": ft.get_string(1) if ft else ""})
	if me != n or not is_instance_valid(grid):
		return
	if not r.get("json") is Dictionary:
		# el sitio no va: se enseñan los guardados
		var site: String = SRC[src]
		src = 0
		pick.select(0)
		_show(Pack.find(t, bracket), "%s no responde ahora. Estos son los mazos guardados en tu ordenador (copia del %s)." % [site, Pack.day()])
		return
	if bracket > 0 and src == 1:
		l = l.filter(func(d): return int(d.b) == bracket)
	_show(l, "Pulsa un mazo para verlo entero y guardarlo.")

func _show(l: Array, text: String) -> void:
	found = l
	msg.text = text if l.size() > 0 else "No hay mazos con ese nombre."
	_more()

func _more() -> void:
	var at := grid.get_children().filter(func(c): return not c.is_queued_for_deletion()).size()
	for d in found.slice(at, at + 60):
		grid.add_child(_tile(d))
	more.visible = found.size() > at + 60

const PHOTO := 132.0

func _tile(d: Dictionary) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(200, 96)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.clip_contents = true
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.pressed.connect(func(): chosen.emit(d.k, d.id))
	var ph := TextureRect.new()
	ph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	ph.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ph.mouse_filter = MOUSE_FILTER_IGNORE
	ph.position = Vector2(3, 3)
	ph.size = Vector2(PHOTO, 90)
	ph.set_meta("d", d)
	ph.add_to_group("foto_mazo")
	b.add_child(ph)
	var y := 8
	var line := "Bracket %d, %s" % [d.b, d.by] if d.b > 0 else str(d.by)
	for x in [[d.n, 20, UI.TEXT, UI.bold], [d.get("cmd", ""), 16, UI.LIGHT, UI.body], [line, 15, UI.SOFT, UI.body]]:
		if str(x[0]) == "":
			continue
		var a := UI.label(x[0], x[1], x[2], x[3])
		a.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		a.anchor_right = 1
		a.offset_left = PHOTO + 16
		a.offset_right = -12 if y > 8 else -20 - 25 * d.ci.size()
		a.offset_top = y
		a.offset_bottom = y + 26
		a.clip_text = true
		a.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.add_child(a)
		y += 28
	var t := Tile.new()
	t.cols = UI.ci_syms(d.ci)
	t.home = true
	t.set_anchors_preset(PRESET_FULL_RECT)
	b.add_child(t)
	return b

func _photos() -> void:
	var win := sc.get_global_rect().grow(160)
	for p in get_tree().get_nodes_in_group("foto_mazo"):
		if p.texture == null and win.intersects(p.get_global_rect()):
			var d: Dictionary = p.get_meta("d")
			if d.get("art", "") != "":
				p.texture = Cards.art_of(d.art)
			elif d.get("url", "") != "":
				p.texture = Cards.web_image(d.url, "tok")
