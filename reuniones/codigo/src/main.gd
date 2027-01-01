extends Control
## Portada, mazos y sala de espera.

const MOST := 6   # jugadores que caben en una mesa

var screen: Control
var kind := ""
var joined_at := 0.0

func _ready() -> void:
	UI.init()
	theme = UI.make_theme()
	RenderingServer.set_default_clear_color(UI.TABLE)
	get_window().min_size = Vector2i(1100, 640)
	Net.message.connect(_net_engine)
	back = UI.backdrop()
	add_child(back)
	Game.table_changed.connect(_route)
	Game.game_started.connect(_route)
	Game.deck_offered.connect(_offered)
	Boot.changed.connect(_update_bar)
	Lang.start(Game.profile.get("lang", ""))
	rec = Replay.new()
	add_child(rec)
	Boot.look_web()
	var again := Timer.new()
	again.wait_time = 300
	again.autostart = true
	again.timeout.connect(func(): if Boot.progress < 0: Boot.look_web())
	add_child(again)
	if OS.has_environment("MESA_TEST") and Game.account == "":
		Game.create_account("Prueba")
	if Game.account == "" or Game.accounts().size() > 1:
		people()
	else:
		home()
	if OS.has_environment("MESA_TEST") and ResourceLoader.exists("res://test/bot.gd"):
		add_child(load("res://test/%s.gd" % (OS.get_environment("MESA_TEST") if OS.get_environment("MESA_TEST") in ["imp", "solo", "brew", "brews", "res", "niv", "grid", "duel", "cover", "acts", "aggr", "trio", "mats", "purse", "mix", "auto", "slow", "fx", "kin", "cmd", "expl", "rules", "home", "ola", "tim", "rit", "xt", "bet", "wat", "riv", "red", "aros", "crip", "lee", "undo", "gon", "guar", "barra", "pic", "amano", "tes", "vap", "olb", "olc", "par", "sag", "cla", "rep", "perf", "mio", "com"] else "bot_net" if OS.has_environment("MESA_SEED") else "bot")).new())

func _swap(c: Control, k: String) -> void:
	# las ventanas abiertas son de la pantalla anterior
	for d in get_children():
		if d is ColorRect:
			d.queue_free()
	if screen:
		screen.queue_free()
	screen = c
	kind = k
	c.set_anchors_preset(PRESET_FULL_RECT)
	add_child(c)

func _route() -> void:
	if Net.room == "":
		return
	if Game.in_game():
		if kind != "table":
			var t: Control = load("res://src/table.gd").new()
			t.leave.connect(func():
				Game.leave_room()
				home())
			_swap(t, "table")
	elif kind == "table":
		lobby()

func _unhandled_key_input(e: InputEvent) -> void:
	if e.pressed and e.keycode == KEY_F11 and kind != "table":
		load("res://src/table.gd").toggle_full()

func _look_updates() -> void:
	var v := UI.dialog(self, "Actualizaciones", 480)
	var l := UI.label("Buscando...", 19)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	var r := await Boot.look_web()
	if not is_instance_valid(l):
		return
	if r == "nueva":
		l.text = "Hay una versión nueva: %s" % Boot.offer.v
		v.add_child(UI.button("Actualizar y reiniciar", func():
			UI.close(v)
			bar_hidden = false
			Boot.start(), true))
	elif r == "al dia":
		l.text = "Tienes la última versión: %s" % Boot.VERSION
	else:
		l.text = "No he podido mirar. Comprueba la conexión y vuelve a probar."

var rec: Replay

## Las partidas grabadas: verlas, sacarlas a un archivo o abrir la de otro.
func replays() -> void:
	rec.save()
	var v := UI.dialog(self, "Repeticiones", 760)
	var t := UI.label("Se guardan solas las últimas %d partidas. Si algo falla, saca el archivo y pásalo: se ve lo que pasó. Lleva tu mano, pero no la de los demás." % Replay.KEEP, 17, UI.SOFT)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(t)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(740, 400)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var col := _col(6)
	col.size_flags_horizontal = SIZE_EXPAND_FILL
	sc.add_child(col)
	var l := Replay.list()
	if l.is_empty():
		col.add_child(UI.label("Aún no hay ninguna: juega una partida y aparecerá aquí.", 18))
	for f in l:
		var h := _row(8)
		var n := UI.label(f.trim_suffix(".rep"), 19)
		n.size_flags_horizontal = SIZE_EXPAND_FILL
		h.add_child(n)
		h.add_child(UI.button("Ver", func():
			UI.close(v)
			watch(Replay.folder() + f), true))
		h.add_child(UI.button("Sacar archivo", func(): _export(f)))
		h.add_child(UI.button("Borrar", func():
			DirAccess.remove_absolute(Replay.folder() + f)
			h.queue_free()))
		col.add_child(h)
	v.add_child(UI.button("Abrir la de otra persona...", func():
		DisplayServer.file_dialog_show("Abrir repetición", OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS), "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, ["*.rep"], func(ok, files, _i):
			if ok and files.size() > 0:
				UI.close(v)
				watch(files[0]))))

func _export(f: String) -> void:
	var to := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS).path_join("Reuniones Magicas " + f)
	if DirAccess.copy_absolute(Replay.folder() + f, to) == OK:
		OS.shell_show_in_file_manager(to)
	else:
		OS.shell_open(Replay.folder())

func watch(path: String) -> void:
	var r: Control = load("res://src/replay_view.gd").new()
	if not r.open(path):
		r.free()
		var v := UI.dialog(self, "Repeticiones", 420)
		v.add_child(UI.label("Ese archivo no se puede leer.", 18))
		return
	r.leave.connect(home)
	_swap(r, "replay")

var bar: PanelContainer
var bar_hidden := false
var _told := 0

## Aviso de versión nueva, encima de cualquier pantalla.
func _update_bar() -> void:
	# en plena partida no molesta: sale al volver al menú
	if kind == "table" and Boot.progress < 0 and Boot.error == "" and Boot.offer.get("from", "") == "web":
		return
	# "Luego" vale para esa versión: si sale otra, se vuelve a avisar
	if int(Boot.offer.get("code", 0)) > _told:
		_told = int(Boot.offer.code)
		bar_hidden = false
	if bar_hidden and Boot.progress < 0:
		return
	if bar:
		bar.queue_free()
	bar = PanelContainer.new()
	bar.z_index = 50
	bar.add_theme_stylebox_override("panel", UI.box(UI.TABLE.darkened(0.35), 8, 14, 2, UI.LIGHT))
	var h := _row(14)
	bar.add_child(h)
	if Boot.progress >= 0:
		h.add_child(UI.label("Actualizando: %d %%" % int(Boot.progress * 100) if Boot.progress < 1 else "Reiniciando con la versión nueva...", 18))
	else:
		var who := "" if Boot.offer.from == "web" else " (la tiene %s)" % Game.pname(Boot.offer.from)
		h.add_child(UI.label(Boot.error if Boot.error != "" else "Hay una versión nueva: %s%s" % [Boot.offer.v, who], 18))
		h.add_child(UI.button("Reintentar" if Boot.error != "" else "Actualizar y reiniciar", Boot.start, true))
		h.add_child(UI.button("Luego", func():
			bar_hidden = true
			bar.queue_free()
			bar = null))
	add_child(bar)
	bar.reset_size()
	bar.position = Vector2((size.x - bar.size.x) / 2, 10)

func _margin(m: int) -> MarginContainer:
	var c := MarginContainer.new()
	for k in ["left", "right", "top", "bottom"]:
		c.add_theme_constant_override("margin_" + k, m)
	return c

func _col(sep := 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v

func _row(sep := 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h

# ---------------------------------------------------------------- portada

var back: Control

## Pone los colores que tenga elegidos esta cuenta.
func _dress() -> void:
	var p: Array = [Game.profile.get("style", "mesa"), Game.profile.get("c1", ""), Game.profile.get("c2", "")]
	if p == _worn:
		return
	_worn = p
	UI.set_style(p[0], p[1], p[2])
	theme = UI.make_theme()
	RenderingServer.set_default_clear_color(UI.TABLE)
	back.queue_free()
	back = UI.backdrop()
	add_child(back)
	move_child(back, 0)
var _worn: Array = ["mesa", "", ""]

func _styles() -> void:
	var v := UI.dialog(self, "Estilo del menú", 760)
	var g := GridContainer.new()
	g.columns = 4
	g.size_flags_horizontal = SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 12)
	v.add_child(g)
	var use := func(id: String, a := "", b := ""):
		Game.profile["style"] = id
		Game.profile["c1"] = a
		Game.profile["c2"] = b
		Game.save_profile()
		home()
		_styles.call_deferred()
	for k in UI.STYLES:
		var b := Button.new()
		b.custom_minimum_size = Vector2(170, 104)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.clip_contents = true
		b.tooltip_text = k[1]
		var th: Control = UI.wood() if k[0] == "mesa" else UI.glow(Color(k[2]), Color(k[3]))
		b.add_child(th)
		var l := UI.label(k[1], 17, Color.WHITE, UI.bold)
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		l.position = Vector2(10, 74)
		b.add_child(l)
		if UI.style == k[0]:
			var f := Panel.new()
			var bx := UI.box(Color.TRANSPARENT, 2, 0, 4, UI.LIGHT)
			bx.draw_center = false
			f.add_theme_stylebox_override("panel", bx)
			f.set_anchors_preset(PRESET_FULL_RECT)
			f.mouse_filter = MOUSE_FILTER_IGNORE
			b.add_child(f)
		b.pressed.connect(use.bind(k[0]))
		g.add_child(b)
	v.add_child(UI.label("O con tus colores", 20, UI.TEXT, UI.display))
	var h := _row(14)
	v.add_child(h)
	var pick: Array = []
	for x in [["Brillos y botones", UI.c1], ["Fondo", UI.c2]]:
		h.add_child(UI.label(x[0], 18))
		var c := ColorPickerButton.new()
		c.color = x[1]
		c.edit_alpha = false
		c.custom_minimum_size = Vector2(90, 40)
		h.add_child(c)
		pick.append(c)
	h.add_child(UI.button("Usar estos colores", func(): use.call("propio", pick[0].color.to_html(false), pick[1].color.to_html(false)), true))

func home() -> void:
	_dress()
	if Game.profile.get("lang", "") != "" and Game.profile.lang != Lang.now:
		Lang.use(Game.profile.lang)
	_swap(load("res://src/home.gd").new(self), "home")
	Pack.refresh(self)
	if not Boot.offer.is_empty():
		_update_bar.call_deferred()

func brew(d: Dictionary) -> void:
	var b: Control = load("res://src/brew_ui.gd").new()
	b.deck = d
	_swap(b, "brew")
	b.closed.connect(func(x: Dictionary):
		if x.has("cards"):
			_store(x)
		home())

func explore() -> void:
	var e: Control = load("res://src/explore.gd").new()
	_swap(e, "explore")
	e.closed.connect(home)
	e.chosen.connect(func(kind: String, id: String):
		var v := UI.dialog(self, "Trayendo el mazo", 520)
		var l := UI.label("Leyendo el mazo...", 18, UI.SOFT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
		var meta := await Cards.read_link(kind, id)
		var res: Dictionary = meta if meta.has("error") else await Cards.resolve_rows(meta.rows, Game.profile.cards, func(t): if is_instance_valid(l): l.text = t)
		if not is_instance_valid(l):
			return
		if res.has("error"):
			l.text = res.error
			return
		UI.close(v)
		var d := _finish(res, meta)
		_deck_review(UI.dialog(self, d.name, 980), d, func(_x): home()))

func _languages() -> void:
	var v := UI.dialog(self, "Idioma", 520)
	for what in [["lang", "Idioma del juego"], ["cards", "Idioma de las cartas"]]:
		v.add_child(UI.label(what[1], 20, UI.TEXT, UI.bold))
		var o := OptionButton.new()
		for k in Lang.LIST:
			o.add_item(k[1 if what[0] == "lang" else 2])
		for i in Lang.LIST.size():
			if Lang.LIST[i][0] == (Lang.now if what[0] == "lang" else Game.profile.cards):
				o.select(i)
		v.add_child(o)
		if what[0] == "lang":
			o.item_selected.connect(func(i):
				Game.profile["lang"] = Lang.LIST[i][0]
				Game.save_profile()
				Lang.use(Lang.LIST[i][0])
				home()
				_languages())
		else:
			o.item_selected.connect(func(i):
				Game.profile.cards = Lang.LIST[i][0]
				Game.save_profile())
	var msg := UI.label("Los mazos nuevos vendrán en ese idioma. Las cartas que no se hayan impreso en él salen en inglés.", 16, UI.SOFT)
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(msg)
	var go := UI.button("Pasar mis mazos a ese idioma", func(): pass)
	v.add_child(go)
	go.pressed.connect(func():
		go.disabled = true
		var l := Cards.list_decks()
		for i in l.size():
			if is_instance_valid(msg):
				msg.text = "%d de %d: %s" % [i + 1, l.size(), l[i].name]
			var rows: Array = l[i].cards.map(func(c): return {"card": Cards.db.get(c.id, {}), "c": c}).filter(func(r): return not r.card.is_empty())
			if Game.profile.cards == "en":
				await Cards.to_english(rows)
			else:
				await Cards.to_language(rows, Game.profile.cards)
			for r in rows:
				r.c.id = r.card.id
			Cards.save_deck(l[i])
			Cards.preload_deck(l[i].cards)
		if is_instance_valid(go):
			msg.text = "Hecho."
			go.disabled = false
			home()
			_languages())

func _rename() -> void:
	UI.ask_text(self, "¿Cómo te llamas?", Game.profile.name, "Guardar", func(t: String):
		t = _clean_name(t)
		if t != "":
			Game.profile.name = t
			Game.save_profile()
			Game._blank()
			home())

func _clean_name(t: String) -> String:
	return t.strip_edges().replace("%", "").left(16).strip_edges()

# ---------------------------------------------------------------- contra la IA

## quick: con lo mismo de la última vez, sin tocar nada.
func solo_dialog(quick := false, engine := false) -> void:
	if engine:
		if not Motor.installed() and not OS.has_environment("MESA_MOTOR_URL"):
			_get_engine(solo_dialog.bind(quick, true), solo_dialog.bind(quick, false))
			return
		Motor.warm()
	var decks := Cards.list_decks()
	if decks.is_empty():
		deck_editor({}, func(_d):
			home()
			solo_dialog(quick, engine))
		return
	var v := UI.dialog(self, "Jugar contra la IA" if engine else "Contra la IA, sin motor", 620)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 18)
	g.add_theme_constant_override("v_separation", 12)
	v.add_child(g)
	var opt := func(t: String, l: Array, sel: int) -> OptionButton:
		g.add_child(UI.label(t, 19))
		var o := OptionButton.new()
		o.size_flags_horizontal = SIZE_EXPAND_FILL
		o.clip_text = true
		for x in l:
			o.add_item(x)
		o.select(clampi(sel, 0, l.size() - 1))
		g.add_child(o)
		return o
	var pf: Dictionary = Game.profile.get("solo", {})
	var last := 0
	for i in decks.size():
		if decks[i].name == Game.profile.get("last", ""):
			last = i
	var od: OptionButton = opt.call("Tu mazo", decks.map(func(d): return "%s, bracket %d, nivel %s" % [d.name, Level.measure(d).b, Level.num(Level.measure(d).lv)]), last)
	var on: OptionButton = opt.call("Rivales", ["1", "2", "3", "4", "5"], int(pf.get("n", 3)) - 1)
	var ob: OptionButton = opt.call("Bracket", range(1, 6).map(func(i): return "%d, %s" % [i, Level.NAMES[i]]), int(pf.get("b", Level.measure(decks[last]).b)) - 1)
	var oq: OptionButton = opt.call("Sus mazos", ["Públicos de ese bracket, de Archidekt", "Los míos guardados"], int(pf.get("q", 0)))
	var modes := ["auto", "ayudas", "manual"]
	var om: OptionButton = opt.call("Modo de juego", ["Automático", "Con avisos", "Manual"], modes.find(Game.profile.get("mode", "ayudas")))
	var os: OptionButton = opt.call("Ritmo", ["Tranquilo", "Normal", "Rápido"], int(pf.get("s", 1)))
	var msg := UI.label("La IA juega tierras, hechizos, ataques y bloqueos sencillos. No entiende todas las cartas: si se salta algo, dile qué hacer con clic derecho sobre ella o sus cartas.", 16, UI.SOFT)
	var ow: OptionButton = opt.call("Quién juega", ["Yo contra la IA", "Solo la IA, yo miro"], int(pf.get("w", 0))) if engine else null
	if engine:
		# el modo y el ritmo son cosas de la mesa antigua
		for c in [om, os]:
			g.get_child(c.get_index() - 1).visible = false
			c.visible = false
		msg.text = "Las reglas las lleva XMage. La primera partida tras instalarlo tarda más en empezar, porque prepara su lista de cartas."
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(msg)
	var go := UI.button("Empezar", func(): pass, true)
	go.custom_minimum_size.y = 50
	v.add_child(go)
	go.pressed.connect(func():
		go.disabled = true
		var b := ob.selected + 1
		var n := on.selected + 1
		Game.profile["mode"] = modes[om.selected]
		Game.profile["solo"] = {"n": n, "b": b, "q": oq.selected, "s": os.selected, "w": ow.selected if ow else int(pf.get("w", 0))}
		Game.save_profile()
		var mine: Dictionary = decks[od.selected]
		var say := func(t: String): if is_instance_valid(msg): msg.text = t
		var riv: Array = []
		var used: Array = []
		var names := ["Rufo", "Berta", "Tomasa", "Quique", "Nieves", "Lope", "Greta", "Ciro"]
		names.shuffle()
		var own: Array = decks.filter(func(d): return d.name != mine.name)
		own.sort_custom(func(x, y): return [absi(Level.measure(x).b - b), absf(Level.fine(x).lv - Level.fine(mine).lv)] < [absi(Level.measure(y).b - b), absf(Level.fine(y).lv - Level.fine(mine).lv)])
		for i in n:
			var d := {}
			if oq.selected == 0:
				say.call("Buscando mazos de bracket %d (%d de %d)..." % [b, i + 1, n])
				d = await Cards.rival_deck(b, say, used, Level.fine(mine).lv)
				if not is_instance_valid(go):
					return
			if d.is_empty():
				d = own[i % own.size()] if own.size() > 0 else mine
			used.append(d.get("file", ""))
			riv.append({"name": names[i], "deck": d})
		if engine:
			UI.close(v)
			start_engine(mine, riv, 2, names[n] if ow.selected == 1 else "")
			return
		start_solo(mine, riv, b, [1.6, 1.0, 0.45][os.selected]))
	if quick:
		go.pressed.emit()

## Bots para las sillas libres de una sala con amigos.
func bot_dialog() -> void:
	var free := MOST - Game.players().filter(func(p): return Game.online(p)).size()
	if free < 1:
		return
	var decks := Cards.list_decks()
	var ref: Dictionary = Game.deck if Game.deck.has("cards") else (decks[0] if decks.size() > 0 else {})
	var v := UI.dialog(self, "Rellenar huecos con bots", 560)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 18)
	g.add_theme_constant_override("v_separation", 12)
	v.add_child(g)
	var opt := func(t: String, l: Array, sel: int) -> OptionButton:
		g.add_child(UI.label(t, 19))
		var o := OptionButton.new()
		o.size_flags_horizontal = SIZE_EXPAND_FILL
		for x in l:
			o.add_item(x)
		o.select(clampi(sel, 0, l.size() - 1))
		g.add_child(o)
		return o
	var on: OptionButton = opt.call("Cuántos", range(1, free + 1).map(func(i): return str(i)), clampi(4 - (MOST - free), 1, free) - 1)
	var ob: OptionButton = opt.call("Bracket", range(1, 6).map(func(i): return "%d, %s" % [i, Level.NAMES[i]]), (Level.measure(ref).b if ref.size() > 0 else 3) - 1)
	var oq: OptionButton = opt.call("Sus mazos", ["Públicos de ese bracket, de Archidekt", "Los míos guardados"], 0)
	var msg := UI.label("Los mueve tu ordenador: si sales de la partida, se paran hasta que vuelvas.", 16, UI.SOFT)
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(msg)
	var go := UI.button("Añadir", func(): pass, true)
	v.add_child(go)
	go.pressed.connect(func():
		go.disabled = true
		var b := ob.selected + 1
		var say := func(t: String): if is_instance_valid(msg): msg.text = t
		var used: Array = []
		var taken: Array = Game.players().map(func(p): return Game.pname(p))
		var names: Array = ["Rufo", "Berta", "Tomasa", "Quique", "Nieves", "Lope", "Greta", "Ciro"].filter(func(n): return not taken.has(n))
		names.shuffle()
		var room := Net.room
		for i in on.selected + 1:
			var d := {}
			if oq.selected == 0:
				say.call("Buscando mazos de bracket %d (%d de %d)..." % [b, i + 1, on.selected + 1])
				d = await Cards.rival_deck(b, say, used, Level.fine(ref).lv if ref.size() > 0 else 0.0)
			if d.is_empty():
				d = decks.pick_random() if decks.size() > 0 else ref
			if not is_instance_valid(go) or Net.room != room or Game.table.on or d.is_empty():
				return
			used.append(d.get("file", ""))
			Net.pace = 1.0
			Game.add_bot({"name": names[i % names.size()], "deck": d}, b)
		UI.close(v))

## Contra la IA con las reglas del motor.
func start_engine(mine: Dictionary, riv: Array, skill := 2, watch := "") -> bool:
	var v := UI.dialog(self, "Preparando la partida", 460, false)
	var l := UI.label("Arrancando el motor de reglas...", 18, UI.SOFT)
	v.add_child(l)
	var m := Motor.new()
	add_child(m)
	var fail := func(t: String) -> bool:
		UI.close(v)
		m.queue_free()
		var e := UI.dialog(self, "No se puede empezar", 460)
		var el := UI.label(t, 18)
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		e.add_child(el)
		return false
	if not OS.has_environment("MESA_MOTOR_URL") and not Motor.launch():
		return fail.call("Falta el motor de reglas")
	var t0 := Time.get_ticks_msec()
	var tick := Timer.new()
	tick.wait_time = 1
	tick.autostart = true
	tick.timeout.connect(func(): if is_instance_valid(l) and not m.up: l.text = Lang.x("Arrancando el motor de reglas... %d s") % int((Time.get_ticks_msec() - t0) / 1000.0))
	m.add_child(tick)
	if not await m.open(OS.get_environment("MESA_MOTOR_URL") if OS.has_environment("MESA_MOTOR_URL") else "ws://127.0.0.1:%d" % Motor.PORT, 300.0):
		return fail.call("El motor de reglas no arranca. He guardado un informe.")
	tick.queue_free()
	l.text = "Leyendo los mazos..."
	var who := Motor.plain_name(Game.profile.name if Game.profile.name != "" else "Jugador")
	if not await m.login(who):
		return fail.call("El motor no deja entrar: %s" % m.error)
	await Motor.fill(mine)
	for q in riv:
		await Motor.fill(q.deck)
	# mirando, mi mazo también lo lleva la IA
	var seat := Motor.plain_name(watch) if watch != "" else who
	var seats: Array = [{"name": seat, "ai": watch != ""}] + riv.map(func(q): return {"name": Motor.plain_name(q.name), "ai": true})
	if not await m.make_table("Reuniones Magicas", seats) or not await m.sit(seat, watch != "", await m.ready_deck(mine), skill):
		return fail.call(Lang.x("XMage aún no tiene estas cartas de tu mazo: %s") % ", ".join(m.lack) if m.lack.size() > 0 else "El motor no acepta tu mazo: %s" % m.error)
	var gone: Array = m.lack.duplicate()
	var t: Control = load("res://src/xtable.gd").new()
	t.m = m
	t.know(mine)
	t.watching = watch != ""
	for q in riv:
		t.expect(q.deck)
	t.mats[seat] = {"name": watch if watch != "" else Game.profile.name, "mat": Game.profile.get("mat", ""), "back": Game.profile.get("back", ""), "art": _lead(mine)}
	for q in riv:
		if not await m.sit(Motor.plain_name(q.name), true, await m.ready_deck(q.deck), skill) and not await m.sit(Motor.plain_name(q.name), true, await m.ready_deck(mine), skill):
			t.free()
			return fail.call("El motor no acepta el mazo de %s: %s" % [q.name, m.error])
		t.mats[Motor.plain_name(q.name)] = {"name": q.name, "art": _lead(q.deck)}
	UI.close(v)
	if watch == "":
		t.save_info = {"pid": Game.profile.pid, "names": {Game.profile.pid: who}, "looks": t.mats, "deck": mine, "riv": riv.map(func(q): return q.deck), "online": false}
	_swap(t, "xtable")
	if gone.size() > 0:
		t._toast.call_deferred(Lang.x("XMage aún no tiene: %s. Van tierras en su lugar.") % ", ".join(gone))
	t.leave.connect(func():
		m.tell("matchQuit", [m.game, ""])
		await get_tree().create_timer(.3).timeout
		m.queue_free()
		home())
	if not await m.start():
		return false
	if watch != "":
		# hasta que la partida no ha empezado de verdad dice que no
		for i in 40:
			if await m.ask("roomWatchTable", ["", m.room, m.table_id]) == true:
				break
			await get_tree().create_timer(.5).timeout
	return true

# ---------------------------------------------------------------- con amigos y con motor

var hub: Hub

## Nombres distintos para el motor, uno por persona.
func _engine_names(ps: Array) -> Dictionary:
	var o := {}
	var used := {}
	for p in ps:
		var b := Motor.plain_name(Game.pname(p))
		var n := b
		var i := 2
		while used.has(n.to_lower()):
			n = b.left(12) + str(i)
			i += 1
		used[n.to_lower()] = true
		o[p] = n
	return o

func _look_of(p: String) -> Dictionary:
	var s := Game.state(p)
	return {"name": Game.pname(p), "mat": s.get("mat", ""), "back": s.get("back", ""), "art": s.get("art", ""), "ci": s.get("ci", [])}

func host_engine() -> void:
	if not Motor.installed() and not OS.has_environment("MESA_MOTOR_URL"):
		_get_engine(host_engine)
		return
	var ps: Array = Game.players().filter(func(p): return Game.online(p) and Game.state(p).get("ready", false))
	var names := _engine_names(ps)
	var looks := {}
	for p in ps:
		looks[names[p]] = _look_of(p)
	var mine: Dictionary = Game.deck.duplicate(true)
	var bots := {}
	for p in ps:
		if Net.peers.has(p):
			bots[p] = Net.peers[p].deck.duplicate(true)
	var friends: Array = ps.filter(func(p): return p != Game.pid and not bots.has(p))
	var v := UI.dialog(self, "Preparando la partida", 480, false)
	var l := UI.label("Arrancando el motor de reglas...", 18, UI.SOFT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	var m := Motor.new()
	add_child(m)
	hub = Hub.new()
	hub.guests = friends
	add_child(hub)
	var stop := {"on": false}
	v.add_child(UI.button("Cancelar", func(): stop.on = true))
	var fail := func(t: String):
		if m.table_id != "":
			m.tell("tableRemove", ["", m.room, m.table_id])
			await get_tree().create_timer(.3).timeout
		UI.close(v)
		m.queue_free()
		hub.queue_free()
		hub = null
		Net.send({"k": "me", "a": "no"})
		if t != "":
			_say_error(t)
	if not OS.has_environment("MESA_MOTOR_URL") and not Motor.launch():
		await fail.call("Falta el motor de reglas")
		return
	if not await m.open(OS.get_environment("MESA_MOTOR_URL") if OS.has_environment("MESA_MOTOR_URL") else "ws://127.0.0.1:%d" % Motor.PORT, 300.0):
		await fail.call("El motor de reglas no arranca.")
		return
	var who: String = names[Game.pid]
	if not await m.login(who):
		await fail.call("El motor no deja entrar: %s" % m.error)
		return
	l.text = "Leyendo los mazos..."
	await Motor.fill(mine)
	for p in bots:
		await Motor.fill(bots[p])
	var seats: Array = [{"ai": false}] + friends.map(func(_p): return {"ai": false}) + bots.keys().map(func(_p): return {"ai": true})
	if not await m.make_table("Reuniones Magicas", seats) or not await m.sit(who, false, await m.ready_deck(mine)):
		await fail.call(Lang.x("XMage aún no tiene estas cartas de tu mazo: %s") % ", ".join(m.lack) if m.lack.size() > 0 else "El motor no acepta tu mazo: %s" % m.error)
		return
	for p in bots:
		if not await m.sit(names[p], true, await m.ready_deck(bots[p])) and not await m.sit(names[p], true, await m.ready_deck(mine)):
			await fail.call("El motor no acepta el mazo de %s: %s" % [Game.pname(p), m.error])
			return
	# se llama a los demás hasta que todos tengan silla
	hub.call = {"tid": m.table_id, "names": names, "looks": looks}
	while true:
		var t = await m.ask("roomGetTableById", [m.room, m.table_id])
		if not t is Dictionary:
			await fail.call("Se ha perdido la mesa del motor.")
			return
		var here: Array = t.seats.map(func(x): return x.playerName)
		var miss: Array = friends.filter(func(p): return not here.has(names[p])).map(func(p): return Game.pname(p))
		if miss.is_empty():
			break
		l.text = Lang.x("Esperando a que entre %s...") % ", ".join(miss)
		if stop.on:
			await fail.call("")
			return
		await get_tree().create_timer(1).timeout
	var xt: Control = load("res://src/xtable.gd").new()
	xt.m = m
	xt.online = true
	xt.know(mine)
	for p in bots:
		xt.expect(bots[p])
	xt.mats = looks
	var people := {}
	for p in names:
		if not bots.has(p):
			people[p] = names[p]
	xt.save_info = {"pid": Game.profile.pid, "names": people, "looks": looks, "deck": mine, "riv": bots.values(), "online": true}
	UI.close(v)
	_enter(xt, m)
	if not await m.start():
		_say_error("El motor no ha podido empezar: %s" % m.error)

# ---------------------------------------------------------------- seguir una partida guardada

var resume := {}             # la que se va a continuar desde la sala

func saves_dialog() -> void:
	var v := UI.dialog(self, "Partidas guardadas", 760)
	var l := Saves.list()
	if l.is_empty():
		v.add_child(UI.label("No hay ninguna. En una partida, usa Menú, Guardar y salir.", 18))
		return
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(740, mini(440, l.size() * 92))
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var col := _col(10)
	col.size_flags_horizontal = SIZE_EXPAND_FILL
	sc.add_child(col)
	for s in l:
		var h := _row(10)
		col.add_child(h)
		var t := UI.label("%s\n%s" % [Lang.x("Turno %d, %s%s") % [int(s.get("round", s.turn)), s.get("day", ""), "" if s.get("kept", false) else Lang.x(" (se cerró sin guardar)")], ", ".join(s.get("who", []).map(func(w): return "%s %d" % [w[0], int(w[1])]))], 18)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.size_flags_horizontal = SIZE_EXPAND_FILL
		h.add_child(t)
		h.add_child(UI.button("Continuar", func():
			UI.close(v)
			if s.get("online", false):
				# con amigos: se abre una sala y se empieza cuando estén
				resume = s
				if Net.room == "" or Net.local:
					Game.create_room()
				lobby()
			else:
				load_game(s), true))
		h.add_child(UI.button("Borrar", func():
			Saves.drop(s.id)
			h.queue_free()))

## Monta la partida guardada como estaba al empezar el turno. Quien falte puede entrar después: su sitio pasa mientras tanto.
func load_game(s: Dictionary) -> void:
	if not Motor.installed() and not OS.has_environment("MESA_MOTOR_URL"):
		_get_engine(load_game.bind(s))
		return
	resume = {}
	var far: bool = s.get("online", false)
	var v := UI.dialog(self, "Cargando la partida", 480, false)
	var l := UI.label("Arrancando el motor de reglas...", 18, UI.SOFT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	var m := Motor.new()
	add_child(m)
	var friends: Array = s.names.keys().filter(func(p): return p != s.pid)
	if far:
		hub = Hub.new()
		hub.guests = friends
		add_child(hub)
	var sitters: Array = []
	var fail := func(t: String):
		if m.table_id != "":
			m.tell("tableRemove", ["", m.room, m.table_id])
			await get_tree().create_timer(.3).timeout
		UI.close(v)
		for q in sitters:
			if is_instance_valid(q):
				q.queue_free()
		m.queue_free()
		if hub:
			hub.queue_free()
			hub = null
			Net.send({"k": "me", "a": "no"})
		_say_error(t)
	if not OS.has_environment("MESA_MOTOR_URL") and not Motor.launch():
		await fail.call("Falta el motor de reglas")
		return
	if not await m.open(OS.get_environment("MESA_MOTOR_URL") if OS.has_environment("MESA_MOTOR_URL") else "ws://127.0.0.1:%d" % Motor.PORT, 300.0) or not await m.login(str(s.names[s.pid])):
		await fail.call("El motor de reglas no arranca.")
		return
	var t = await m.ask("gameLoad", [s.id, "", ""], 90)
	if not t is String:
		await fail.call(Lang.x("No se puede cargar: %s") % m.error)
		return
	m.table_id = t
	if await m.ask("gameSit", [t, ""], 90) != true:
		await fail.call(Lang.x("No se puede cargar: %s") % m.error)
		return
	if far:
		hub.call = {"tid": t, "names": s.names, "looks": s.looks, "save": true}
		var until := Time.get_ticks_msec() + 15000
		while true:
			var q = await m.ask("roomGetTableById", [m.room, t])
			if not q is Dictionary:
				await fail.call("Se ha perdido la mesa del motor.")
				return
			var here: Array = q.seats.map(func(x): return x.playerName)
			var miss: Array = friends.filter(func(p): return not here.has(s.names[p]))
			if miss.is_empty():
				break
			# a quien está en la sala se le da un rato; a quien no, se le guarda el sitio
			var gone: Array = miss.filter(func(p): return not Game.others.has(p) or not Game.online(p) or Time.get_ticks_msec() > until)
			l.text = Lang.x("Esperando a que entre %s...") % ", ".join(miss.map(func(p): return str(s.looks.get(s.names[p], {}).get("name", s.names[p]))))
			for p in gone:
				var k := Sitter.new()
				add_child(k)
				sitters.append(k)
				hub.sitters[p] = k
				if not await k.take_seat(str(s.names[p]), t):
					await fail.call(Lang.x("No se puede cargar: %s") % k.error)
					return
			await get_tree().create_timer(.7).timeout
	var xt: Control = load("res://src/xtable.gd").new()
	xt.m = m
	xt.online = far
	xt.know(s.deck)
	for q in s.get("riv", []):
		xt.expect(q)
	xt.mats = s.looks
	xt.save_info = {"pid": s.pid, "names": s.names, "looks": s.looks, "deck": s.deck, "riv": s.get("riv", []), "online": far}
	xt.round_from(s.get("rounds"))
	UI.close(v)
	_enter(xt, m)
	if not await m.start():
		_say_error("El motor no ha podido empezar: %s" % m.error)
		return
	# la mesa nueva se guarda con su propio número
	Saves.drop(s.id)

func _enter(t: Control, m: Motor) -> void:
	_swap(t, "xtable")
	t.leave.connect(func():
		m.tell("matchQuit", [m.game, ""])
		await get_tree().create_timer(1.0).timeout
		m.queue_free()
		if hub:
			hub.queue_free()
			hub = null
		if Net.room != "" and not Net.local:
			Game.set_me({"ready": false})
			lobby()
		else:
			home())

func _say_error(t: String) -> void:
	Motor.note(t)
	var e := UI.dialog(self, "No se puede empezar", 480)
	var l := UI.label(t, 18)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	e.add_child(l)

func _get_engine(then: Callable, old := Callable()) -> void:
	var v := UI.dialog(self, "Falta el motor de reglas", 480)
	var l := UI.label("Es XMage, el que hace que cada carta cumpla sus reglas. Son unos 140 MB y se descarga una sola vez.", 18)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	var b := UI.button("Descargar", func(): pass, true)
	v.add_child(b)
	if old.is_valid():
		v.add_child(UI.button("Jugar sin motor, en la mesa de antes", func():
			UI.close(v)
			old.call()))
	b.pressed.connect(func():
		b.disabled = true
		var e := await Motor.install(func(t, k): if is_instance_valid(l): l.text = "%s  %d %%" % [t, int(k * 100)])
		if not is_instance_valid(v):
			return
		if e != "":
			l.text = e
			b.disabled = false
			return
		UI.close(v)
		then.call())

# --- el que entra en la sala de otro
var _going := ""

func _net_engine(from: String, q: Dictionary) -> void:
	if str(q.get("k", "")) != "me":
		return
	if q.get("a", "") == "ven" and str(q.get("to", "")) == Net.pid and _going != str(q.tid) and not Motor.busy:
		_going = str(q.tid)
		_join_engine(from, q)
	elif q.get("a", "") == "no":
		_going = ""
	elif q.get("a", "") == "guardada" and kind == "xtable" and screen.online and screen.m.cable:
		screen.over = true
		var host := Game.pname(from)
		screen.leave.emit()
		await get_tree().create_timer(1.4).timeout
		var v := UI.dialog(self, "Partida guardada", 460)
		var l := UI.label(Lang.x("%s ha guardado la partida. Para seguir otro día, entrad en la sala que cree.") % host, 18)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
	elif q.get("a", "") == "arte" and kind == "xtable":
		screen.by_hand.learn(q.get("one"))
		# quien vuelva a entrar también tiene que verla
		if hub:
			if not hub.call.has("arts"):
				hub.call["arts"] = []
			hub.call.arts.append(q.get("one"))
	elif q.get("a", "") == "inf" and str(q.get("to", "")) == Net.pid and _reports < 40:
		_reports += 1
		Motor.note("De %s, con la %s\n%s" % [Game.pname(from), str(q.get("v", "")).left(20), str(q.get("t", "")).left(30000)])

var _reports := 0

func _join_engine(from: String, q: Dictionary) -> void:
	var mine: Dictionary = Game.deck.duplicate(true)
	var who := str(q.names.get(Net.pid, ""))
	if q.get("save", false) and not mine.has("cards"):
		mine = {"name": "", "cards": []}
	if who == "" or not mine.has("cards"):
		_going = ""
		return
	var v := UI.dialog(self, "Entrando en la partida", 480, false)
	var l := UI.label("Conectando con el motor de la sala...", 18, UI.SOFT)
	v.add_child(l)
	var m := Motor.new()
	add_child(m)
	var fail := func(t: String):
		UI.close(v)
		m.queue_free()
		_going = ""
		_say_error(t)
	if not await m.open_far(from):
		fail.call("No contesta el ordenador de quien lleva la sala.")
		return
	if not await m.login(who):
		fail.call("El motor no deja entrar: %s" % m.error)
		return
	m.table_id = str(q.tid)
	var t: Control = load("res://src/xtable.gd").new()
	t.m = m
	t.online = true
	t.know(mine)
	t.mats = q.looks
	t.round_from(q.get("rounds"))
	for one in q.get("arts", []) if q.get("arts") is Array else []:
		t.by_hand.arts[str(one.get("o", {}).get("nombre", ""))] = one
	# puede que la partida ya vaya por la mitad: entonces solo se vuelve a entrar
	if str(q.get("gid", "")) == "" and q.get("save", false):
		if await m.ask("gameSit", [str(q.tid), ""], 90) != true:
			t.free()
			fail.call(Lang.x("No se puede cargar: %s") % m.error)
			return
	elif str(q.get("gid", "")) == "":
		l.text = "Leyendo tu mazo..."
		await Motor.fill(mine)
		if not await m.sit(who, false, await m.ready_deck(mine)):
			t.free()
			fail.call(Lang.x("XMage aún no tiene estas cartas de tu mazo: %s") % ", ".join(m.lack) if m.lack.size() > 0 else "El motor no acepta tu mazo: %s" % m.error)
			return
	UI.close(v)
	t.leave.connect(func(): _going = "")
	_enter(t, m)
	if str(q.get("gid", "")) != "":
		t._take("START_GAME", {"gameId": q.gid})

static func _lead(d: Dictionary) -> String:
	for c in d.cards:
		if c.get("cmd", false):
			return c.id
	return ""

func start_solo(mine: Dictionary, riv: Array, b: int, pace: float) -> void:
	Net.pace = pace
	Game.solo(riv, b)
	Game.set_deck(mine)
	Game.set_me({"mode": Game.profile.get("mode", "ayudas"), "ready": true})
	for i in 200:
		await get_tree().process_frame
		if Game.others.size() >= riv.size():
			break
	Game.start_game()

# ---------------------------------------------------------------- cuentas

## Quién juega. Cada persona tiene sus mazos, su tapete, su reverso y sus partidas.
func people() -> void:
	var cc := CenterContainer.new()
	_swap(cc, "people")
	var v := _col(34)
	cc.add_child(v)
	var all := Game.accounts()
	var t := UI.label("¿Quién juega?" if all.size() > 0 else "Reuniones Mágicas", 60, UI.TEXT, UI.display)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	if all.is_empty():
		var s := UI.label("Commander con tus amigos, cada uno desde su casa.", 21, UI.SOFT)
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(s)
	var g := HFlowContainer.new()
	g.alignment = FlowContainer.ALIGNMENT_CENTER
	g.add_theme_constant_override("h_separation", 26)
	g.add_theme_constant_override("v_separation", 26)
	g.custom_minimum_size.x = minf(1080, 206 * (all.size() + 1))
	v.add_child(g)
	for a in all:
		var b := _person(a.name if a.name != "" else "Sin nombre", "1 mazo" if a.decks == 1 else "%d mazos" % a.decks, a.art)
		b.pressed.connect(func():
			Game.open_account(a.id)
			home())
		b.gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
				UI.menu(self, [["Borrar esta cuenta", func(): _ask_delete(a)]], get_global_mouse_position()))
		g.add_child(b)
	var n := _person("Cuenta nueva", "Solo pide un nombre", "+")
	n.pressed.connect(func():
		UI.ask_text(self, "¿Cómo te llamas?", "", "Crear cuenta", func(x: String):
			x = _clean_name(x)
			if x != "":
				Game.create_account(x)
				Game.profile["lang"] = Lang.now
				Game.profile.cards = Lang.now
				Game.save_profile()
				home()))
	g.add_child(n)
	var lo := OptionButton.new()
	for k in Lang.LIST:
		lo.add_item(k[1])
		if k[0] == Lang.now:
			lo.select(lo.item_count - 1)
	lo.size_flags_horizontal = SIZE_SHRINK_CENTER
	lo.item_selected.connect(func(i):
		Lang.use(Lang.LIST[i][0])
		people())
	v.add_child(lo)
	if all.size() > 0:
		var h := UI.label("Las cuentas se guardan en este ordenador. Clic derecho para borrar una.", 16, UI.SOFT)
		h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(h)

func _person(n: String, sub: String, art: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(180, 218)
	b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("hover", UI.box(Color(UI.RAISED, 0.7), 2))
	b.add_theme_stylebox_override("pressed", UI.box(Color(UI.PANEL, 0.8), 2))
	var a := Avatar.new(n, art)
	a.position = Vector2(26, 14)
	a.size = Vector2(128, 128)
	b.add_child(a)
	for k in [[n, 22, UI.TEXT, UI.bold, 152], [sub, 16, UI.SOFT, UI.body, 182]]:
		var l := UI.label(k[0], k[1], k[2], k[3])
		l.position = Vector2(4, k[4])
		l.size = Vector2(172, 28)
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_child(l)
	return b

func _ask_delete(a: Dictionary) -> void:
	var v := UI.dialog(self, "Borrar la cuenta de " + a.name, 460)
	v.add_child(UI.label("Se borran sus %d mazos guardados y su tapete.\nNo se puede deshacer." % a.decks, 18, UI.SOFT))
	v.add_child(UI.button("Borrar la cuenta", func():
		Game.delete_account(a.id)
		people()
		UI.close(v)))

func _gap(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	return c

func _deck_list(pick: Callable, tall := 112, over := Callable()) -> Control:
	var decks := Cards.list_decks()
	if decks.is_empty():
		var e := UI.label("Aún no tienes ninguno. Pulsa Añadir mazo y pega el enlace\nde Moxfield o Archidekt.", 20, UI.SOFT)
		var v0 := _col(40)
		v0.add_child(e)
		var c := CenterContainer.new()
		c.size_flags_vertical = SIZE_EXPAND_FILL
		v0.size_flags_vertical = SIZE_EXPAND_FILL
		v0.add_child(c)
		var im := TextureRect.new()
		im.texture = UI.back()
		im.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		im.custom_minimum_size = Vector2(330, 330 * CardView.RATIO)
		im.material = UI.rounded_shader()
		c.add_child(im)
		return v0
	var box := _col(8)
	box.size_flags_vertical = SIZE_EXPAND_FILL
	var q := LineEdit.new()
	q.placeholder_text = "Buscar por mazo, comandante, carta o dueño"
	q.clear_button_enabled = true
	if decks.size() > 3:
		box.add_child(q)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(sc)
	var v := GridContainer.new()
	v.columns = 2
	v.add_theme_constant_override("h_separation", 12)
	v.add_theme_constant_override("v_separation", 12)
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	sc.add_child(v)
	var fill := func(t: String):
		for c in v.get_children():
			c.queue_free()
		var l := Cards.search_decks(t)
		for d in l:
			v.add_child(_deck_tile(d[0], pick, d[1], tall, over))
		if l.is_empty():
			v.add_child(UI.label("Ningún mazo guardado tiene eso.", 18, UI.SOFT))
	q.text_changed.connect(fill)
	fill.call("")
	return box

func _deck_tile(d: Dictionary, pick: Callable, why: String, tall: int, over: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(200, tall)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.clip_contents = true
	b.pressed.connect(func(): pick.call(d))
	for k in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(k, UI.box(Color(UI.DEEP, 0.6), 2))
	var cmd := ""
	var names: Array = []
	var n := 0
	var ci := {}
	for c in d.cards:
		n += c.q
		if c.cmd:
			if cmd == "":
				cmd = c.id
			names.append(Cards.display_name(c.id, c.n))
			for x in Cards.db.get(c.id, {}).get("ci", []):
				ci[x] = true
	var art := TextureRect.new()
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.mouse_filter = MOUSE_FILTER_IGNORE
	art.set_anchors_preset(PRESET_FULL_RECT)
	var sm := ShaderMaterial.new()
	sm.shader = Tile.shader()
	sm.set_shader_parameter("deep", UI.DEEP)
	sm.set_shader_parameter("glow", UI.LIGHT)
	art.material = sm
	art.resized.connect(func(): sm.set_shader_parameter("box", art.size))
	if cmd != "":
		art.texture = Cards.image(cmd, 0, "art")
		var up := func(k: String):
			if k.begins_with(cmd) and k.ends_with("art"):
				art.texture = Cards.image(cmd, 0, "art")
		Cards.image_ready.connect(up)
		art.tree_exiting.connect(func(): if Cards.image_ready.is_connected(up): Cards.image_ready.disconnect(up))
	b.add_child(art)
	var lvl := Level.measure(d)
	var line := "Nivel %s, bracket %d. %s" % [Level.num(lvl.lv), lvl.b, " y ".join(names) if names.size() > 0 else "Sin comandante"]
	if n != 100:
		line += ", %d cartas" % n
	if d.get("by", "") != "":
		line += ", de " + d.by
	var y := -62
	for k in [[d.name, 22 if tall > 140 else 19, UI.TEXT, UI.bold], [why if why != "" else line, 16 if tall > 140 else 15, UI.LIGHT if why != "" else UI.SOFT.lightened(0.2), UI.body]]:
		var a := UI.label(k[0], k[1], k[2], k[3])
		a.anchor_top = 1
		a.anchor_bottom = 1
		a.anchor_right = 1
		a.offset_left = 14
		a.offset_right = -12
		a.offset_top = y
		a.offset_bottom = y + 30
		a.clip_text = true
		a.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.add_child(a)
		y += 28
	var t := Tile.new()
	t.cols = UI.ci_syms(ci.keys())
	t.deck = d.name
	t.home = over.is_valid()
	t.set_anchors_preset(PRESET_FULL_RECT)
	b.add_child(t)
	b.mouse_entered.connect(func():
		sm.set_shader_parameter("lit", 1.0)
		if over.is_valid() and cmd != "":
			over.call(cmd))
	b.mouse_exited.connect(func(): sm.set_shader_parameter("lit", 0.0))
	return b

# ---------------------------------------------------------------- mazos

func deck_editor(d: Dictionary, done: Callable) -> void:
	var v := UI.dialog(self, "Añadir mazo" if d.is_empty() else d.name, 980)
	if not d.is_empty():
		_deck_review(v, d, done)
		return
	v.add_child(UI.label("Pega el enlace de tu mazo o de tu perfil de Moxfield. También vale Archidekt.", 19, UI.SOFT))
	var row := _row()
	v.add_child(row)
	var link := LineEdit.new()
	link.placeholder_text = "https://moxfield.com/decks/..."
	link.size_flags_horizontal = SIZE_EXPAND_FILL
	link.custom_minimum_size.y = 48
	row.add_child(link)
	var b := UI.button("Importar", func(): pass, true)
	row.add_child(b)
	var msg := UI.label("", 18, UI.SOFT)
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(msg)
	var es := OptionButton.new()
	for k in Lang.LIST:
		es.add_item(k[2])
		if k[0] == Game.profile.cards:
			es.select(es.item_count - 1)
	es.size_flags_horizontal = SIZE_SHRINK_BEGIN
	es.item_selected.connect(func(i):
		Game.profile.cards = Lang.LIST[i][0]
		Game.save_profile())
	v.add_child(es)
	var t := TextEdit.new()
	t.custom_minimum_size = Vector2(980, 330)
	t.placeholder_text = "Una carta por línea:\n1 Sol Ring\n1 Command Tower\n30 Forest"
	t.visible = false
	var alt := UI.button("Prefiero pegar la lista de cartas", func(): pass)
	alt.pressed.connect(func():
		t.visible = true
		alt.visible = false
		t.grab_focus())
	v.add_child(alt)
	v.add_child(t)
	var fail := func(x: String):
		msg.text = x
		msg.add_theme_color_override("font_color", UI.DANGER)
	var say := func(x: String):
		if is_instance_valid(msg):
			msg.text = x
			msg.add_theme_color_override("font_color", UI.SOFT)
	var go := func(_x = null):
		if b.disabled:
			return
		var text: String = link.text if link.text.strip_edges() != "" else t.text
		var k := Cards.link_kind(text)
		b.disabled = true
		var res := {}
		var meta := {}
		if k[0] == "perfil":
			say.call("Mirando los mazos de %s..." % k[1])
			var pr := await Cards.read_profile(k[1])
			if not is_instance_valid(b):
				return
			b.disabled = false
			if pr.has("error"):
				fail.call(pr.error)
				return
			UI.close(v)
			_profile_pick(k[1], pr.decks, done)
			return
		if k[0] != "":
			say.call("Leyendo el mazo...")
			meta = await Cards.read_link(k[0], k[1])
			res = meta if meta.has("error") else await Cards.resolve_rows(meta.rows, Game.profile.cards, say)
		else:
			res = await Cards.resolve(text, Game.profile.cards, say)
		if not is_instance_valid(b):
			return
		b.disabled = false
		if res.has("error"):
			fail.call(res.error)
			return
		var d2 := _finish(res, meta)
		UI.close(v)
		_deck_review(UI.dialog(self, d2.name, 980), d2, done)
	b.pressed.connect(go)
	link.text_submitted.connect(go)
	link.text_changed.connect(func(x: String):
		if Cards.link_kind(x)[0] != "" and x.length() > 24:
			go.call())
	link.grab_focus()
	var clip := "" if OS.has_environment("MESA_TEST") else DisplayServer.clipboard_get()
	if Cards.link_kind(clip)[0] != "":
		link.text = clip.strip_edges()
		link.select_all()
		say.call("He puesto el enlace que tenías copiado. Pulsa Importar.")

## Da nombre y comandante a un mazo recién leído.
func _finish(res: Dictionary, meta: Dictionary) -> Dictionary:
	var cmds: Array = res.cards.filter(func(c): return c.cmd)
	if cmds.is_empty():
		var can: Array = res.cards.filter(func(c): return Cards.can_command(c.id))
		if can.size() == 1:
			can[0].cmd = true
			cmds = can
	var nm: String = str(meta.get("name", "")).strip_edges()
	if nm == "":
		nm = Cards.display_name(cmds[0].id, cmds[0].n) if cmds.size() > 0 else "Mazo nuevo"
	return {"name": nm.left(60), "by": meta.get("by", ""), "src": meta.get("src", ""), "cards": res.cards, "missing": res.missing, "new": true}

func _profile_pick(user: String, decks: Array, done: Callable) -> void:
	var v := UI.dialog(self, "Mazos de " + user, 760)
	v.add_child(UI.label("Quita los que no quieras. Se guardan en tu PC y no vuelves a necesitar la web.", 17, UI.SOFT))
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(760, 420)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var col := _col(4)
	sc.add_child(col)
	var ticks: Array = []
	for d in decks:
		var c := CheckBox.new()
		c.text = d.name
		c.button_pressed = true
		col.add_child(c)
		ticks.append(c)
	var msg := UI.label("", 18, UI.SOFT)
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(msg)
	var h := _row()
	v.add_child(h)
	var b := UI.button("Importar", func(): pass, true)
	h.add_child(b)
	h.add_child(UI.button("Marcar o quitar todos", func():
		var on: bool = not ticks.all(func(c): return c.button_pressed)
		for c in ticks:
			c.button_pressed = on))
	b.pressed.connect(func():
		b.disabled = true
		var n := 0
		var bad: Array = []
		var pick: Array = []
		for i in decks.size():
			if ticks[i].button_pressed:
				pick.append(decks[i])
		for i in pick.size():
			if not is_instance_valid(msg):
				return
			msg.text = "%d de %d: %s" % [i + 1, pick.size(), pick[i].name]
			var began := Time.get_ticks_msec()
			var meta := await Cards.read_link("moxfield", pick[i].id)
			var res: Dictionary = meta if meta.has("error") else await Cards.resolve_rows(meta.rows, Game.profile.cards, func(_x): pass)
			if res.has("error"):
				bad.append(pick[i].name)
				if n == 0 and bad.size() >= 2:
					if is_instance_valid(msg):
						msg.text = res.error
						b.disabled = false
					return
			else:
				var d := _finish(res, meta)
				_store(d)
				n += 1
			# a Moxfield se le pide un mazo por segundo como mucho
			var rest := 1.0 - (Time.get_ticks_msec() - began) / 1000.0
			if rest > 0:
				await get_tree().create_timer(rest).timeout
		if is_instance_valid(v):
			UI.close(v)
			done.call({})
			var w := UI.dialog(self, "%d mazos guardados" % n if n != 1 else "Un mazo guardado", 520)
			w.add_child(UI.label("No se han podido leer: " + ", ".join(bad) if bad.size() > 0 else "Las imágenes se siguen descargando mientras tengas el juego abierto.", 17, UI.SOFT)))

func _store(d: Dictionary) -> Dictionary:
	var nd := {"name": d.name, "by": d.get("by", ""), "src": d.get("src", ""), "cards": d.cards}
	for k in ["groups", "bracket"]:
		if d.has(k):
			nd[k] = d[k]
	# mismo enlace: se actualiza; otro mazo con igual nombre: no se pisa
	for o in Cards.list_decks():
		if nd.src != "" and o.get("src", "") == nd.src and o.name != nd.name:
			DirAccess.remove_absolute(Cards.deck_path(o.name))
		elif o.name == nd.name and o.get("src", "") != nd.src and d.get("new", false):
			nd.name += " (2)"
	Cards.save_deck(nd)
	Cards.preload_deck(nd.cards)
	return nd

func _offered(from: String, d: Dictionary) -> void:
	for c in d.cards:
		if not c is Dictionary or not c.has_all(["id", "n", "q", "cmd"]):
			return
		c.q = int(c.q)
		Cards.get_card(c.id)
	var v := UI.dialog(self, "%s te pasa un mazo" % Game.pname(from), 460)
	v.add_child(UI.label(str(d.name), 22, UI.TEXT, UI.bold))
	var h := _row()
	v.add_child(h)
	h.add_child(UI.button("Guardarlo", func():
		UI.close(v)
		if d.get("by", "") == "":
			d["by"] = Game.pname(from)
		d["new"] = true
		_store(d)
		if kind == "lobby":
			lobby()
		elif kind == "home":
			home(), true))
	h.add_child(UI.button("No, gracias", func(): UI.close(v)))

func _deck_review(v: VBoxContainer, d: Dictionary, done: Callable) -> void:
	var miss: Array = d.get("missing", [])
	if miss.size() > 0:
		var l := UI.label("No he encontrado: " + ", ".join(miss), 17, UI.DANGER)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
	var warn := UI.label("", 17, UI.LIGHT)
	warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(warn)
	var lv := UI.label("", 17, UI.TEXT)
	lv.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lv.custom_minimum_size.x = 980
	var lh := _row()
	v.add_child(lh)
	var lt := UI.label("", 24, UI.LIGHT, UI.display)
	lt.size_flags_horizontal = SIZE_EXPAND_FILL
	lh.add_child(lt)
	var lo := OptionButton.new()
	lo.add_item("Bracket calculado")
	for i in range(1, 6):
		lo.add_item("Ponerlo en %d, %s" % [i, Level.NAMES[i]])
	lo.select(int(d.get("bracket", 0)))
	lh.add_child(lo)
	var gauge := LevelView.new()
	v.add_child(gauge)
	v.add_child(lv)
	var weigh := func():
		var m := Level.measure(d)
		lt.text = Level.title(m.b) + (" (puesto por ti; calculado %d)" % m.est if m.set else "")
		gauge.show_level(m)
		lv.text = "\n".join(m.why) + "\n" + Level.stats_line(m)
	lo.item_selected.connect(func(i):
		d["bracket"] = i
		weigh.call())
	v.add_child(UI.label("Pulsa una criatura legendaria para marcarla o quitarla como comandante.", 17, UI.SOFT))
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(980, 300)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var g := GridContainer.new()
	g.columns = 8
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	sc.add_child(g)
	var fill := func():
		weigh.call()
		var w := Cards.check(d.cards)
		warn.text = "\n".join(w) if w.size() > 0 else "Mazo correcto: 100 cartas y todo en sus colores."
		warn.add_theme_color_override("font_color", UI.LIGHT if w.size() > 0 else UI.MANA["G"].lightened(0.2))
		for c in g.get_children():
			c.queue_free()
		var l: Array = d.cards.duplicate()
		l.sort_custom(func(a, b):
			var ka := (0 if a.cmd else (1 if Cards.can_command(a.id) else 2))
			var kb := (0 if b.cmd else (1 if Cards.can_command(b.id) else 2))
			return ka < kb if ka != kb else a.n < b.n)
		for c in l:
			var o := Button.new()
			o.flat = true
			o.custom_minimum_size = Vector2(112, 112 * CardView.RATIO)
			var cv := CardView.new()
			cv.mouse_filter = MOUSE_FILTER_IGNORE
			o.add_child(cv)
			g.add_child(o)
			cv.selected = c.cmd
			cv.setup({"s": c.id, "n": c.n}, "", "deck")
			cv.place(Vector2.ZERO, o.custom_minimum_size, 0, false)
			o.tooltip_text = Cards.display_name(c.id, c.n) + (" (comandante)" if c.cmd else "")
			if c.q > 1:
				var q := UI.label("x%d" % c.q, 20, UI.TEXT, UI.bold)
				q.add_theme_stylebox_override("normal", UI.box(UI.TABLE.darkened(0.3), 4, 6))
				q.position = Vector2(6, 112 * CardView.RATIO - 38)
				o.add_child(q)
			if Cards.can_command(c.id) or c.cmd:
				o.pressed.connect(func():
					c.cmd = not c.cmd
					v.get_meta("fill").call())
	v.set_meta("fill", fill)
	fill.call()
	var h := _row()
	v.add_child(h)
	h.add_child(UI.button("Editar las cartas", func():
		UI.close(v)
		brew(d)))
	h.add_child(UI.button("Guardar mazo", func():
		var nd := _store(d)
		UI.close(v)
		done.call(nd), true))
	if not d.get("new", false):
		if d.get("src", "") != "":
			h.add_child(UI.button("Actualizar desde la web", func():
				var k := Cards.link_kind(d.src)
				warn.text = "Leyendo el mazo..."
				var meta := await Cards.read_link(k[0], k[1])
				var res: Dictionary = meta if meta.has("error") else await Cards.resolve_rows(meta.rows, Game.profile.cards, func(_x): pass)
				if not is_instance_valid(warn):
					return
				if res.has("error"):
					warn.text = res.error
					warn.add_theme_color_override("font_color", UI.DANGER)
					return
				var nd := _finish(res, meta)
				nd.new = false
				_store(nd)
				d.cards = nd.cards
				fill.call()))
		h.add_child(UI.button("Borrar mazo", func():
			DirAccess.remove_absolute(Cards.deck_path(d.name))
			UI.close(v)
			done.call({})))

# ---------------------------------------------------------------- sala

func lobby() -> void:
	if OS.get_memory_info().get("physical", 0) > 7 << 30:
		Motor.warm()
	joined_at = Game.now()
	var m := _margin(36)
	_swap(m, "lobby")
	var h := _row(40)
	m.add_child(h)
	var seats := Seats.new()
	seats.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(seats)
	var r := _col(10)
	r.custom_minimum_size.x = 600
	h.add_child(r)
	var top := _row()
	r.add_child(top)
	top.add_child(UI.button("Copiar código", func(): DisplayServer.clipboard_set(Net.pretty_code(Net.room))))
	var st := UI.label("", 17, UI.SOFT)
	st.size_flags_horizontal = SIZE_EXPAND_FILL
	st.clip_text = true
	top.add_child(st)
	top.add_child(UI.button("Salir de la sala", func():
		resume = {}
		Game.leave_room()
		home()))
	r.add_child(UI.label("¿Cómo quieres jugar?", 26, UI.TEXT, UI.display))
	var modes := _row()
	r.add_child(modes)
	var mb := {}
	for k in [["auto", "Automática", "Endereza y roba sola. Al lanzar te\npregunta con qué pagas, y hace los\ntriggers que entiende."], ["ayudas", "Mesa con avisos", "Igual que la manual, pero si se te pasa\nun trigger, esa carta lleva un ! amarillo\ndurante el turno. Solo lo ves tú."], ["manual", "Mesa manual", "Nada pasa solo: giras, robas y\nllevas las cuentas tú, como en\nuna mesa de verdad."]]:
		var b := Button.new()
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 172
		var a := UI.label(k[1], 21, UI.TEXT, UI.bold)
		a.position = Vector2(16, 10)
		b.add_child(a)
		var e := UI.label(Lang.x(k[2]).replace("\n", " "), 14, UI.SOFT)
		e.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		e.set_anchors_preset(Control.PRESET_FULL_RECT)
		e.offset_left = 14
		e.offset_right = -10
		e.offset_top = 40
		b.clip_contents = true
		b.add_child(e)
		b.pressed.connect(func():
			Game.profile["mode"] = k[0]
			Game.save_profile()
			Game.set_me({"mode": k[0]}))
		modes.add_child(b)
		mb[k[0]] = [b, a, e]
	r.add_child(UI.label("Cada uno elige la suya, y se puede cambiar durante la partida.", 16, UI.SOFT))
	var dh := _row()
	r.add_child(dh)
	var dt := UI.label("¿Con qué mazo?", 26, UI.TEXT, UI.display)
	dt.size_flags_horizontal = SIZE_EXPAND_FILL
	dh.add_child(dt)
	var use := func(d: Dictionary):
		if d.has("cards"):
			Game.set_deck(d)
		lobby()
	dh.add_child(UI.button("Pasar un mazo", func():
		var it: Array = []
		for d in Cards.list_decks().slice(0, 40):
			it.append([d.name, func(): Game.share_deck(d)])
		if it.is_empty():
			it.append(["No tienes mazos guardados", Callable()])
		UI.menu(self, it, get_global_mouse_position())))
	dh.add_child(UI.button("Añadir mazo", func(): deck_editor({}, use)))
	var decks := _deck_list(func(d):
		Game.set_me({"ready": false})
		Game.set_deck(d)
		get_tree().call_group("mazo", "queue_redraw"))
	decks.size_flags_vertical = SIZE_EXPAND_FILL
	r.add_child(decks)
	var ready := UI.button("Estoy listo", func(): Game.set_me({"ready": not Game.me.ready}), true)
	ready.custom_minimum_size.y = 48
	r.add_child(ready)
	var bots := _row()
	r.add_child(bots)
	bots.add_child(UI.button("Rellenar huecos con bots...", func(): bot_dialog()))
	var fewer := UI.button("Quitar un bot", func():
		if Net.peers.size() > 0:
			Game.drop_bot(Net.peers.keys()[-1]))
	bots.add_child(fewer)
	var start := UI.button("Empezar la partida", func():
		if resume.size() > 0:
			load_game(resume)
		else:
			host_engine(), true)
	if resume.size() > 0:
		start.text = Lang.x("Continuar la partida guardada, turno %d") % int(resume.get("round", resume.turn))
		var wait := UI.label(Lang.x("Jugaban: %s. Pásales el código. Si alguien no viene, su sitio pasa turno hasta que entre.") % ", ".join(resume.get("who", []).map(func(w): return w[0])), 16, UI.SOFT)
		wait.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		r.add_child(wait)
	start.custom_minimum_size.y = 52
	r.add_child(start)
	var by_hand := UI.button("Empezar con la mesa de siempre, sin motor", Game.start_game)
	r.add_child(by_hand)
	var why := UI.label("", 16, UI.SOFT)
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.add_child(why)
	var chosen: String = Game.profile.get("mode", "")
	if Game.me.gid == "" and Game.me.mode != chosen:
		Game.me.mode = chosen
	var upd := func():
		if not is_instance_valid(st) or Net.room == "":
			return
		var on := Net.online()
		st.text = "Conectado" if on > 0 else "Conectando..."
		if on == 0 and Game.now() - joined_at > 15:
			st.text = "Sin conexión. ¿Tienes internet?"
		for k in mb:
			var s: bool = Game.me.mode == k
			mb[k][0].add_theme_stylebox_override("normal", UI.box(UI.RAISED if s else Color(UI.PANEL, 0.85), 2, 16, 2 if s else 1, UI.LIGHT if s else Color(UI.LINE, 0.6)))
			mb[k][0].add_theme_stylebox_override("hover", UI.box(UI.RAISED, 2, 16, 2 if s else 1, UI.LIGHT if s else UI.LINE))
		dt.text = "Mazo: " + Game.me.deck if Game.me.deck != "" else "¿Con qué mazo?"
		ready.disabled = Game.me.deck == "" or Game.me.mode == ""
		ready.text = "Aún no estoy listo" if Game.me.ready else "Estoy listo"
		var ps: Array = Game.players().filter(func(p): return Game.online(p))
		var wait: Array = ps.filter(func(p): return not Game.state(p).get("ready", false)).map(func(p): return "ti" if p == Game.pid else Game.pname(p))
		start.visible = Game.is_host() and not Game.table.on
		bots.visible = start.visible
		bots.get_child(0).disabled = ps.size() >= MOST or on == 0
		fewer.visible = Net.peers.size() > 0
		start.disabled = wait.size() > 0 or on == 0 or ps.size() < 2
		by_hand.visible = start.visible
		by_hand.disabled = wait.size() > 0 or on == 0
		if resume.size() > 0:
			start.disabled = on == 0
			by_hand.visible = false
			bots.visible = false
			var here: Array = ps.filter(func(p): return resume.names.has(p)).map(func(p): return Game.pname(p))
			why.text = Lang.x("Han llegado %d de %d: %s.") % [here.size(), resume.names.size(), ", ".join(here)]
			return
		if Game.me.mode == "":
			why.text = "Elige cómo quieres jugar."
		elif Game.me.deck == "":
			why.text = "Elige un mazo."
		elif Game.table.on:
			why.text = "La partida ya ha empezado. Pulsa Estoy listo para sentarte."
		elif wait.size() > 0:
			why.text = "Esperando a " + ", ".join(wait) + "."
		elif not Game.is_host():
			why.text = "Todo listo. Empieza %s cuando quiera." % Game.pname(Game.table.host)
		elif ps.size() == 1:
			why.text = "Estás solo. Puedes empezar para probar el mazo, o esperar a tus amigos."
		elif ps.size() < MOST:
			why.text = "Sois %d. Puedes empezar ya, o esperar a que entre alguien más." % ps.size()
		else:
			why.text = ""
		if ps.size() == 1 and Game.table.host != Game.pid and Game.now() - joined_at > 8:
			why.text = "En esta sala no hay nadie. Comprueba el código o espera a que entren."
	var tm := Timer.new()
	tm.wait_time = 0.3
	tm.autostart = true
	tm.timeout.connect(upd)
	m.add_child(tm)
	upd.call()
