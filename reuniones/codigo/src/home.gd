extends Control
## Portada: secciones arriba y mosaico de casillas grandes con el arte de tus mazos.

const TABS := ["Jugar", "Mazos", "Tu mesa", "Ajustes", "Ayuda", "Betas"]
static var tab := 0
var main: Control
var arts: Array = []      # ilustraciones de los comandantes, la del último mazo primero
var tabs: Array = []
var area := Control.new()
var line := ColorRect.new()

func _init(m: Control = null) -> void:
	main = m

func _ready() -> void:
	var decks := Cards.list_decks()
	var last: String = Game.profile.get("last", "")
	decks.sort_custom(func(a, b): return a.name == last and b.name != last)
	for d in decks:
		for c in d.cards:
			if c.cmd and not arts.has(c.id):
				arts.append(c.id)
				break
	Cards.image_ready.connect(_art_in)
	# el tapete y el reverso se ven aquí en cuanto se cambian
	var tm := Timer.new()
	tm.wait_time = 0.3
	tm.autostart = true
	tm.timeout.connect(func():
		var now := _look_now()
		if tab == 2 and now != _looked:
			go(2, false))
	add_child(tm)
	# cabecera
	var name_l := UI.label("Reuniones Mágicas", 40, UI.TEXT, UI.display)
	name_l.position = Vector2(48, 22)
	add_child(name_l)
	var who := Button.new()
	who.flat = true
	who.set_anchors_preset(PRESET_TOP_RIGHT)
	who.offset_left = -368
	who.offset_right = -48
	who.offset_top = 22
	who.offset_bottom = 82
	who.pressed.connect(func(): UI.menu(main, [["Cambiar el nombre", main._rename], ["Cambiar de persona", main.people]], who.global_position + Vector2(120, 64)))
	add_child(who)
	var av := Avatar.new(Game.profile.name, Game.profile.get("art", ""))
	av.mouse_filter = MOUSE_FILTER_IGNORE
	av.set_anchors_preset(PRESET_CENTER_RIGHT)
	av.offset_left = -54
	av.offset_right = 0
	av.offset_top = -27
	av.offset_bottom = 27
	who.add_child(av)
	var nm := UI.label(Game.profile.name if Game.profile.name != "" else "Sin nombre", 26, UI.TEXT, UI.display)
	nm.set_anchors_preset(PRESET_FULL_RECT)
	nm.offset_right = -68
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nm.clip_text = true
	who.add_child(nm)
	# secciones
	var row := HBoxContainer.new()
	row.position = Vector2(48, 92)
	row.add_theme_constant_override("separation", 34)
	add_child(row)
	row.add_child(_cap("Q"))
	for i in TABS.size():
		var b := Button.new()
		b.text = TABS[i]
		b.flat = true
		b.focus_mode = FOCUS_NONE
		for k in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
		b.add_theme_font_override("font", UI.display)
		b.add_theme_font_size_override("font_size", 28)
		b.pressed.connect(func(): go(i))
		row.add_child(b)
		tabs.append(b)
	row.add_child(_cap("E"))
	line.color = UI.LIGHT
	line.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(line)
	# mosaico
	area.set_anchors_preset(PRESET_FULL_RECT)
	area.offset_left = 48
	area.offset_right = -48
	area.offset_top = 160
	area.offset_bottom = -46
	add_child(area)
	area.resized.connect(_place)
	var legal := UI.label("Juego de aficionados, gratuito y no oficial. Magic: The Gathering es de Wizards of the Coast, que no lo aprueba ni lo respalda. Datos e imágenes de cartas: Scryfall. Versión " + Boot.VERSION + ".", 13, UI.SOFT)
	legal.set_anchors_preset(PRESET_BOTTOM_WIDE)
	legal.offset_left = 48
	legal.offset_right = -48
	legal.offset_top = -34
	legal.offset_bottom = -12
	legal.clip_text = true
	add_child(legal)
	go(tab, false)

func _exit_tree() -> void:
	if Cards.image_ready.is_connected(_art_in):
		Cards.image_ready.disconnect(_art_in)

func _cap(t: String) -> Label:
	var l := UI.label(t, 15, UI.SOFT, UI.bold)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.add_theme_stylebox_override("normal", UI.box(Color(UI.DEEP, 0.7), 3, 8, 1, UI.LINE))
	l.size_flags_vertical = SIZE_SHRINK_CENTER
	return l

func _art_in(k: String) -> void:
	for c in area.get_children():
		if c is Cell and c.art != "" and k.begins_with(c.art) and k.ends_with("art"):
			c.load_art()

func _unhandled_key_input(e: InputEvent) -> void:
	if not e.pressed or e.echo or get_viewport().gui_get_focus_owner() is LineEdit or main.get_children().any(func(c): return c is ColorRect and not c.is_queued_for_deletion()):
		return
	if e.keycode == KEY_Q:
		go(posmod(tab - 1, TABS.size()))
	elif e.keycode == KEY_E:
		go(posmod(tab + 1, TABS.size()))

func go(i: int, move := true) -> void:
	var dir := signi(i - tab)
	tab = i
	for c in area.get_children():
		area.remove_child(c)
		c.queue_free()
	for k in tabs.size():
		tabs[k].add_theme_color_override("font_color", UI.TEXT if k == i else UI.SOFT)
	[_play, _decks, _table, _settings, _help, _betas][i].call()
	_place()
	_under.call_deferred(move)
	if move and dir != 0:
		area.modulate.a = 0.0
		area.offset_left = 48 + 40 * dir
		area.offset_right = -48 + 40 * dir
		var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(area, "modulate:a", 1.0, 0.16)
		tw.tween_property(area, "offset_left", 48.0, 0.2)
		tw.tween_property(area, "offset_right", -48.0, 0.2)

func _under(move: bool) -> void:
	var b: Button = tabs[tab]
	var to := Rect2(b.global_position + Vector2(0, b.size.y + 2) - global_position, Vector2(b.size.x, 4))
	if not move:
		line.position = to.position
		line.size = to.size
		return
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(line, "position", to.position, 0.18)
	tw.tween_property(line, "size", to.size, 0.18)

## Cada casilla dice su sitio en una rejilla de 12 por 6.
func _place() -> void:
	var gap := 12.0
	var u := (area.size + Vector2(gap, gap)) / Vector2(12, 6)
	for c in area.get_children():
		if c.has_meta("at"):
			var r: Rect2 = c.get_meta("at")
			c.position = r.position * u
			c.size = r.size * u - Vector2(gap, gap)

func _put(c: Control, x: float, y: float, w: float, h: float) -> Control:
	c.set_meta("at", Rect2(x, y, w, h))
	area.add_child(c)
	return c

func _art(i: int) -> String:
	return arts[i % arts.size()] if arts.size() > 0 else ""

func _named() -> bool:
	if Game.profile.name == "":
		main._rename()
		return false
	return true

func _join(code: String) -> void:
	if _named():
		Game.join_room(code)
		main.lobby()
		main._route()

# ---------------------------------------------------------------- secciones

func _play() -> void:
	_put(Cell.new("Crear una sala", "Hasta seis en la mesa. Los huecos se pueden llenar con bots.", _art(0), func():
		if _named():
			Game.create_room()
			main.lobby(), 34), 0, 0, 5, 6)
	_put(Cell.new("Jugar contra la IA", "Eliges mazo, rivales y bracket", _art(1), func(): if _named(): main.solo_dialog(false, true)), 5, 0, 4, 3)
	var last: String = Game.profile.get("last", "")
	_put(Cell.new("Partida rápida", Lang.x("Con %s, como la última vez") % last if last != "" else "Con tu primer mazo", _art(2), func(): if _named(): main.solo_dialog(true, true)), 5, 3, 2 if Saves.list().size() > 0 else 4, 3)
	if Saves.list().size() > 0:
		_put(Cell.new("Continuar", "Tus partidas guardadas", _art(3), main.saves_dialog), 7, 3, 2, 3)
	var j := Cell.new("Unirse a una sala", "", "", Callable())
	_put(j, 9, 0, 3, 3)
	var v := VBoxContainer.new()
	v.set_anchors_preset(PRESET_TOP_WIDE)
	v.offset_left = 18
	v.offset_right = -18
	v.offset_top = 62
	v.add_theme_constant_override("separation", 8)
	j.add_child(v)
	var code := LineEdit.new()
	code.placeholder_text = "Código de la sala"
	code.max_length = 12
	code.custom_minimum_size.y = 46
	v.add_child(code)
	var err := UI.label("", 15, UI.DANGER)
	err.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var enter := func(_x = null):
		var c := Net.clean_code(code.text)
		if c.length() != 8:
			err.text = "El código tiene 8 letras y números, por ejemplo KXTR-4827."
		else:
			_join(c)
	code.text_submitted.connect(enter)
	v.add_child(UI.button("Unirse", enter, true))
	v.add_child(err)
	var rooms := Game.saved_rooms()
	if rooms.is_empty():
		_put(Cell.new("Explorar mazos", "Públicos, para copiar o probar", "", main.explore).sign("find"), 9, 3, 3, 3)
	else:
		var n: int = mini(rooms.size(), 2)
		for i in n:
			var r: Dictionary = rooms[i]
			_put(Cell.new(Lang.x("Volver a %s") % Net.pretty_code(r.code), Lang.x("Con %s") % ", ".join(r.names) if r.names.size() > 0 else "", _art(3 + i), func(): _join(r.code)), 9, 3 + i * 3.0 / n, 3, 3.0 / n)

func _decks() -> void:
	_put(Cell.new("Crear mazo", "A mano o que lo haga el juego", "", func(): main.brew({})).sign("new"), 0, 0, 3, 2)
	_put(Cell.new("Explorar mazos", "Más de mil guardados, y también Moxfield" if Pack.find("").size() > 0 else "En Moxfield y Archidekt", "", main.explore).sign("find"), 0, 2, 3, 2)
	_put(Cell.new("Añadir mazo", "Con el enlace o pegando la lista", "", func(): main.deck_editor({}, func(_d): main.home())).sign("add"), 0, 4, 3, 2)
	var l: Control = main._deck_list(func(dk): main.deck_editor(dk, func(_d): main.home()), 176, func(_c): pass)
	_put(l, 3, 0, 9, 6)
	for g in l.find_children("*", "GridContainer", true, false):
		g.columns = 3

var _looked: Array = []
func _look_now() -> Array:
	var mat := str(Game.profile.get("mat", ""))
	var bk := str(Game.profile.get("back", ""))
	return [mat, bk, mat != "" and Cards.web_image(mat, "mat") != null, bk != "" and Cards.web_image(bk, "back") != null]

func _table() -> void:
	_looked = _look_now()
	var m := Cell.new("Tapete y reverso", "Así se verá en la mesa" if _look_now()[2] else "Con tus propias imágenes", _art(0), func(): Look.open(main), 34)
	_put(m, 0, 0, 7, 6)
	if _looked[2]:
		m.art = ""
		m.pic.texture = Cards.web_image(_looked[0], "mat")
	var bk := TextureRect.new()
	bk.texture = Cards.web_image(_looked[1], "back") if _looked[3] else UI.back()
	bk.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bk.material = UI.rounded_shader()
	bk.mouse_filter = MOUSE_FILTER_IGNORE
	bk.position = Vector2(28, 28)
	bk.size = Vector2(210, 210 * CardView.RATIO)
	m.add_child(bk)
	var st: Array = UI.STYLES.filter(func(k): return k[0] == UI.style)
	var s := Cell.new("Estilo del menú", str(st[0][1]) if st.size() > 0 else "Tus colores", "", main._styles)
	s.under(UI.wood() if UI.style == "mesa" else UI.glow(UI.c1, UI.c2))
	_put(s, 7, 0, 5, 3)
	var lc := Cell.new("Idioma de las cartas", "Cambia también el de tus mazos guardados", "", main._languages)
	lc.value = _lang(str(Game.profile.cards), 1)
	_put(lc, 7, 3, 5, 3)

func _lang(id: String, k: int) -> String:
	for x in Lang.LIST:
		if x[0] == id:
			return x[k]
	return ""

func _settings() -> void:
	var modes := {"auto": ["Automático", "El juego hace lo que entiende y te pregunta lo demás"], "ayudas": ["Con avisos", "Te avisa, pero decides tú"], "manual": ["Manual", "Todo a mano"], "": ["Sin elegir", "Se pregunta en la sala"]}
	var mode: String = Game.profile.get("mode", "")
	var set_it := func(key: String, val):
		Game.profile[key] = val
		Game.save_profile()
		go(3, false)
	var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	var l := [
		["Modo de juego", modes[mode][1], modes[mode][0], func(): set_it.call("mode", {"auto": "ayudas", "ayudas": "manual"}.get(mode, "auto"))],
		["Idioma del juego", "", _lang(Lang.now, 1), main._languages],
		["Sonido", "", "Sí" if Game.profile.volume else "No", func(): set_it.call("volume", not Game.profile.volume)],
		["Avisos de trampas", "Avisa si alguien no paga o roba de más", "Sí" if Game.profile.get("warn", true) else "No", func(): set_it.call("warn", not Game.profile.get("warn", true))],
		["Pantalla completa", "También con F11", "Sí" if full else "No", func():
			load("res://src/table.gd").toggle_full()
			go.call_deferred(3, false)],
		["Actualizaciones", "Pulsa para buscar", Boot.VERSION, main._look_updates],
		["Nombre", "Así te ven los demás", Game.profile.name if Game.profile.name != "" else "Sin nombre", main._rename],
		["Cambiar de persona", "Cada una con sus mazos", "%d" % Game.accounts().size(), main.people]]
	for i in l.size():
		var c := Cell.new(l[i][0], l[i][1], "", l[i][3])
		c.value = str(l[i][2])
		_put(c, (i % 4) * 3, (i / 4) * 3, 3, 3)

## Lo que aún se está probando. Nada de esto cambia el resto del juego.
func _betas() -> void:
	var got := Motor.installed()
	var a := Cell.new("Mesa de antes, sin motor" if got else "Motor de reglas", "La que usabas hasta ahora: mueves las cartas a mano y no todo se hace solo" if got else "Hace falta para jugar con todas las reglas: unos 140 MB, una sola vez", _art(0), func(): pass)
	a.value = Lang.x("Jugar" if got else "Descargar")
	_put(a, 0, 0, 6, 3)
	a.pressed.connect(func():
		if Motor.installed():
			main.solo_dialog()
			return
		var e := await Motor.install(func(t, k): if is_instance_valid(a):
			a.value = "%d %%" % int(k * 100)
			a.sub = t
			a.queue_redraw())
		if e != "":
			var v := UI.dialog(main, "No se ha descargado", 460)
			var l := UI.label(e, 18)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(l)
		if is_instance_valid(self) and tab == 5:
			go(5, false))
	_put(Cell.new("Copiar el informe del motor", "Si no arranca o una carta hace algo raro, pégaselo a quien te pasó el juego", "", func():
		DisplayServer.clipboard_set("Reuniones Mágicas %s, motor\n%s" % [Boot.VERSION, Motor.diary()])
		var v := UI.dialog(main, "Informe copiado", 460)
		v.add_child(UI.label("Ya lo tienes en el portapapeles.", 18))), 0, 3, 6, 3)
	var c := Cell.new("Qué es esto", "", "", Callable())
	_put(c, 6, 0, 6, 6)
	var t := UI.label("Desde la 2.0 las reglas las lleva XMage, un motor de Magic de código abierto con decenas de miles de cartas programadas. Es lo que usan Jugar contra la IA y las salas con amigos.\n\nEn una sala solo necesita tenerlo quien la crea.\n\nSi algo va mal, en la partida usa Menú, Contar un fallo: se guarda un informe con lo que estaba pasando.", 18)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.set_anchors_preset(PRESET_FULL_RECT)
	t.offset_left = 22
	t.offset_right = -22
	t.offset_top = 62
	c.add_child(t)

func _help() -> void:
	_put(Cell.new("Cómo se maneja", "Ratón, teclado y clic derecho", _art(1), func(): load("res://src/table.gd").help_on(main)), 0, 0, 4, 2)
	_put(Cell.new("Repeticiones", "Vuelve a ver tus partidas o saca el archivo si algo falla", "", main.replays), 0, 2, 4, 2)
	_put(Cell.new("Informe de partidas", "Copia las cartas que el juego no ha sabido hacer del todo", "", func():
		DisplayServer.clipboard_set(Report.text())
		var v := UI.dialog(main, "Informe copiado", 520)
		var l := UI.label("Ya lo tienes en el portapapeles: pégalo donde quieras. Son las últimas partidas, con nombres de cartas y nada más.", 18)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)), 0, 4, 4, 2)
	var c := Cell.new("Novedades", "", "", Callable())
	_put(c, 4, 0, 8, 6)
	var sc := ScrollContainer.new()
	sc.set_anchors_preset(PRESET_FULL_RECT)
	sc.offset_left = 22
	sc.offset_right = -10
	sc.offset_top = 58
	sc.offset_bottom = -14
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	c.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	sc.add_child(v)
	for n in News.LIST:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		v.add_child(h)
		var a := UI.label(n[0], 24, UI.LIGHT, UI.display)
		a.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		h.add_child(a)
		var d := UI.label(n[1], 15, UI.SOFT)
		d.size_flags_vertical = SIZE_SHRINK_END
		h.add_child(d)
		for t in n[2]:
			var x := UI.label(t, 18, UI.TEXT)
			x.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(x)
		var gap := Control.new()
		gap.custom_minimum_size.y = 12
		v.add_child(gap)

# ---------------------------------------------------------------- una casilla

class Cell extends Button:
	var title := ""
	var sub := ""
	var art := ""
	var value := ""
	var big := 24
	var pic := TextureRect.new()
	var sm := ShaderMaterial.new()
	var ink := Control.new()
	var plain := false

	func _init(t: String, s: String, a: String, cb: Callable, fs := 24) -> void:
		title = t
		sub = s
		art = a
		big = fs
		clip_contents = true
		tooltip_text = ""
		if cb.is_valid():
			pressed.connect(cb)
		else:
			plain = true
			focus_mode = FOCUS_NONE
		for k in ["normal", "hover", "pressed", "focus"]:
			add_theme_stylebox_override(k, UI.box(Color(UI.PANEL, 0.82), 2))
		pic.set_anchors_preset(PRESET_FULL_RECT)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pic.mouse_filter = MOUSE_FILTER_IGNORE
		sm.shader = Tile.shader()
		sm.set_shader_parameter("deep", UI.DEEP)
		sm.set_shader_parameter("glow", UI.LIGHT)
		pic.material = sm
		add_child(pic)
		ink.set_anchors_preset(PRESET_FULL_RECT)
		ink.mouse_filter = MOUSE_FILTER_IGNORE
		ink.draw.connect(_ink)
		add_child(ink)
		for g in [mouse_entered, focus_entered]:
			g.connect(_lit.bind(true))
		for g in [mouse_exited, focus_exited]:
			g.connect(_lit.bind(false))
		resized.connect(func(): sm.set_shader_parameter("box", size))
		load_art()

	## Un dibujo en vez de arte, para que no parezca un mazo.
	var glyph := ""
	func sign(k: String) -> Cell:
		glyph = k
		for q in ["normal", "pressed", "focus"]:
			add_theme_stylebox_override(q, UI.box(Color(UI.RAISED, 0.92), 2))
		add_theme_stylebox_override("hover", UI.box(UI.RAISED.lightened(0.08), 2))
		return self

	func _icon(s: Vector2) -> void:
		var h := clampf(s.y * 0.34, 44.0, 120.0)
		var o := Vector2(24, 24)
		var w := maxf(3.0, h * 0.07)
		var c := UI.LIGHT
		match glyph:
			"new":
				# una carta con un más
				ink.draw_rect(Rect2(o, Vector2(h * 0.72, h)), c, false, w)
				var m := o + Vector2(h * 0.36, h * 0.5)
				ink.draw_line(m - Vector2(h * 0.18, 0), m + Vector2(h * 0.18, 0), c, w)
				ink.draw_line(m - Vector2(0, h * 0.18), m + Vector2(0, h * 0.18), c, w)
			"find":
				# una lupa
				var q := o + Vector2(h * 0.4, h * 0.4)
				ink.draw_arc(q, h * 0.36, 0, TAU, 64, c, w, true)
				ink.draw_line(q + Vector2(h, h) * 0.27, q + Vector2(h, h) * 0.58, c, w * 1.4, true)
			"add":
				# una flecha que entra en una bandeja
				var x := o.x + h * 0.5
				ink.draw_line(Vector2(x, o.y), Vector2(x, o.y + h * 0.6), c, w)
				ink.draw_polyline([Vector2(x - h * 0.22, o.y + h * 0.4), Vector2(x, o.y + h * 0.63), Vector2(x + h * 0.22, o.y + h * 0.4)], c, w, true)
				ink.draw_polyline([Vector2(o.x, o.y + h * 0.55), Vector2(o.x, o.y + h), Vector2(o.x + h, o.y + h), Vector2(o.x + h, o.y + h * 0.55)], c, w)

	var on := false
	func _lit(yes: bool) -> void:
		if plain:
			return
		on = yes
		sm.set_shader_parameter("lit", 1.0 if yes else 0.0)
		ink.queue_redraw()

	## Un fondo que no es una ilustración, como el del estilo.
	func under(c: Control) -> void:
		c.mouse_filter = MOUSE_FILTER_IGNORE
		c.set_anchors_preset(PRESET_FULL_RECT)
		add_child(c)
		move_child(c, 0)

	func load_art() -> void:
		if art == "":
			return
		var t: Texture2D = Cards.big_art(art)
		pic.texture = t if t else Cards.image(art, 0, "art")

	func _ink() -> void:
		var s := size
		if plain:
			ink.draw_string(UI.bold, Vector2(20, 40), Lang.x(title), HORIZONTAL_ALIGNMENT_LEFT, s.x - 40, big, UI.TEXT)
			return
		var y := s.y - 20
		if sub != "":
			var tx := Lang.x(sub)
			var h := UI.body.get_multiline_string_size(tx, HORIZONTAL_ALIGNMENT_LEFT, s.x - 40, 16, 2).y
			ink.draw_multiline_string(UI.body, Vector2(20, y - h + 16), tx, HORIZONTAL_ALIGNMENT_LEFT, s.x - 40, 16, 2, UI.TEXT.darkened(0.12))
			y -= h + 6
		var fs := big
		var t := Lang.x(title)
		while fs > 15 and UI.bold.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > s.x - 40:
			fs -= 1
		ink.draw_string(UI.bold, Vector2(20, y), t, HORIZONTAL_ALIGNMENT_LEFT, s.x - 40, fs, UI.TEXT)
		if glyph != "":
			_icon(s)
		if value != "":
			var v := Lang.x(value)
			var vs := 52
			while vs > 20 and UI.display.get_string_size(v, HORIZONTAL_ALIGNMENT_LEFT, -1, vs).x > s.x - 40:
				vs -= 2
			ink.draw_string(UI.display, Vector2(20, 24 + vs * 0.8), v, HORIZONTAL_ALIGNMENT_LEFT, s.x - 40, vs, UI.LIGHT)
		if on or has_focus():
			var b := UI.box(Color.TRANSPARENT, 2, 0, 4, UI.LIGHT)
			b.draw_center = false
			ink.draw_style_box(b, Rect2(Vector2.ZERO, s))
