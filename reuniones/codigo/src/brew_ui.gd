extends Control
## Crear un mazo: comandante, forma de jugarlo y cartas, solo o a mano.

signal closed(deck: Dictionary)

const TYPES := [["Creature", "Criaturas"], ["Planeswalker", "Planeswalkers"], ["Artifact", "Artefactos"], ["Enchantment", "Encantamientos"], ["Instant", "Instantáneos"], ["Sorcery", "Conjuros"], ["Land", "Tierras"], ["", "Otras"]]

var body: Control
var deck := {}
var info := {"styles": [], "decks": []}
var style := ""
var bracket := 3
var sort := 0             # 0 a mano, 1 maná, 2 nombre
var list_box: VBoxContainer
var results: GridContainer
var foot: Label
var level_label: Label
var gauge: LevelView
var say: Label
var big: CardView
var ask_n := 0
var busy := false

class Row extends Button:
	var ui
	var data := {}
	var group := ""
	func _get_drag_data(_p):
		if data.is_empty():
			return null
		var l := UI.label(Cards.display_name(data.id, data.n), 18, UI.INK, UI.bold)
		l.add_theme_stylebox_override("normal", UI.box(UI.LIGHT, 5, 10))
		set_drag_preview(l)
		return {"brew": data, "new": not ui.deck.cards.has(data)}
	func _can_drop_data(_p, d) -> bool:
		return group != "" and d is Dictionary and d.has("brew")
	func _drop_data(p, d) -> void:
		ui.drop(d, group, data, p.y > size.y / 2)

class Dead extends Button:
	var ui
	var data := {}
	func _get_drag_data(_p):
		var l := UI.label(Cards.display_name(data.id, data.n), 18, UI.INK, UI.bold)
		l.add_theme_stylebox_override("normal", UI.box(UI.LIGHT, 5, 10))
		set_drag_preview(l)
		return {"brew": data, "new": true}

func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	if deck.is_empty():
		pick_commander()
	else:
		for c in deck.cards:
			if c.cmd:
				bracket = Level.measure(deck).b
		edit()

func _page(title: String) -> VBoxContainer:
	if body:
		body.queue_free()
	var m := MarginContainer.new()
	for k in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + k, 30)
	m.set_anchors_preset(PRESET_FULL_RECT)
	add_child(m)
	body = m
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	m.add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	var l := UI.label(title, 34, UI.TEXT, UI.display)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(l)
	v.set_meta("head", h)
	return v

func _cards_grid(v: Node, cols: int) -> GridContainer:
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = SIZE_EXPAND_FILL
	sc.size_flags_horizontal = SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	sc.add_child(g)
	return g

func _card_btn(k: Dictionary, w: float) -> Dead:
	var b := Dead.new()
	b.ui = self
	b.data = {"id": k.id, "n": k.n, "q": 1, "cmd": false}
	b.flat = true
	b.custom_minimum_size = Vector2(w, w * CardView.RATIO)
	var cv := CardView.new()
	cv.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(cv)
	cv.setup({"s": k.id, "n": k.n}, "", "deck")
	cv.place(Vector2.ZERO, b.custom_minimum_size, 0, false)
	b.tooltip_text = Cards.display_name(k.id, k.n)
	return b

# ---------------------------------------------------------------- comandante

func pick_commander() -> void:
	var v := _page("¿Con qué comandante?")
	v.get_meta("head").add_child(UI.button("Volver", func(): closed.emit({})))
	var q := LineEdit.new()
	q.placeholder_text = "Busca un comandante por nombre o por lo que hace"
	q.custom_minimum_size.y = 46
	v.add_child(q)
	var msg := UI.label("", 17, UI.SOFT)
	v.add_child(msg)
	var g := _cards_grid(v, 8)
	var go := func(t: String):
		ask_n += 1
		var me := ask_n
		await get_tree().create_timer(0.35).timeout
		if me != ask_n:
			return
		msg.text = "Buscando..."
		var l := await search("is:commander", t, ["W", "U", "B", "R", "G"], 0)
		if me != ask_n or not is_instance_valid(g):
			return
		msg.text = "" if l.size() > 0 else "Ningún comandante con eso."
		for c in g.get_children():
			c.queue_free()
		for k in l:
			if Cards.can_command(k.id):
				var b := _card_btn(k, maxf(120, (size.x - 150) / 8.0))
				b.pressed.connect(func(): setup(k))
				g.add_child(b)
	q.text_changed.connect(go)
	go.call("")
	q.grab_focus.call_deferred()

## Cartas que encajan. Sin internet busca en las guardadas.
func search(base: String, t: String, ci: Array, page: int) -> Array:
	t = t.strip_edges()
	var id := "id<=" + ("".join(ci).to_lower() if ci.size() > 0 else "c")
	var free := ""
	if t != "":
		var w := t.replace("\"", "")
		free = t if t.contains(":") else "(name:\"%s\" or o:\"%s\" or t:\"%s\" or fo:\"%s\")" % [w, w, w, w]
	var r := await Cards.api("/cards/search?unique=cards&order=edhrec&page=%d&include_multilingual=true&q=%s" % [page + 1, ("%s %s %s legal:commander" % [base, free, id]).uri_encode()])
	if not r.has("data") and not r.has("status"):
		var out: Array = []
		var low := t.to_lower()
		for k in Cards.db.values():
			if Brew.fits(k, ci) and (base != "is:commander" or Cards.can_command(k.id)) and (low == "" or (k.n + " " + k.pn + " " + k.type + " " + str(k.faces[0].text) + str(k.faces[0].get("or", ""))).to_lower().contains(low)):
				out.append(k)
		return out.slice(page * 60, page * 60 + 60)
	var o: Array = []
	var seen := {}
	for c in r.get("data", []).slice(0, 90):
		if not seen.has(c.name):
			seen[c.name] = true
			o.append(Cards.add(c))
	return o

func setup(k: Dictionary) -> void:
	ask_n += 1
	var v := _page(Cards.display_name(k.id, k.n))
	v.get_meta("head").add_child(UI.button("Otro comandante", pick_commander))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 40)
	h.size_flags_vertical = SIZE_EXPAND_FILL
	v.add_child(h)
	var o := Control.new()
	var ch := minf(size.y - 160, 660)
	o.custom_minimum_size = Vector2(ch / CardView.RATIO, ch)
	h.add_child(o)
	var cv := CardView.new()
	o.add_child(cv)
	cv.setup({"s": k.id, "n": k.n}, "", "deck")
	cv.place(Vector2.ZERO, o.custom_minimum_size, 0, false)
	var r := VBoxContainer.new()
	r.add_theme_constant_override("separation", 14)
	r.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(r)
	r.add_child(UI.label("¿Cómo quieres jugarlo?", 27, UI.TEXT, UI.display))
	var wait := UI.label("Mirando cómo lo juega la gente...", 17, UI.SOFT)
	r.add_child(wait)
	var fl := HFlowContainer.new()
	fl.add_theme_constant_override("h_separation", 10)
	fl.add_theme_constant_override("v_separation", 10)
	r.add_child(fl)
	r.add_child(UI.label("¿En qué bracket?", 27, UI.TEXT, UI.display))
	var bo := OptionButton.new()
	for i in range(1, 6):
		bo.add_item("%d, %s" % [i, Level.NAMES[i]])
	bo.select(bracket - 1)
	bo.item_selected.connect(func(i): bracket = i + 1)
	bo.custom_minimum_size.x = 320
	bo.size_flags_horizontal = SIZE_SHRINK_BEGIN
	r.add_child(bo)
	var gap := Control.new()
	gap.custom_minimum_size.y = 12
	r.add_child(gap)
	var msg := UI.label("", 18, UI.LIGHT)
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var auto := UI.button("Crear el mazo automáticamente", func(): pass, true)
	auto.custom_minimum_size = Vector2(420, 54)
	auto.size_flags_horizontal = SIZE_SHRINK_BEGIN
	r.add_child(auto)
	var hand := UI.button("Elegir yo las cartas", func():
		deck = {"name": Cards.display_name(k.id, k.n), "by": "", "src": "", "cards": [{"id": k.id, "n": k.n, "q": 1, "cmd": true}], "missing": [], "new": true}
		edit())
	hand.custom_minimum_size = Vector2(420, 46)
	hand.size_flags_horizontal = SIZE_SHRINK_BEGIN
	r.add_child(hand)
	r.add_child(msg)
	auto.pressed.connect(func():
		auto.disabled = true
		hand.disabled = true
		var c := {"id": k.id, "n": k.n, "q": 1, "cmd": true}
		var res := await Brew.build([c], style, bracket, info, [], func(t): if is_instance_valid(msg): msg.text = t)
		if not is_instance_valid(msg):
			return
		auto.disabled = false
		hand.disabled = false
		if res.has("error"):
			msg.text = res.error
			return
		await _own_language(res.cards, msg)
		deck = {"name": (Cards.display_name(k.id, k.n) + (", " + Brew.style_name(style) if style != "" else "")).left(60), "by": "", "src": "", "cards": res.cards, "missing": [], "new": true}
		# un 1 y un 2 llevan las mismas prohibiciones: manda lo que has elegido
		if bracket == 1 and Level.measure(deck).b == 2:
			deck["bracket"] = 1
		edit())
	style = ""
	info = await Brew.styles(k)
	if not is_instance_valid(wait):
		return
	wait.text = "Lo que más se ve en %d mazos públicos con este comandante. Elige uno, o ninguno para que haya de todo." % info.decks.size() if info.decks.size() > 0 else "Sin datos de otros jugadores: estas opciones salen de lo que dice la carta."
	wait.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var all: Array = []
	for s in info.styles:
		var b := UI.button(tr(Brew.style_name(s.tag)) + ("  %d" % s.n if s.n > 0 else ""), func(): pass)
		b.custom_minimum_size.y = 44
		all.append([b, s.tag])
		b.pressed.connect(func():
			style = "" if style == s.tag else s.tag
			for x in all:
				for q in ["normal", "hover"]:
					x[0].add_theme_stylebox_override(q, UI.key(UI.LIGHT if x[1] == style else UI.RAISED))
				for q in ["font_color", "font_hover_color", "font_focus_color"]:
					x[0].add_theme_color_override(q, UI.INK if x[1] == style else UI.TEXT))
		fl.add_child(b)

func _own_language(cards: Array, msg: Label) -> void:
	if Game.profile.get("cards", "es") == "en":
		return
	msg.text = "Buscando las cartas en tu idioma..."
	var rows: Array = cards.map(func(c): return {"card": Cards.db[c.id], "c": c})
	await Cards.to_language(rows, Game.profile.get("cards", "es"))
	for r in rows:
		r.c.id = r.card.id

# ---------------------------------------------------------------- cartas

func edit() -> void:
	var v := _page(deck.name)
	var hd: HBoxContainer = v.get_meta("head")
	hd.add_child(UI.button("Cambiar el nombre", func(): UI.ask_text(self, "Nombre del mazo", deck.name, "Guardar", func(t):
		if t.strip_edges() != "":
			deck["old"] = deck.get("old", "" if deck.get("new", false) else deck.name)
			deck.name = t.strip_edges().left(60)
			edit())))
	hd.add_child(UI.button("Guardar mazo", _save, true))
	hd.add_child(UI.button("Salir", func(): closed.emit({})))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	h.size_flags_vertical = SIZE_EXPAND_FILL
	v.add_child(h)
	# buscar
	var l := VBoxContainer.new()
	l.add_theme_constant_override("separation", 10)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	l.size_flags_stretch_ratio = 1.25
	h.add_child(l)
	var sr := HBoxContainer.new()
	sr.add_theme_constant_override("separation", 8)
	l.add_child(sr)
	var q := LineEdit.new()
	q.placeholder_text = "Busca cartas por nombre, tipo o texto"
	q.size_flags_horizontal = SIZE_EXPAND_FILL
	sr.add_child(q)
	var ty := OptionButton.new()
	for t in ["Todas", "Criaturas", "Artefactos", "Encantamientos", "Instantáneos", "Conjuros", "Planeswalkers", "Tierras", "De maná", "Que roban", "Que quitan", "Que barren la mesa"]:
		ty.add_item(t)
	sr.add_child(ty)
	results = _cards_grid(l, 5)
	var more := UI.button("Ver más", func(): pass)
	l.add_child(more)
	var pg := [0]
	var run := func(page: int):
		ask_n += 1
		var me := ask_n
		await get_tree().create_timer(0.3).timeout
		if me != ask_n or not is_instance_valid(q):
			return
		pg[0] = page
		var base: String = ["-t:basic", "t:creature", "t:artifact", "t:enchantment", "t:instant", "t:sorcery", "t:planeswalker", "t:land", "otag:ramp", "otag:draw", "otag:removal", "otag:sweeper"][ty.selected]
		if q.text == "" and ty.selected == 0 and style != "" and Brew.STYLES[style][1] != "":
			base = Brew.STYLES[style][1]
		var found := await search(base, q.text, colors(), page)
		if me != ask_n or not is_instance_valid(results):
			return
		if page == 0:
			for c in results.get_children():
				c.queue_free()
		more.visible = found.size() >= 50
		var w := maxf(110, (size.x * 0.52 - 90) / 5.0)
		for k in found:
			var b := _card_btn(k, w)
			b.pressed.connect(func(): add(b.data))
			b.mouse_entered.connect(func(): _show(k.id, k.n))
			results.add_child(b)
		_marks()
	q.text_changed.connect(func(_t): run.call(0))
	ty.item_selected.connect(func(_i): run.call(0))
	more.pressed.connect(func(): run.call(pg[0] + 1))
	# carta en grande y cuentas
	var m := VBoxContainer.new()
	m.add_theme_constant_override("separation", 10)
	m.custom_minimum_size.x = 250
	h.add_child(m)
	var o := Control.new()
	o.custom_minimum_size = Vector2(250, 250 * CardView.RATIO)
	m.add_child(o)
	big = CardView.new()
	big.mouse_filter = MOUSE_FILTER_IGNORE
	o.add_child(big)
	big.place(Vector2.ZERO, o.custom_minimum_size, 0, false)
	foot = UI.label("", 24, UI.TEXT, UI.display)
	m.add_child(foot)
	gauge = LevelView.new(true)
	m.add_child(gauge)
	level_label = UI.label("", 15, UI.SOFT)
	level_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	level_label.size_flags_vertical = SIZE_EXPAND_FILL
	level_label.clip_text = true
	m.add_child(level_label)
	say = UI.label("", 16, UI.LIGHT)
	say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	m.add_child(say)
	m.add_child(UI.button("Completar hasta 100", _fill))
	m.add_child(UI.button("Poner tierras básicas", func():
		await Brew._basic_cards(deck.cards, colors())
		refresh()))
	# el mazo
	var d := VBoxContainer.new()
	d.add_theme_constant_override("separation", 8)
	d.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(d)
	var dh := HBoxContainer.new()
	dh.add_theme_constant_override("separation", 8)
	d.add_child(dh)
	var so := OptionButton.new()
	for t in ["Ordenadas a mano", "Por maná", "Por nombre"]:
		so.add_item(t)
	so.select(sort)
	so.size_flags_horizontal = SIZE_EXPAND_FILL
	so.item_selected.connect(func(i):
		sort = i
		refresh())
	dh.add_child(so)
	dh.add_child(UI.button("Grupo nuevo", func(): UI.ask_text(self, "Nombre del grupo", "", "Crear grupo", func(t):
		t = t.strip_edges().left(30)
		if t != "" and not groups().has(t):
			deck["groups"] = deck.get("groups", []) + [t]
			refresh())))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	d.add_child(sc)
	list_box = VBoxContainer.new()
	list_box.add_theme_constant_override("separation", 2)
	list_box.size_flags_horizontal = SIZE_EXPAND_FILL
	sc.add_child(list_box)
	refresh()
	for c in deck.cards:
		if c.cmd:
			_show(c.id, c.n)
	run.call(0)

func colors() -> Array:
	var ci: Array = []
	for c in deck.cards:
		if c.cmd:
			for x in Cards.db[c.id].ci:
				if not ci.has(x):
					ci.append(x)
	return ci

func _show(id: String, n: String) -> void:
	if is_instance_valid(big):
		big.setup({"s": id, "n": n}, "", "deck")

func type_group(c: Dictionary) -> String:
	if c.cmd:
		return "Comandante"
	var t: String = str(Cards.db.get(c.id, {}).get("type", "")).split("//")[0]
	if t.contains("Land"):
		return "Tierras"
	for k in TYPES:
		if t.contains(k[0]):
			return k[1]
	return "Otras"

func groups() -> Array:
	return ["Comandante"] + deck.get("groups", []) + TYPES.map(func(t): return t[1])

func group_of(c: Dictionary) -> String:
	var g: String = c.get("g", "")
	return g if g != "" and not c.cmd and deck.get("groups", []).has(g) else type_group(c)

func refresh() -> void:
	if not is_instance_valid(list_box):
		return
	for c in list_box.get_children():
		c.queue_free()
	var by := {}
	for c in deck.cards:
		var g := group_of(c)
		if not by.has(g):
			by[g] = []
		by[g].append(c)
	for g in groups():
		var l: Array = by.get(g, [])
		var own: bool = deck.get("groups", []).has(g)
		if l.is_empty() and not own:
			continue
		if sort == 1:
			l.sort_custom(func(a, b): return [Cards.db[a.id].cmc, a.n] < [Cards.db[b.id].cmc, b.n])
		elif sort == 2:
			l.sort_custom(func(a, b): return Cards.display_name(a.id, a.n).naturalnocasecmp_to(Cards.display_name(b.id, b.n)) < 0)
		var hr := Row.new()
		hr.ui = self
		hr.group = g
		hr.text = "%s (%d)" % [tr(g), Brew._count(l)]
		hr.alignment = HORIZONTAL_ALIGNMENT_LEFT
		hr.add_theme_font_override("font", UI.bold)
		for s in ["normal", "hover", "pressed"]:
			hr.add_theme_stylebox_override(s, UI.box(Color(UI.DEEP, 0.75), 5, 10))
		for s in ["font_color", "font_hover_color"]:
			hr.add_theme_color_override(s, UI.LIGHT)
		if own:
			hr.tooltip_text = "Arrastra cartas aquí. Pulsa para cambiar o borrar el grupo."
			hr.pressed.connect(func(): UI.menu(self, [["Cambiar el nombre", func(): UI.ask_text(self, "Nombre del grupo", g, "Guardar", func(t): _rename_group(g, t.strip_edges().left(30)))],
				["Subir", func(): _move_group(g, -1)], ["Bajar", func(): _move_group(g, 1)], ["Borrar el grupo", func(): _rename_group(g, "")]], get_global_mouse_position()))
		list_box.add_child(hr)
		for c in l:
			list_box.add_child(_row(c, g))
	var n := Brew._count(deck.cards)
	foot.text = "%d de 100" % n
	foot.add_theme_color_override("font_color", UI.TEXT if n <= 100 else UI.DANGER)
	var m := Level.measure(deck)
	gauge.show_level(m)
	level_label.text = Level.title(m.b) + "\n" + "\n".join(m.why.map(func(t): return tr(t))) + "\n" + Level.stats_line(m)
	_marks()

func _row(c: Dictionary, g: String) -> Row:
	var k: Dictionary = Cards.db.get(c.id, {})
	var b := Row.new()
	b.ui = self
	b.data = c
	b.group = g
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.text = ("%d  " % c.q if c.q > 1 else "") + Cards.display_name(c.id, c.n)
	b.add_theme_font_size_override("font_size", 16)
	for s in ["normal", "hover", "pressed"]:
		var bx := UI.box(Color(UI.PANEL, 0.8) if s == "normal" else UI.RAISED, 4, 10)
		bx.border_width_left = 5
		bx.border_color = UI.ci_colors(k.get("ci", []))[0] if k.get("ci", []).size() < 2 else UI.LIGHT
		bx.content_margin_top = 3
		bx.content_margin_bottom = 3
		b.add_theme_stylebox_override(s, bx)
	var cost := ManaCost.new()
	cost.syms = ManaCost.split_cost(str(k.get("mana", "")))
	cost.set_anchors_preset(PRESET_RIGHT_WIDE)
	cost.offset_left = -150
	cost.offset_right = -8
	cost.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(cost)
	b.mouse_entered.connect(func(): _show(c.id, c.n))
	b.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
			_menu(c))
	b.pressed.connect(func(): _menu(c))
	return b

func _menu(c: Dictionary) -> void:
	var it: Array = [["Quitar", func(): remove(c)], ["Una copia más", func():
		c.q += 1
		refresh()]]
	if c.q > 1:
		it.append(["Una copia menos", func():
			c.q -= 1
			refresh()])
	if not c.cmd:
		var to: Array = []
		for g in deck.get("groups", []):
			to.append([g, func(): _to_group(c, g)])
		to.append(["Por su tipo", func(): _to_group(c, "")])
		it.append(["Mover a", to])
	if Cards.can_command(c.id):
		it.append(["Que no sea comandante" if c.cmd else "Que sea comandante", func():
			c.cmd = not c.cmd
			refresh()])
	UI.menu(self, it, get_global_mouse_position())

func _to_group(c: Dictionary, g: String) -> void:
	c["g"] = g
	refresh()

func _rename_group(g: String, t: String) -> void:
	var l: Array = deck.get("groups", [])
	if t == "":
		l.erase(g)
	elif not l.has(t):
		l[l.find(g)] = t
	for c in deck.cards:
		if c.get("g", "") == g:
			c["g"] = t
	refresh()

func _move_group(g: String, d: int) -> void:
	var l: Array = deck.groups
	var i := l.find(g)
	l.remove_at(i)
	l.insert(clampi(i + d, 0, l.size()), g)
	refresh()

func find_same(n: String) -> Dictionary:
	for c in deck.cards:
		if c.n == n:
			return c
	return {}

func add(d: Dictionary, g := "") -> void:
	var old := find_same(d.n)
	if not old.is_empty():
		if Cards.db[d.id].type.contains("Basic") or str(Cards.db[d.id].faces[0].text).contains("any number of cards"):
			old.q += 1
		else:
			remove(old)
			return
	else:
		var c := {"id": d.id, "n": d.n, "q": 1, "cmd": false}
		if g != "":
			c["g"] = g
		deck.cards.append(c)
	refresh()

func remove(c: Dictionary) -> void:
	deck.cards.erase(c)
	refresh()

## Soltar una carta en un grupo, delante o detrás de otra.
func drop(d: Dictionary, g: String, on: Dictionary, after: bool) -> void:
	var c: Dictionary = d.brew
	if d.new:
		var old := find_same(c.n)
		c = {"id": c.id, "n": c.n, "q": 1, "cmd": false} if old.is_empty() else old
	if g != "Comandante" and not c.cmd:
		c["g"] = g if deck.get("groups", []).has(g) else ""
	if not on.is_empty() and on != c:
		sort = 0
		deck.cards.erase(c)
		var i: int = deck.cards.find(on)
		deck.cards.insert(i + (1 if after else 0), c)
	elif not deck.cards.has(c):
		deck.cards.append(c)
	refresh()

func _marks() -> void:
	if not is_instance_valid(results):
		return
	var has := {}
	for c in deck.cards:
		has[c.n] = true
	for b in results.get_children():
		if b is Dead:
			b.modulate = Color(0.5, 0.5, 0.5) if has.has(b.data.n) else Color.WHITE

func _fill() -> void:
	var cmds: Array = deck.cards.filter(func(c): return c.cmd)
	if busy or cmds.is_empty():
		say.text = "Elige antes un comandante."
		return
	busy = true
	if info.decks.is_empty():
		info = await Brew.styles(Cards.db[cmds[0].id])
	var base: Array = deck.cards.filter(func(c): return not c.cmd)
	var res := await Brew.build(cmds, style, bracket, info, base, func(t): if is_instance_valid(say): say.text = t)
	busy = false
	if not is_instance_valid(say):
		return
	if res.has("error"):
		say.text = res.error
		return
	var fresh: Array = res.cards.filter(func(c): return not base.has(c) and not c.cmd)
	await _own_language(fresh, say)
	if is_instance_valid(say):
		say.text = ""
		deck.cards = res.cards
		refresh()

func _save() -> void:
	if deck.get("old", "") != "" and deck.old != deck.name:
		DirAccess.remove_absolute(Cards.deck_path(deck.old))
	deck.erase("old")
	closed.emit(deck)
