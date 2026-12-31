extends Control
## La partida: rivales arriba, turno en medio, tu tapete y tu mano abajo.

signal leave

const SIDE := 318.0
const BAR := 48.0

var boards := {}
var shown_big := ""
var focus_pid := ""       # mesa fijada en grande; vacío = la del jugador activo
var view_btn: Button
var pause_btn: Button
var told := false
var selection: Array = []
var hovered: CardView
var quick := VBoxContainer.new()
var hand_box := Control.new()
var hand := {}
var hand_drop := Control.new()
var bar := HBoxContainer.new()
var bar_bg := Panel.new()
var side_bg := Panel.new()
var phase_btns: Array = []
var turn_label: Label
var pass_btn: Button
var side := VBoxContainer.new()
var big: CardView
var big_face := 0
var log_box := RichTextLabel.new()
var chat := LineEdit.new()
var arrows := Control.new()
var arrow_list: Array = []
var glows: Array = []     # [uid, hasta, color, nombre]
var toast := Label.new()
var toast_t := 0.0
var browser := {}
var chime: AudioStreamPlayer
var status: Label
var _rx := RegEx.create_from_string("\\[\\[([^|\\]]*)\\|([^\\]]*)\\]\\]")

var easy_btn: Button
var mana := ManaView.new()
var pile: StackView
var seen_log := false

func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	var bb := UI.box(Color(UI.DEEP, 0.9), 3, 10, 1, Color(UI.LINE, 0.6))
	bar_bg.add_theme_stylebox_override("panel", bb)
	add_child(bar_bg)
	var sb := UI.box(Color(UI.DEEP, 0.86), 3, 0, 1, Color(UI.LINE, 0.6))
	side_bg.add_theme_stylebox_override("panel", sb)
	side_bg.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(side_bg)
	add_child(bar)
	bar.add_theme_constant_override("separation", 4)
	turn_label = UI.label("", 18, UI.LIGHT, UI.bold)
	turn_label.custom_minimum_size.x = 210
	turn_label.clip_text = true
	turn_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bar.add_child(turn_label)
	for i in Game.PHASES.size():
		var b := UI.button(Game.PHASES[i], func(): Game.set_phase(i))
		_slim(b)
		phase_btns.append(b)
		bar.add_child(b)
	pass_btn = UI.button("Pasar turno", end_turn, true)
	pass_btn.focus_mode = FOCUS_NONE
	bar.add_child(pass_btn)
	var sp := Control.new()
	sp.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.add_child(sp)
	if Net.local:
		pause_btn = UI.button("Pausar IA", _pause)
		_slim(pause_btn)
		bar.add_child(pause_btn)
	easy_btn = UI.button("No respondo", _toggle_easy)
	_slim(easy_btn)
	easy_btn.tooltip_text = "Acepta todo lo que lancen los demás hasta que te toque. Se pone solo si no tienes con qué responder. Otro clic lo quita (tecla N)"
	bar.add_child(easy_btn)
	for x in [["Fichas", token_dialog], ["Dados", dice_menu], ["Menú", main_menu]]:
		var b := UI.button(x[0], x[1])
		_slim(b)
		bar.add_child(b)

	hand_drop.set_script(preload("res://src/hand_drop.gd"))
	add_child(hand_drop)
	hand_box.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(hand_box)
	sort_btn = UI.button("Ordenar", _sort_hand)
	_slim(sort_btn)
	sort_btn.add_theme_stylebox_override("normal", UI.box(UI.RAISED, 5, 10))
	sort_btn.tooltip_text = "Ordena tu mano de un clic (tecla O). Con clic derecho eliges cómo y si quieres que se ordene sola al robar"
	sort_btn.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
			_sort_menu())
	add_child(sort_btn)

	view_btn = UI.button("", _view_menu)
	view_btn.focus_mode = FOCUS_NONE
	view_btn.tooltip_text = "Qué mesa se ve en grande (tecla V: la tuya o la del turno)"
	view_btn.add_theme_font_size_override("font_size", 15)
	view_btn.add_theme_stylebox_override("normal", UI.key(Color(UI.PANEL, 0.95), 10, 2))
	add_child(view_btn)
	quick.add_theme_constant_override("separation", 5)
	for q in [["Robar", func(): Game.draw_cards(1), "Tecla D"], ["Enderezar", Game.untap_all, "Tecla U"], ["Deshacer", Game.undo, "Ctrl + Z"]]:
		var b := UI.button(q[0], q[1])
		b.focus_mode = FOCUS_NONE
		b.tooltip_text = q[2]
		b.size_flags_vertical = SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 16)
		for k in ["normal", "hover", "pressed"]:
			var bx := UI.key_down(UI.RAISED, 4) if k == "pressed" else UI.key(UI.RAISED.lightened(0.12) if k == "hover" else UI.RAISED, 4)
			b.add_theme_stylebox_override(k, bx)
		quick.add_child(b)
	add_child(quick)
	add_child(mana)
	pile = StackView.new(self)
	add_child(pile)
	side.add_theme_constant_override("separation", 8)
	add_child(side)
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(SIDE - 23, (SIDE - 23) * CardView.RATIO)
	side.add_child(holder)
	big = CardView.new()
	big.mouse_filter = MOUSE_FILTER_PASS
	big.tooltip_text = "Pulsa F para ver la otra cara"
	holder.add_child(big)
	big.place(Vector2.ZERO, holder.custom_minimum_size, 0, false)
	big.hide_face = true
	holder.modulate.a = 0
	status = UI.label("", 15, UI.SOFT)
	side.add_child(status)
	log_box.bbcode_enabled = true
	log_box.scroll_following = true
	log_box.size_flags_vertical = SIZE_EXPAND_FILL
	log_box.selection_enabled = true
	log_box.focus_mode = FOCUS_NONE
	log_box.meta_hover_started.connect(func(m): preview({"s": str(m), "n": ""}))
	side.add_child(log_box)
	chat.placeholder_text = "Escribe a la mesa y pulsa Intro"
	chat.text_submitted.connect(func(t: String):
		if t.strip_edges() != "":
			Game.say(t.strip_edges().left(400), true)
		chat.clear()
		chat.release_focus())
	side.add_child(chat)

	arrows.set_anchors_preset(PRESET_FULL_RECT)
	arrows.mouse_filter = MOUSE_FILTER_IGNORE
	arrows.draw.connect(_paint_arrows)
	add_child(arrows)
	toast.add_theme_stylebox_override("normal", UI.box(UI.TABLE.darkened(0.35), 6, 18, 1, UI.LINE))
	toast.add_theme_font_size_override("font_size", 20)
	toast.z_index = 30
	toast.visible = false
	toast.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(toast)
	chime = AudioStreamPlayer.new()
	chime.stream = _chime()
	add_child(chime)

	resized.connect(refresh)
	Game.changed.connect(func(_p): refresh())
	Game.table_changed.connect(refresh)
	Game.logged.connect(_log)
	Game.notice.connect(show_toast)
	Game.entering.connect(_entering)
	Game.ordered.connect(_ordered)
	Game.table_changed.connect(_seedborn)
	Game.changed.connect(_easy_check)
	Game.changed.connect(func(p): if p == Game.pid and Game.in_game(): Extra.blessed())
	Game.table_changed.connect(_easy_check)
	var dt := Timer.new()
	dt.wait_time = 0.4
	dt.autostart = true
	dt.timeout.connect(_later_step)
	add_child(dt)
	var rp := Timer.new()
	rp.wait_time = 20.0
	rp.autostart = true
	rp.timeout.connect(Report.look)
	add_child(rp)
	Game.my_turn.connect(func():
		show_toast("Es tu turno")
		if Game.profile.volume:
			chime.play()
		DisplayServer.window_request_attention())
	Game.arrow.connect(func(a):
		arrow_list.append([a.a, a.b, Game.now() + 4.5])
		arrows.queue_redraw())
	Game.glow.connect(func(from: String, u: String):
		glows = glows.filter(func(g): return g[0] != u)
		glows.append([u, Game.now() + 6.0, UI.ci_colors(Game.state(from).get("ci", []))[0].lightened(0.3), Game.pname(from)])
		var f := Game.find_any(u)
		if not f.is_empty() and from != Game.pid:
			preview(f[1])
		arrows.move_to_front()
		arrows.queue_redraw())
	Game.revealed.connect(_revealed)
	Game.asked.connect(_asked)
	Game.commander_gone.connect(_chief)
	Game.starved.connect(_starve)
	Game.quizzed.connect(_quiz)
	Game.attack_closing.connect(_close_attack)
	Watch.updated.connect(_ask_more)
	Watch.updated.connect(refresh)
	for l in Game.log_lines:
		_log(l)
	seen_log = true
	var tm := Timer.new()
	tm.wait_time = 0.4
	tm.autostart = true
	tm.timeout.connect(_auto)
	add_child(tm)
	refresh()

var _easy_no := ""        # turno en el que he dicho que sí quiero responder
var _easy_auto := false   # lo ha puesto el juego, no yo

func _toggle_easy() -> void:
	var on: bool = not Game.me.get("easy", false)
	_easy_auto = false
	_easy_no = "" if on else Game._turn_key()
	Game.set_easy(on)

## Sin nada con lo que responder, no se hace esperar a los demás.
func _easy_check(_p = null) -> void:
	if not Game.in_game() or Net.local or Game.me.mode == "manual" or Game.table.active == Game.pid or Game.me.dead:
		return
	if Game.me.get("hold", false):
		# he dicho que esperen: ya no se pone solo en este turno
		_easy_no = Game._turn_key()
		_easy_auto = false
		return
	var on: bool = Game.me.get("easy", false)
	var can := Rules.can_answer()
	if not on and not can and _easy_no != Game._turn_key():
		_easy_auto = true
		Game.set_easy(true)
		show_toast("No tienes con qué responder: se pasa solo")
	elif on and can and _easy_auto:
		_easy_auto = false
		Game.set_easy(false)

func _slim(b: Button) -> void:
	b.focus_mode = FOCUS_NONE
	for k in ["normal", "hover", "pressed", "disabled"]:
		var c := {"normal": Color.TRANSPARENT, "hover": UI.RAISED, "pressed": UI.RAISED, "disabled": Color.TRANSPARENT}
		b.add_theme_stylebox_override(k, UI.box(c[k], 5, 10))
	b.add_theme_font_size_override("font_size", 16)

func _chime() -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	var d := PackedByteArray()
	var n := 22050
	d.resize(n * 2)
	for i in n:
		var t := i / 22050.0
		var v := sin(TAU * 587.33 * t) * exp(-5.0 * t) * 0.3
		if t > 0.16:
			v += sin(TAU * 880.0 * (t - 0.16)) * exp(-5.0 * (t - 0.16)) * 0.3
		d.encode_s16(i * 2, int(clampf(v, -1, 1) * 20000))
	w.data = d
	return w

func _notification(w: int) -> void:
	if w == NOTIFICATION_DRAG_END and is_inside_tree() and shown_big != "":
		refresh.call_deferred()

func _process(d: float) -> void:
	if toast.visible:
		toast_t -= d
		if toast_t <= 0:
			toast.visible = false
	if glows.size() > 0:
		glows = glows.filter(func(g): return g[1] > Game.now())
		arrows.queue_redraw()
	if arrow_list.size() > 0:
		arrow_list = arrow_list.filter(func(a): return a[2] > Game.now())
		arrows.queue_redraw()
	if Engine.get_process_frames() % 60 == 0:
		_status()
		for b in boards.values():
			b.frame.queue_redraw()

func _status() -> void:
	var n := Net.online()
	status.text = "Contra la IA, " + Level.title(int(Game.table.get("bracket", 3))).to_lower() if Net.local else "Sala %s" % Net.pretty_code(Net.room) if n > 0 else "Sin conexión. Reintentando..."
	if Net.local:
		_check_end()
	status.add_theme_color_override("font_color", UI.SOFT if n > 0 else UI.DANGER)

# ---------------------------------------------------------------- dibujar

func refresh() -> void:
	Aura._frame = -1
	Extra.fresh()
	if size.x < 100:
		return
	var main_w := size.x - SIDE
	var hand_h := clampf(size.y * 0.19, 140, 230)
	var opp: Array = []
	var order: Array = Game.table.order
	var i0 := order.find(Game.pid)
	for k in order.size():
		var p: String = order[(i0 + 1 + k) % order.size()]
		if p != Game.pid and Game.others.has(p):
			opp.append(p)
	var show: Array = opp + [Game.pid]
	for p in boards.keys():
		if not show.has(p):
			boards[p].queue_free()
			boards.erase(p)
	for p in show:
		if not boards.has(p):
			var b := BoardView.new(p, self)
			boards[p] = b
			add_child(b)
			move_child(b, 0)
	if focus_pid != "" and not show.has(focus_pid):
		focus_pid = ""
	var big_pid: String = focus_pid if focus_pid != "" else str(Game.table.active)
	# mientras arrastras una carta las mesas no se mueven de sitio
	if get_viewport().gui_is_dragging() and shown_big != "":
		big_pid = shown_big
	if not show.has(big_pid):
		big_pid = Game.pid
	shown_big = big_pid
	# arriba van los demás, por orden de turno a partir de la grande
	var row: Array = []
	var ib := order.find(big_pid)
	for k in range(1, order.size()):
		var p: String = order[(ib + k) % order.size()]
		if show.has(p) and p != big_pid:
			row.append(p)
	if not row.has(Game.pid) and big_pid != Game.pid:
		row.append(Game.pid)
	var free_h := size.y - hand_h - BAR
	var top_h := free_h * 0.45 if row.size() > 0 else 0.0
	var x := 0.0
	for p in row:
		var w := main_w / row.size()
		boards[p].low = false
		_rect(boards[p], Rect2(x, 0, w - 3, top_h - 2))
		x += w
	_rect(bar_bg, Rect2(4, top_h + 1, main_w - 8, BAR - 2))
	_rect(bar, Rect2(18, top_h + 5, main_w - 34, BAR - 10))
	boards[big_pid].low = true
	_rect(boards[big_pid], Rect2(0, top_h + BAR + 2, main_w, free_h - top_h - 4))
	view_btn.visible = row.size() > 0
	view_btn.text = "Sigue el turno" if focus_pid == "" else ("Fijada: tu mesa" if focus_pid == Game.pid else "Fijada: " + Game.pname(focus_pid))
	view_btn.reset_size()
	view_btn.position = Vector2(main_w - view_btn.size.x - 18, top_h + BAR + 16)
	view_btn.move_to_front()
	arrows.move_to_front()
	_rect(hand_drop, Rect2(0, size.y - hand_h, main_w, hand_h))
	_rect(quick, Rect2(8, size.y - hand_h + 8, 120, hand_h - 18))
	_rect(mana, Rect2(134, size.y - hand_h + 8, 112, hand_h - 18))
	mana.queue_redraw()
	_rect(hand_box, Rect2(338, size.y - hand_h, main_w - 338, hand_h))
	sort_btn.visible = Game.me.zones.hand.size() > 1
	_rect(sort_btn, Rect2(252, size.y - hand_h + 8, 90, 32))
	_rect(pile, Rect2(main_w - 330, 40, 326, size.y - hand_h - 50))
	pile.sync()
	_rect(side_bg, Rect2(main_w + 1, 4, SIDE - 5, size.y - 8))
	_rect(side, Rect2(main_w + 10, 12, SIDE - 23, size.y - 24))
	for b in boards.values():
		b.sync()
	_hand()
	_bar()
	_status()
	if browser.has("fill") and is_instance_valid(browser.root):
		browser.fill.call()

func _rect(c: Control, r: Rect2) -> void:
	c.position = r.position
	c.size = r.size

func _bar() -> void:
	var t := Game.table
	var me_turn: bool = t.active == Game.pid
	turn_label.text = "Turno %d: %s" % [int(t.turn), "te toca" if me_turn else Game.pname(t.active)]
	for i in phase_btns.size():
		var on := i == int(t.phase)
		var b: Button = phase_btns[i]
		b.add_theme_stylebox_override("normal", UI.accent(12) if on else UI.box(Color.TRANSPARENT, 2, 12))
		b.add_theme_stylebox_override("hover", UI.accent(12) if on else UI.box(UI.RAISED, 2, 12))
		for k in ["font_color", "font_hover_color"]:
			b.add_theme_color_override(k, UI.on_accent() if on else UI.SOFT.lightened(0.25))
	pass_btn.visible = Game.can_turn()
	var ez: bool = Game.me.get("easy", false)
	easy_btn.visible = not me_turn
	easy_btn.add_theme_stylebox_override("normal", UI.accent(12) if ez else UI.box(Color.TRANSPARENT, 2, 12))
	easy_btn.add_theme_stylebox_override("hover", UI.accent(12) if ez else UI.box(UI.RAISED, 2, 12))
	for k in ["font_color", "font_hover_color"]:
		easy_btn.add_theme_color_override(k, UI.on_accent() if ez else UI.SOFT.lightened(0.25))

## Ordenar la mano: por coste, por tipo o por color, con las tierras siempre delante.
var sort_btn: Button
const SORTS := [["cost", "Por coste"], ["type", "Por tipo"], ["color", "Por color"]]

func _sort_key(c: Dictionary, how: String) -> Array:
	var k: Dictionary = Cards.db.get(c.s, {})
	var ty: String = str(k.get("type", "")).split("//")[0]
	var land := 0 if ty.contains("Land") else 1
	var cmc := float(k.get("cmc", 0))
	var first := 0
	if how == "type":
		var l := ["Creature", "Planeswalker", "Battle", "Artifact", "Enchantment", "Instant", "Sorcery"]
		first = l.size()
		for i in l.size():
			if ty.contains(l[i]):
				first = i
				break
	elif how == "color":
		var mana := str(k.get("mana", "")).split("//")[0]
		var on: Array = ["W", "U", "B", "R", "G"].filter(func(x): return mana.contains(x))
		first = 6 if on.is_empty() else (5 if on.size() > 1 else "WUBRG".find(on[0]))
	return [land, first, cmc, str(c.n)]

func _sorted(a: Array) -> Array:
	var how: String = Game.profile.get("hsort", "cost")
	var l: Array = a.map(func(c): return [_sort_key(c, how), c])
	l.sort_custom(func(x, y):
		for i in 4:
			if x[0][i] != y[0][i]:
				return x[0][i] < y[0][i]
		return x[1].u < y[1].u)
	return l.map(func(x): return x[1])

func _sort_hand() -> void:
	Game.me.zones.hand.assign(_sorted(Game.me.zones.hand))
	_hand()

func _sort_menu() -> void:
	var now: String = Game.profile.get("hsort", "cost")
	var it: Array = SORTS.map(func(s): return [("✓ " if s[0] == now else "    ") + Lang.x(s[1]), func():
		Game.profile["hsort"] = s[0]
		Game.save_profile()
		_sort_hand()])
	it.append("-")
	it.append([("✓ " if Game.profile.get("hauto", false) else "    ") + Lang.x("Ordenarla sola al robar"), func():
		Game.profile["hauto"] = not Game.profile.get("hauto", false)
		Game.save_profile()
		_sort_hand()])
	UI.menu(self, it, get_global_mouse_position())

func _hand() -> void:
	var a: Array = Game.me.zones.hand
	if Game.profile.get("hauto", false) and hand.size() > 0 and a.any(func(c): return not hand.has(c.u)):
		a.assign(_sorted(a))
	var h := hand_box.size.y - 26
	var w := h / CardView.RATIO
	var step := w + 4
	var room := hand_box.size.x - 40
	if a.size() > 1 and step * (a.size() - 1) + w > room:
		step = (room - w) / (a.size() - 1)
	var x := 20 + (room - (step * maxi(0, a.size() - 1) + w)) / 2.0
	var used := {}
	var i := 0
	# en abanico, con más curva cuantas más cartas
	var arc := minf(0.018, 0.11 / maxf(1, a.size()))
	for c in a:
		var off := i - (a.size() - 1) / 2.0
		i += 1
		used[c.u] = true
		var fresh := not hand.has(c.u)
		if fresh:
			var v := CardView.new()
			v.table = self
			hand[c.u] = v
			hand_box.add_child(v)
			v.mouse_entered.connect(func(): v.lift(true))
			v.mouse_exited.connect(func(): v.lift(false))
		var v: CardView = hand[c.u]
		v.selected = selection.has(c.u)
		v.setup(c, Game.pid, "hand")
		v.place(Vector2(x, 13 + off * off * step * arc * 0.5), Vector2(w, h), off * arc, not fresh)
		hand_box.move_child(v, -1)
		x += step
	for u in hand.keys():
		if not used.has(u):
			hand[u].queue_free()
			hand.erase(u)

func hand_index(x: float, skip: Array) -> int:
	var n := 0
	for c in Game.me.zones.hand:
		if not skip.has(c.u) and hand.has(c.u) and hand[c.u].position.x + hand[c.u].size.x / 2 < x:
			n += 1
	return n

func preview(d: Dictionary) -> void:
	if d.is_empty() or (d.get("s", "") == "" and not d.has("x")):
		return
	big_face = int(d.get("f", 0))
	var c := {"s": d.s, "n": d.n, "f": big_face}
	for k in ["x", "im", "imf"]:
		if d.has(k):
			c[k] = d[k]
	big.hide_face = false
	big.get_parent().modulate.a = 1
	big.setup(c, "", "preview")

## Ventana que explica una carta. Se abre con clic derecho o con la tecla E.
func explain(d: Dictionary) -> void:
	if d.get("s", "") == "" and not d.has("x"):
		return
	var v := UI.dialog(self, Cards.display_name(d.get("s", ""), d.get("n", "")), 1060)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	v.add_child(h)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	h.add_child(left)
	var o := Control.new()
	o.custom_minimum_size = Vector2(300, 300 * CardView.RATIO)
	left.add_child(o)
	var cv := CardView.new()
	cv.mouse_filter = MOUSE_FILTER_IGNORE
	o.add_child(cv)
	var c := {"s": d.get("s", ""), "n": d.get("n", ""), "f": int(d.get("f", 0))}
	for k in ["x", "im", "imf"]:
		if d.has(k):
			c[k] = d[k]
	cv.setup(c, "", "preview")
	cv.place(Vector2.ZERO, o.custom_minimum_size, 0, false)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(740, clampf(size.y - 210, 380, 720))
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	h.add_child(sc)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 6)
	sc.add_child(col)
	var raw := func(t: String, sz: int, k: Color, f = null) -> Label:
		var l := UI.label(t, sz, k, f) if f else UI.label(t, sz, k)
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = SIZE_EXPAND_FILL
		col.add_child(l)
		return l
	for r in Explain.card(d):
		raw.call(r[0], 17, UI.LIGHT, UI.bold)
		for x in r[1]:
			raw.call(x, 17, UI.TEXT)
		var tag: String = {"si": "Lo hace el juego", "parte": "El juego te ayuda", "no": "Esto lo haces tú"}.get(r[2], "")
		if tag != "":
			raw.call(Lang.x(tag) + (": " + Lang.x("te toca a ti") + " «" + r[3] + "»" if r[3] != "" and r[2] == "parte" else ""), 14, {"si": Color("8fc58a"), "parte": CardView.ALERT}.get(r[2], UI.SOFT))
		var gap := Control.new()
		gap.custom_minimum_size.y = 6
		col.add_child(gap)
	var ws := Explain.words(d)
	if ws.size() > 0:
		raw.call(Lang.x("Palabras de esta carta"), 17, UI.LIGHT, UI.bold)
		for w in ws:
			raw.call("%s: %s" % w, 16, UI.TEXT)
	if d.get("s", "") != "" and not d.has("x"):
		var b := UI.button("Aclaraciones oficiales", func(): pass)
		b.tooltip_text = "Las publica Wizards, en inglés"
		left.add_child(b)
		b.pressed.connect(func():
			b.disabled = true
			var r := await Cards.api("/cards/%s/rulings" % d.s)
			if not is_instance_valid(col):
				return
			raw.call(Lang.x("Aclaraciones oficiales"), 17, UI.LIGHT, UI.bold)
			var l: Array = r.get("data", [])
			for x in l.slice(0, 14):
				raw.call("• " + str(x.get("comment", "")), 15, UI.SOFT)
			if l.is_empty():
				raw.call(Lang.x("No hay ninguna para esta carta."), 15, UI.SOFT)
			await get_tree().process_frame
			await get_tree().process_frame
			if is_instance_valid(sc):
				sc.scroll_vertical = int(sc.get_v_scroll_bar().max_value))

func _view_menu() -> void:
	var it: Array = [["Seguir el turno", func(): focus_on("")], "-", ["Mi mesa", func(): focus_on(Game.pid)]]
	for p in _opponents():
		it.append(["Mesa de " + Game.pname(p), func(): focus_on(p)])
	UI.menu(self, it, get_global_mouse_position())

## Fija una mesa en grande; "" vuelve a seguir al jugador activo.
func focus_on(p: String) -> void:
	focus_pid = "" if focus_pid == p else p
	refresh()

func select(u: Array) -> void:
	selection = u
	refresh()

func show_toast(t: String) -> void:
	toast.text = t
	toast.visible = true
	toast.reset_size()
	toast.position = Vector2((size.x - SIDE - toast.size.x) / 2, size.y * 0.38)
	toast.move_to_front()
	toast_t = 3.2

func _log(l: Dictionary) -> void:
	var col: Color = UI.ci_colors(Game.state(l.p).get("ci", []))[0]
	var who := Game.pname(l.p).replace("[", "[lb]")
	var out := ""
	var at := 0
	var x: String = l.x if l.chat else Lang.x(l.x)
	for m in _rx.search_all(x):
		out += x.substr(at, m.get_start() - at).replace("[", "[lb]")
		out += "[url=%s][color=#%s]%s[/color][/url]" % [m.get_string(1), UI.LIGHT.to_html(false), m.get_string(2)]
		at = m.get_end()
	out += x.substr(at).replace("[", "[lb]")
	if l.get("w", false):
		if not Game.profile.get("warn", true):
			return
		log_box.append_text("[bgcolor=#%s][color=#%s][b]![/b][/color] [color=#%s][b]%s[/b][/color] %s[/bgcolor]\n" % [Color("4a2a12").to_html(false), CardView.ALERT.to_html(false), col.lightened(0.25).to_html(false), who, out])
		if seen_log:
			show_toast("%s %s" % [Game.pname(l.p), _rx.sub(x, "$2", true)])
	elif l.chat:
		log_box.append_text("[bgcolor=#%s][color=#%s][b]%s:[/b][/color] %s[/bgcolor]\n" % [UI.RAISED.to_html(false), col.lightened(0.25).to_html(false), who, out])
	else:
		log_box.append_text("[color=#%s][b]%s[/b][/color] [color=#%s]%s[/color]\n" % [col.lightened(0.25).to_html(false), who, UI.SOFT.to_html(false), out])

func _center(id: String) -> Vector2:
	if boards.has(id):
		return boards[id].position + Vector2(boards[id].info_w / 2, 60)
	for b in boards.values():
		if b.cards.has(id):
			var v: CardView = b.cards[id]
			return b.position + v.position + v.size / 2
	return Vector2.INF

## Esquinas en pantalla de una carta, o de su montón si está en uno.
func _corners(u: String) -> PackedVector2Array:
	var c: Control = null
	for b in boards.values():
		if b.cards.has(u):
			c = b.cards[u]
	if c == null:
		var f := Game.find_any(u)
		if f.is_empty() or not boards.has(f[0]):
			return PackedVector2Array()
		for z in ["gy", "ex", "cmd"]:
			if Game.state(f[0]).zones[z].any(func(k): return k.u == u):
				c = boards[f[0]].piles[z]
	if c == null:
		return PackedVector2Array()
	var t := arrows.get_global_transform().affine_inverse() * c.get_global_transform()
	return PackedVector2Array([t * Vector2.ZERO, t * Vector2(c.size.x, 0), t * c.size, t * Vector2(0, c.size.y)])

func _paint_glows() -> void:
	for g in glows:
		var q := _corners(g[0])
		if q.is_empty():
			continue
		var mid := (q[0] + q[2]) / 2
		var pulse := 0.5 + 0.5 * sin(Game.now() * 6.0)
		var fade := clampf(g[1] - Game.now(), 0, 1)
		for k in 7:
			var grow := 1.03 + k * (0.035 + 0.02 * pulse)
			var pts := PackedVector2Array()
			for p in q:
				pts.append(mid + (p - mid) * grow)
			pts.append(pts[0])
			arrows.draw_polyline(pts, Color(g[2], fade * (0.95 - k * 0.13)), 5.0, true)
		var w := UI.bold.get_string_size(g[3], HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 18
		var y: float = minf(minf(q[0].y, q[1].y), minf(q[2].y, q[3].y)) - 34
		var at := Vector2(clampf(mid.x - w / 2, 4, size.x - w - 4), maxf(4, y))
		arrows.draw_style_box(UI.box(Color(g[2], fade), 5), Rect2(at, Vector2(w, 26)))
		arrows.draw_string(UI.bold, at + Vector2(9, 19), g[3], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(UI.TABLE.darkened(0.4), fade))

func _paint_arrows() -> void:
	_paint_glows()
	for a in arrow_list:
		var p := _center(a[0])
		var q := _center(a[1])
		if p == Vector2.INF or q == Vector2.INF or p.distance_to(q) < 5:
			continue
		var mid := (p + q) / 2 + (q - p).orthogonal() * 0.12
		var pts := PackedVector2Array()
		for i in 25:
			var t := i / 24.0
			pts.append(p.lerp(mid, t).lerp(mid.lerp(q, t), t))
		var alpha := clampf(a[2] - Game.now(), 0, 1)
		arrows.draw_polyline(pts, Color(0.1, 0.05, 0.05, 0.6 * alpha), 11, true)
		arrows.draw_polyline(pts, Color(UI.DANGER, alpha), 6, true)
		var dir := (pts[24] - pts[22]).normalized()
		var n := dir.orthogonal()
		arrows.draw_colored_polygon(PackedVector2Array([q + dir * 12, q - dir * 14 + n * 14, q - dir * 14 - n * 14]), Color(UI.DANGER, alpha))

# ---------------------------------------------------------------- ratón

func group(v: CardView) -> Array:
	var u: String = v.data.u
	if selection.has(u):
		return selection.duplicate()
	return [u]

func card_click(v: CardView, multi: bool, at := Vector2.INF) -> void:
	if v.zone in ["bf", "gy"] and v.alert() and v.on_alert(at):
		Watch.dismiss(v.data.u)
		return
	if v.zone == "browse":
		var bf := Game.find(v.data.u)
		if not bf.is_empty() and bf[0] == "lib":
			_found_menu(v.data)
		else:
			card_menu(v)
		return
	if v.owner_pid != Game.pid:
		return
	if multi:
		if selection.has(v.data.u):
			selection.erase(v.data.u)
		else:
			selection.append(v.data.u)
		refresh()
	elif v.zone == "bf":
		# una fetch o parecida: girarla es usarla
		if Game.me.mode != "manual" and not v.data.t and selection.is_empty() and Watch._types(v.data).contains("Land"):
			var ab: Array = Resolver.abilities(v.data).filter(func(a): return a.zone == "bf" and a.cost.contains("{t}") and a.cost.contains("sacrifice ~"))
			var d: Dictionary = v.data
			if ab.size() == 1 and Purse.source(d).is_empty():
				use_ability(d, ab[0])
				return
			if ab.size() == 1 and Resolver._lines(d).size() == 1:
				# con Urborg o Yavimaya en mesa, una fetch también da maná
				_choose("¿Para qué la giras?", [[ab[0].text, "", func(): use_ability(d, ab[0])], [Lang.x("Girar para maná") + ": " + _mana_text(Purse.source(d)), "", func(): Game.tap([d.u])]])
				return
		Game.tap(group(v))
		selection = []
		refresh()

## Qué hacer con una carta encontrada en la biblioteca.
func _found_menu(d: Dictionary) -> void:
	preview(d)
	var u := [d.u]
	var it: Array = [["A la mano", func(): Game.move(u, "hand")]]
	it.append(["Enseñarla y a la mano", func():
		_reveal(u)
		Game.move(u, "hand")])
	it.append(["Al campo", func(): Game.move(u, "bf", {"put": true})])
	it.append(["Al campo, girada", func(): Game.move(u, "bf", {"tapped": true})])
	it.append_array(["-", ["Arriba de la biblioteca", func(): Game.move(u, "lib")], ["Al fondo", func(): Game.move(u, "lib", {"bottom": true})],
		["Al cementerio", func(): Game.move(u, "gy")], ["Al exilio", func(): Game.move(u, "ex")], ["Lanzarla", func(): play(u)]])
	UI.menu(self, it, get_global_mouse_position())

func card_double(v: CardView) -> void:
	if v.zone == "hand" and v.owner_pid == Game.pid:
		play([v.data.u])

## Lanza o juega. En automático pregunta antes con qué se paga. Falso si se arrepiente.
## Deja elegir entre las formas de lanzarla: normal, con estímulo, sobrecarga, desde el cementerio...
func _way(c: Dictionary, from: String) -> Dictionary:
	var l := Rules.ways(c, from)
	if from in ["gy", "lib"] and l.size() == 1:
		return l[0]
	if l.is_empty() or l.size() < 2:
		return {"k": "", "cost": null, "extra": "", "do": ""}
	var v := UI.dialog(self, "¿Cómo la lanzas?", 620, false)
	var st := {"done": false, "v": {}}
	for w in l:
		var price: String = "" if w.k == "" else str(w.extra if w.cost == null else w.cost)
		var txt: String = str(w.label) if w.has("raw") else Lang.x(w.label)
		if price != "":
			txt += "   " + ("+ " if w.cost == null else "") + price
		if w.do != "" and not w.has("raw"):
			txt += "   " + str(w.do)
		var b := UI.button(txt, func():
			st.v = w
			st.done = true
			UI.close(v), w.k == "")
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(b)
	v.add_child(UI.button("No lanzarla", func():
		st.done = true
		UI.close(v)))
	while is_instance_valid(v) and v.is_inside_tree() and not st.done:
		await get_tree().process_frame
	return st.v

## Una pregunta de sí o no, y espera la respuesta.
## Tu comandante se ha ido de la mesa: vuelve a la zona de mando si quieres.
var _home := {}

func _chief(u: String, zone: String) -> void:
	# un parpadeo lo devuelve solo, así que se espera a que acabe lo que lo ha movido
	await get_tree().create_timer(.35).timeout
	while is_inside_tree() and resolving:
		await get_tree().process_frame
	var f := Game.find(u)
	if not is_inside_tree() or f.is_empty() or f[0] != zone:
		return
	if not _home.get(u, false):
		var tax: int = maxi(int(Game.me.tax.get(u, 0)), int(Game.me.get("cc", {}).get(u, 0))) * 2
		var v := UI.dialog(self, "Tu comandante", 520, false)
		var st := {"done": false, "v": 0}
		var l := UI.label(Lang.x("%s va a %s. ¿Lo mandas a la zona de mando? Volver a lanzarlo costará %d más.") % [Cards.display_name(f[2].s, f[2].n), Lang.x(Game.ZONES[zone]), tax], 18)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
		for b in [["A la zona de mando", 1], ["Siempre a la zona de mando", 2], ["Dejarlo ahí", 0]]:
			v.add_child(UI.button(b[0], func():
				st.v = b[1]
				st.done = true
				UI.close(v), b[1] == 1))
		while is_instance_valid(v) and v.is_inside_tree() and not st.done:
			await get_tree().process_frame
		if st.v == 0 or not is_inside_tree():
			return
		if st.v == 2:
			_home[u] = true
	f = Game.find(u)
	if not f.is_empty() and f[0] == zone:
		Game.move([u], "cmd")

## Una carta de otro me deja pagar o girar algo para que no pase lo suyo.
func _quiz(from: String, e: Dictionary) -> void:
	var src: Dictionary = e.get("src", {})
	var nm := Cards.display_name(str(src.get("s", "")), str(src.get("n", "")))
	var f := Game.find(str(e.get("u", "")))
	var cost := str(e.get("cost", ""))
	var q: String
	var ok := Lang.x("Pagar")
	if e.what == "tap":
		if f.is_empty() or f[0] != "bf" or f[2].t:
			Game.event({"t": "quizr", "to": from, "id": e.id, "v": false})
			return
		q = Lang.x("¿Giras %s? Si no, %s se lleva lo que dice la carta.") % [Cards.display_name(f[2].s, f[2].n), Game.pname(from)]
		ok = Lang.x("Girarla")
	else:
		q = Lang.x("¿Pagas %s? Si no, %s se lleva lo que dice la carta.") % [cost.replace(" life", " vidas").to_upper() if cost.contains("{") else cost.replace(" life", " vidas"), Game.pname(from)]
	var yes := await ask_yes(Lang.x("%s usa %s") % [Game.pname(from), nm], q, ok, Lang.x("No"))
	if yes:
		if e.what == "tap":
			Game.edit([f[2].u], func(c): c.t = true, "gira %s.")
		elif cost.contains("{"):
			Game.mark()
			Purse.owe(cost, 0, src, true)
			Game._commit()
		else:
			Game.set_life(int(Game.me.life) - int(cost))
	Game.event({"t": "quizr", "to": from, "id": e.id, "v": yes})

var _more_box: PanelContainer

## Al atacar con algo tuyo que diga «cuando atacas»: ¿falta alguien?
func _ask_more() -> void:
	if Watch.declaring.is_empty():
		if is_instance_valid(_more_box):
			_more_box.queue_free()
		_more_box = null
		return
	if not is_instance_valid(_more_box):
		_more_box = PanelContainer.new()
		_more_box.z_index = 5
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		_more_box.add_child(h)
		h.add_child(UI.label("¿Atacas con alguien más?", 18))
		h.add_child(UI.button("Ya están todos", Watch.declared, true))
		add_child(_more_box)
		_more_box.reset_size()
	_more_box.position = Vector2(hand_box.position.x + (hand_box.size.x - _more_box.size.x) / 2, hand_box.position.y - _more_box.size.y - 6)
	# si ya no queda nadie que pueda, no se pregunta
	var left: bool = Game.me.zones.bf.any(func(c): return Game.is_creature(c) and not c.t and not c.has("atk") and not Extra.barred(c, "attack") and not Combat.has(c, "defender"))
	if not left:
		Watch.declared.call_deferred()

func _close_attack(then: Callable) -> void:
	Watch.declared()
	if Game.me.mode != "auto":
		if Watch.pend.is_empty():
			then.call()
		else:
			show_toast("Resuelve primero lo que salta al atacar y vuelve a pulsar")
		return
	var since := Time.get_ticks_msec()
	var limit := since + 4000
	while is_inside_tree() and Time.get_ticks_msec() - since < 600:
		if resolving or _auto_on or not Game.me.get("stack", []).is_empty() or not Watch.pend.is_empty() and Time.get_ticks_msec() < limit:
			since = Time.get_ticks_msec()
		await get_tree().process_frame
	if is_inside_tree():
		then.call()

## Un planeswalker sin lealtad va al cementerio cuando termina su habilidad.
func _starve(u: String) -> void:
	await get_tree().create_timer(.35).timeout
	while is_inside_tree() and (resolving or not Game.me.get("stack", []).is_empty()):
		await get_tree().process_frame
	var f := Game.find(u)
	if is_inside_tree() and not f.is_empty() and f[0] == "bf" and int(f[2].get("c", {}).get("lealtad", 0)) <= 0 and Watch._types(f[2]).contains("Planeswalker") and not Game.is_creature(f[2]):
		Game.move([u], "gy")

func ask_yes(title: String, text: String, yes: String, no: String) -> bool:
	var v := UI.dialog(self, title, 520, false)
	var st := {"done": false, "v": false}
	var l := UI.label(text, 18)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	v.add_child(l)
	v.add_child(UI.button(yes, func():
		st.v = true
		st.done = true
		UI.close(v), true))
	v.add_child(UI.button(no, func():
		st.done = true
		UI.close(v)))
	while is_instance_valid(v) and v.is_inside_tree() and not st.done:
		await get_tree().process_frame
	return st.v

func play(uids: Array, effect := true) -> bool:
	for u in uids:
		var f := Game.find(u)
		if f.is_empty():
			continue
		var way := {"k": "", "cost": null, "extra": "", "do": ""}
		Purse.alt = null
		Purse.plus = ""
		if Game.me.mode != "manual" and Game.in_game() and Game.default_row(f[2]) != 2:
			var bars := Rules.forbids(Game, f[2], f[0])
			if bars != "":
				if not await ask_yes("Ahora no puedes lanzarla", Lang.x("No te deja: %s.") % bars, "Lanzarla igualmente", "Dejarla"):
					return false
				Game.warn("lanza %s aunque %s no lo permite." % [Game.tag(f[2]), bars])
			if f[0] in ["hand", "cmd", "gy", "lib"] and uids.size() == 1 and effect:
				way = await _way(f[2], f[0])
				if way.is_empty():
					return false
				if way.k != "":
					Purse.alt = way.cost
					Purse.plus = str(way.extra)
					if way.k in ["multikicker", "replicate", "squad"]:
						way["n"] = await _times()
						Purse.plus = str(way.extra).repeat(int(way.n))
		if not await bill(u):
			Purse.alt = null
			Purse.plus = ""
			return false
		f = Game.find(u)
		if f.is_empty():
			continue
		if way.do != "" and way.k != "":
			resolving = true
			var pr := Resolver.new(self)
			add_child(pr)
			await pr.pay(f[2], {"cost": str(way.do).replace(" and ", ", "), "eff": ""})
			pr.queue_free()
			resolving = false
		Rules.how[u] = way.k
		if way.k == "gyc":
			Game.set_me({"gyo": Game._turn_key()})
		if f[0] in ["gy", "lib"] and way.k != "":
			Purse.cast(f[2], f[0])
		var ty: String = Cards.db.get(f[2].s, {}).get("type", "").split("//")[0]
		if ty.contains("Instant") or ty.contains("Sorcery"):
			Game.move([u], "ex" if f[0] == "gy" and way.k not in ["retrace", "gyc"] else ("hand" if way.k == "buyback" else "gy"), {"quiet": true, "spell": true})
			Game.say("lanza %s." % Game.tag(f[2]))
			Game.sig({"e": "cast", "cards": [f[2].merged({"from": f[0]}, true)]})
			paid()
			# contra la IA nadie responde, así que en automático hace su efecto ya
			var eff := Resolver.spell(f[2])
			if way.k == "overload":
				eff = eff.replace("target ", "each ")
			if effect and Game.me.mode == "auto" and uids.size() == 1 and not resolving:
				var pl := Resolver.plan(eff)
				if eff.contains("•") or pl.steps.size() > 0 and pl.rest.is_empty():
					_after_stack(f[2], eff)
		else:
			var extra := {}
			match way.k:
				"evoke":
					extra["gt"] = "When this creature enters, sacrifice it."
				"dash":
					extra["gt"] = "At the beginning of the end step, return this creature to its owner's hand."
				"blitz":
					extra["gt"] = "At the beginning of the end step, sacrifice this creature.\nWhen this creature dies, draw a card."
				"more than meets the eye":
					extra["f"] = 1
				"warp":
					extra["gt"] = "At the beginning of the end step, exile this creature."
			Game.move([u], "bf", {"cast": true, "with": extra} if extra.size() > 0 else {"cast": true})
			if way.k in ["dash", "blitz"]:
				Game.grant([u], 0, 0, ["haste"], true)
			if way.k == "multikicker" and int(way.get("n", 0)) > 0 and Combat.text(f[2]).contains("for each time it was kicked"):
				Game.counter([u], "carga" if Combat.text(f[2]).contains("charge counter") else "+1/+1", int(way.n))
			if way.k == "bestow":
				_bestow(u, "creature")
			elif Watch._types(f[2]).contains("Aura") and Game.me.mode != "manual" and uids.size() == 1:
				var en := Combat.rx("(?:^|\\n)enchant ([^\\n(]+)").search(Combat.text(f[2]))
				if en and not Combat.rx("player|opponent|graveyard").search(en.get_string(1)):
					_bestow(u, en.get_string(1).strip_edges())
			paid()
	selection = []
	return true

func _times() -> int:
	var r := Resolver.new(self)
	add_child(r)
	var n: int = await r.number("¿Cuántas veces?", 1)
	r.queue_free()
	return clampi(n, 0, 20)

func _bestow(u: String, noun: String) -> void:
	var r := Resolver.new(self)
	add_child(r)
	var can: Array = r._table(noun).filter(func(x): return x[1].u != u)
	var hit: Array = can.filter(func(x): return x[1].u == _onto)
	_onto = ""
	var to: Array = hit if hit.size() > 0 else await r.cards("¿A quién se lo anexas?", can)
	r.queue_free()
	if to.size() > 0:
		Game.attach([u], to[0][1].u)

## El efecto espera a que nadie responda.
func _after_stack(c: Dictionary, eff: String) -> void:
	if not Net.local:
		var l: Array = Game.me.get("stack", []).filter(func(e): return e.u == c.u)
		if l.size() > 0 and not await Game.resolved(l[-1].id):
			return
		while resolving:
			await get_tree().process_frame
	await get_tree().process_frame
	if is_inside_tree():
		_carry(c, eff, Resolver.shown(c))

## Tierras que entran giradas salvo que pagues vidas, enseñes algo...
func _entering(u: String, how: Dictionary) -> void:
	var f := Game.find(u)
	if f.is_empty():
		return
	if how.has("counters"):
		_num("¿Con cuántos contadores entra? (%s)" % how.counters, "Poner", func(n): Game.counter([u], how.counters, n))
		return
	if how.has("opts") or how.has("riot"):
		var r := Resolver.new(self)
		add_child(r)
		var l: Array = how.get("opts", ["Contador +1/+1", "Prisa"])
		var k: String = await r._pick_one("¿Qué eliges?", l.map(func(x): return str(x).strip_edges().capitalize() if how.has("opts") else Lang.x(x)), false)
		r.queue_free()
		if how.has("opts"):
			Game.edit([u], func(c): c["note"] = k)
		elif k == Lang.x("Prisa"):
			Game.grant([u], 0, 0, ["haste"], false)
		else:
			Game.counter([u], "+1/+1", 1)
		return
	if how.has("instead"):
		var r := Resolver.new(self)
		add_child(r)
		var w: Array = how.instead
		var hold: Array = Game.me.zones.hand if w[0] == "discard" else Game.me.zones.bf
		var noun := More.one(str(w[2]).replace("untapped ", ""))
		var l: Array = hold.filter(func(c): return c.u != u and (w[2] == "" or More.fits(c, noun, "")) and not (str(w[2]).contains("untapped") and c.t))
		var got := await r.cards("¿Qué descartas para que entre?" if w[0] == "discard" else "¿Qué sacrificas para que entre?", l.map(func(c): return [Game.pid, c]), int(w[1])) if l.size() >= int(w[1]) else []
		r.queue_free()
		Game.move(got.map(func(x): return x[1].u) if got.size() == int(w[1]) else [u], "gy")
		return
	if how.has("color"):
		var r := Resolver.new(self)
		add_child(r)
		var k: String = await r._pick_one("¿Qué color eliges?", ["Blanco", "Azul", "Negro", "Rojo", "Verde"].map(func(x): return Lang.x(x)), false)
		r.queue_free()
		if k != "":
			Game.edit([u], func(c): c["note"] = k)
		return
	if how.has("copy"):
		var r := Resolver.new(self)
		add_child(r)
		var got := await r.cards("¿De cuál entra como copia?", r._table(str(how.copy)).filter(func(x): return x[1].u != u))
		r.queue_free()
		if got.size() > 0:
			Game.become(u, got[0][1], false)
			var now := Game.find(u)
			if not now.is_empty():
				Watch.entered_as(now[2])
		return
	if how.has("type"):
		_kin_dialog("¿Qué tipo de criatura eliges?", func(k): Game.set_kin(u, k))
		return
	var v := UI.dialog(self, Cards.display_name(f[2].s, f[2].n), 460, false)
	if how.has("ask"):
		var l := UI.label(Resolver.shown(f[2]), 17, UI.SOFT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		v.add_child(l)
	v.add_child(UI.button("Pagar %d vidas" % int(how.pay) if how.has("pay") else "Entra enderezada", func():
		if how.has("pay"):
			Game.set_life(int(Game.me.life) - int(how.pay))
		UI.close(v), true))
	v.add_child(UI.button("Que entre girada", func():
		Game.edit([u], func(c): c.t = true, "%s entra girada.")
		UI.close(v)))

## Elegir un tipo de criatura: los de tu mazo o el que escribas.
func _kin_dialog(title: String, cb: Callable) -> void:
	var v := UI.dialog(self, title, 640)
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", 8)
	h.add_theme_constant_override("v_separation", 8)
	v.add_child(h)
	for k in Kin.mine().slice(0, 14):
		var b := UI.button("%s (%d)" % [k[1], k[2]], func():
			cb.call(k[0])
			UI.close(v))
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		h.add_child(b)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var e := LineEdit.new()
	e.placeholder_text = "Otro: Trasgo, Elf, Dragón..."
	e.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(e)
	var go := func(_x = null):
		if e.text.strip_edges() != "":
			cb.call(Kin.eng(e.text))
			UI.close(v)
	e.text_submitted.connect(go)
	row.add_child(UI.button("Elegir", go, true))

## Los tesoros usados para pagar se sacrifican.
func paid() -> void:
	Purse.alt = null
	Purse.plus = ""
	Purse.other = false
	Purse.chosen = null
	if Purse.eaten.size() > 0:
		var l := Purse.eaten
		Purse.eaten = []
		Game.move(l, "gy", {"sac": true})

## ¿Con qué pagas? Solo en automático, y solo si hay algo que elegir.
func bill(uid: String) -> bool:
	Purse.chosen = null
	Purse.other = false
	Purse.eaten = []
	var f := Game.find(uid)
	if Game.me.mode != "auto" or not Game.in_game() or not f[0] in ["hand", "cmd", "gy", "lib"] or f[0] in ["gy", "lib"] and Purse.alt == null and Rules.ways(f[2], f[0]).is_empty() or Game.default_row(f[2]) == 2:
		return true
	var d := Purse.price(f[2], f[0])
	if int(Purse.solve(d, Purse.keys()).miss) == 0 and int(d.x) == 0:
		return true
	var all := Purse.sources(f[2], true)
	var on: Array = Purse.suggest(d, f[2]).map(func(x): return x[0].u)
	# una sola forma de pagar: no hace falta preguntar
	var alike := {}
	for x in all:
		alike[str(x[1]) + str(x[0].n)] = true
	if on.size() > 0 and int(d.x) == 0 and (alike.size() == 1 or on.size() == all.size()):
		Purse.chosen = on
		return true
	var v := UI.dialog(self, "¿Con qué pagas %s?" % Cards.display_name(f[2].s, f[2].n), 860, false)
	var st := {"done": false, "v": false}
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	v.add_child(top)
	var cost := ManaCost.new()
	cost.syms = ManaCost.split_cost(str(Cards.db.get(f[2].s, {}).get("mana", "")))
	cost.custom_minimum_size = Vector2(18.5 * cost.syms.size() + 4, 26)
	top.add_child(cost)
	var info := UI.label("", 18, UI.SOFT)
	top.add_child(info)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(860, 400 if all.size() > 7 else 175)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var g := HFlowContainer.new()
	g.size_flags_horizontal = SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	sc.add_child(g)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	var end := func(yes: bool):
		st.v = yes
		st.done = true
		UI.close(v)
	var ok := UI.button("Pagar", func():
		Purse.chosen = on
		end.call(true), true)
	foot.add_child(ok)
	foot.add_child(UI.button("Pagar de otra forma", func():
		Purse.chosen = on
		Purse.other = true
		end.call(true)))
	foot.add_child(UI.button("No lanzarla", func(): end.call(false)))
	var upd := func():
		var l: Array = all.filter(func(x): return on.has(x[0].u))
		var s := Purse.solve(d, Purse._sum(l))
		ok.disabled = int(s.miss) > 0
		info.text = "Falta pagar %d" % int(s.miss) if int(s.miss) > 0 else ("X = %d" % int(s.rest.size() / int(d.x)) if int(d.x) > 0 else ("Sobra %d de maná" % s.rest.size() if s.rest.size() > 0 else "Pagado justo"))
	for x in all:
		var b := Button.new()
		b.flat = true
		b.custom_minimum_size = Vector2(110, 110 * CardView.RATIO)
		g.add_child(b)
		var cv := CardView.new()
		cv.mouse_filter = MOUSE_FILTER_IGNORE
		b.add_child(cv)
		cv.setup(x[0], "", "pay")
		cv.place(Vector2.ZERO, b.custom_minimum_size, 0, false)
		var look := func():
			cv.selected = on.has(x[0].u)
			cv.modulate = Color.WHITE if cv.selected else Color(0.5, 0.5, 0.5)
			cv.over.queue_redraw()
		look.call()
		b.pressed.connect(func():
			if on.has(x[0].u):
				on.erase(x[0].u)
			else:
				on.append(x[0].u)
			look.call()
			upd.call())
	v.add_child(foot)
	upd.call()
	while is_instance_valid(v) and v.is_inside_tree() and not st.done:
		await get_tree().process_frame
	return st.v

func start_drag(v: CardView, p := Vector2.ZERO):
	var u := group(v)
	# un montón se mueve entero; con Ctrl, solo la de encima
	var heap: Array = boards[Game.pid].pile_of.get(v.data.u, []) if v.zone == "bf" and boards.has(Game.pid) else []
	var whole: bool = heap.size() > 1 and not selection.has(v.data.u) and not Input.is_key_pressed(KEY_CTRL)
	if whole:
		u = heap.duplicate()
	var pv := Control.new()
	var c := CardView.new()
	pv.add_child(c)
	c.hide_face = v.hide_face
	c.setup(v.data, Game.pid, "drag")
	# del tamaño que tendrá en la mesa y agarrada por donde se cogió, para que no salte
	var s: Vector2 = boards[Game.pid].hand_size() if v.zone == "bf" and boards.has(Game.pid) else Vector2(110, 110 * CardView.RATIO)
	var grab := Vector2.ZERO
	if v.zone == "bf":
		grab = (p - v.size / 2).rotated(v.rotation) / v.size.y
	c.place(-s / 2 - grab * s.y, s, PI / 2 if v.zone == "bf" and v.data.get("t", false) else 0.0, false)
	c.modulate.a = 0.9
	v.set_drag_preview(pv)
	return {"uids": u, "zone": Game.find(v.data.u)[0], "grab": grab, "from": v.data.u, "heap": whole}

## Atacar: si aún no has llegado al combate, te lleva a él. Fuera de tu combate no se ataca.
func strike(uids: Array, p: String) -> void:
	if Game.me.mode != "manual" and Game.in_game():
		if Game.table.active != Game.pid:
			show_toast("Solo se ataca en tu turno")
			return
		if int(Game.table.phase) > 4:
			show_toast("El combate ya ha pasado")
			return
		var off: Array = Game.me.get("noatk", ["", ""])
		if off[0] == Game._turn_key() and off[1] in ["", p] or Extra.said().contains("creatures you control can't attack."):
			show_toast("Este turno tus criaturas no pueden atacar")
			return
		if Extra.said(p).contains("no more than two creatures can attack you each combat"):
			var going: int = Game.me.zones.bf.filter(func(c): return c.get("atk", "") == p).size()
			if going + uids.size() > 2:
				show_toast(Lang.x("A %s solo le pueden atacar dos criaturas") % Game.pname(p))
				uids = uids.slice(0, maxi(0, 2 - going))
				if uids.is_empty():
					return
		var no: Array = uids.filter(func(u): return not Game.find(u).is_empty() and (Extra.barred(Game.find(u)[2], "attack") or Combat.has(Game.find(u)[2], "defender") and not Combat.text(Game.find(u)[2]).contains("as though it didn't have defender")))
		if no.size() > 0:
			show_toast(Lang.x("%s no puede atacar") % Game.find(no[0])[2].n)
			uids = uids.filter(func(u): return not no.has(u))
			if uids.is_empty():
				return
		var fee := Rules.toll(Game, p) * uids.filter(func(u): return not Game.find(u).is_empty() and not Game.find(u)[2].t and not Game.find(u)[2].has("atk")).size()
		if fee > 0:
			if not await ask_yes("Atacar cuesta maná", Lang.x("Para atacar a %s tienes que pagar {%d}.") % [Game.pname(p), fee], "Pagar y atacar", "No atacar"):
				return
			Game.mark()
			Purse.owe("{%d}" % fee, 0, Game.find(uids[0])[2], true)
			Game._commit()
		if int(Game.table.phase) < 4:
			Game.set_phase(4)
		# cada criatura ataca una vez, y girada no puede
		uids = uids.filter(func(u): return not Game.find(u).is_empty() and not Game.find(u)[2].t and not Game.find(u)[2].has("atk"))
		if uids.is_empty():
			show_toast("Ya está girada o ya ha atacado")
			return
		show_toast("El daño se hace al pasar a Principal 2")
	Game.attack(uids, p)

var upkeeps := 0

## Mantenimientos de más (Obeka). En automático pasan solos; si no, se van pulsando.
func extra_upkeeps(n: int) -> void:
	upkeeps = clampi(n, 0, 60)
	Game.say("tiene %d mantenimientos extra." % upkeeps)
	if Game.me.mode != "auto":
		show_toast("Pulsa Mantenimiento %d veces; después sigue con Principal 2" % upkeeps)
		return
	while upkeeps > 0 and is_inside_tree() and Game.table.active == Game.pid:
		while _auto_on or resolving:
			await get_tree().process_frame
		_auto_on = true
		upkeeps -= 1
		Game.set_phase(1)
		await get_tree().create_timer(0.3).timeout
		await _auto_triggers()
		_auto_on = false
	if is_inside_tree() and Game.table.active == Game.pid:
		Game.set_phase(5)

func _type(uid: String) -> String:
	var f := Game.find(uid)
	return "" if f.is_empty() else str(Cards.db.get(f[2].s, {}).get("type", ""))

func can_drop_card(v: CardView, d, _p: Vector2) -> bool:
	return d is Dictionary and d.has("uids") and v.zone in ["bf", "hand"] and not d.uids.has(v.data.u)

## Carta sobre la que se ha soltado un aura: no hace falta volver a preguntar.
var _onto := ""

func drop_on_card(v: CardView, d: Dictionary, p: Vector2) -> void:
	if v.zone == "hand":
		Game.move(d.uids, "hand", {"index": hand_index(v.position.x + p.x, d.uids)})
		return
	var host: String = v.data.u
	if v.owner_pid != Game.pid:
		var it: Array = []
		if d.zone == "bf":
			it.append(["Señalar", func(): Game.point(d.uids[0], host)])
		it.append(["Anexar a esta carta", func(): Game.attach(d.uids, host)])
		it.append("-")
		var bp := _board_of(v)
		it.append_array(_player_drop_items(bp, d))
		UI.menu(self, it, get_global_mouse_position())
		return
	var ty := _type(d.uids[0])
	if d.zone in ["hand", "cmd"] and d.uids.size() == 1:
		_onto = host if ty.contains("Aura") else ""
		var b0: BoardView = boards[Game.pid]
		await b0.drop_at(b0.get_global_transform().affine_inverse() * get_global_mouse_position(), d)
		_onto = ""
		return
	if ty.contains("Aura") or ty.contains("Equipment") or ty.contains("Fortification"):
		Game.attach(d.uids, host)
	else:
		var b: BoardView = boards[Game.pid]
		b.drop_at(b.get_global_transform().affine_inverse() * get_global_mouse_position(), d)

func _board_of(v: CardView) -> String:
	for p in boards:
		if boards[p].cards.get(v.data.u) == v:
			return p
	return v.owner_pid

func drop_on_player(p: String, d: Dictionary) -> void:
	UI.menu(self, _player_drop_items(p, d), get_global_mouse_position())

func _player_drop_items(p: String, d: Dictionary) -> Array:
	var n := Game.pname(p)
	if d.zone != "bf":
		return [["Jugar en mi mesa", func(): play(d.uids)], ["Enseñar solo a " + n, func(): _reveal(d.uids, p)]]
	return [["Atacar a " + n, func(): strike(d.uids, p)], ["Señalar a " + n, func(): Game.point(d.uids[0], p)],
		["Dar el control a " + n, func():
			for u in d.uids:
				Game.give(u, p)]]

func _reveal(uids: Array, to := "") -> void:
	var l: Array = []
	for u in uids:
		var f := Game.find(u)
		if not f.is_empty():
			l.append(f[2])
	Game.reveal(l, "una carta" if l.size() == 1 else "%d cartas" % l.size(), to)

func _opponents() -> Array:
	return Game.table.order.filter(func(p): return p != Game.pid and Game.others.has(p))

func _per_player(cb: Callable) -> Array:
	var o: Array = []
	for p in _opponents():
		o.append([Game.pname(p), cb.bind(p)])
	if o.is_empty():
		o.append(["Nadie más en la mesa", Callable()])
	return o

func _to_items(u: Array, z: String) -> Array:
	var it: Array = []
	for k in [["hand", "Mano"], ["bf", "Campo de batalla"], ["gy", "Cementerio"], ["ex", "Exilio"], ["cmd", "Zona de mando"]]:
		if k[0] != z:
			it.append([k[1], func(): Game.move(u, k[0])])
	it.append(["Arriba de la biblioteca", func(): Game.move(u, "lib")])
	it.append(["Al fondo de la biblioteca", func(): Game.move(u, "lib", {"bottom": true})])
	it.append(["Exilio boca abajo", func(): Game.move(u, "ex", {"fd": true})])
	return it

func card_menu(v: CardView) -> void:
	preview(v.data)
	var d := v.data
	var at := get_global_mouse_position()
	if v.owner_pid != Game.pid:
		var it: Array = []
		if d.get("s", "") != "" or d.has("x"):
			it.append(["Crear una copia como ficha", func(): Game.copy_card(d)])
		if v.zone != "reveal" and d.has("u"):
			it.append(["Resaltar para todos  (rueda)", func(): Game.highlight(d.u)])
		if v.zone == "bf":
			it.append(["Señalar con...", _point_from(d.u)])
		if v.zone == "bf" and Game.is_bot(_board_of(v)):
			var bp := _board_of(v)
			var to := func(a: String): return func(): Game.tell(bp, {"act": a, "u": [d.u], "who": Game.pid})
			it = [["Destruir o contrarrestar", to.call("gy")], ["Exiliar", to.call("ex")], ["A la mano de su dueño", to.call("hand")], ["Encima de su biblioteca", to.call("lib")],
				["Tomar el control", to.call("take")], ["Girar o enderezar", to.call("tap")],
				["Contador -1/-1", func(): Game.tell(bp, {"act": "count", "u": [d.u], "kind": "-1/-1", "n": 1})], ["Contador +1/+1", func(): Game.tell(bp, {"act": "count", "u": [d.u], "kind": "+1/+1", "n": 1})], "-"] + it
		if d.get("s", "") != "":
			it.append(["¿Qué hace esta carta?", func(): explain(d)])
			it.append(["Ver en Scryfall", func(): OS.shell_open("https://scryfall.com/card/" + d.s)])
		if it.size() > 0:
			UI.menu(self, it, at)
		return
	var u := group(v)
	var f := Game.find(d.u)
	if f.is_empty():
		return
	var z: String = f[0]
	var it: Array = []
	it.append_array(_trigger_items(d))
	if Watch.missed(d.u).size() > 0:
		it.append(["Quitar el aviso", func(): Watch.dismiss(d.u)])
		it.append(["No avisar más de esta carta", func(): Watch.mute(d)])
		it.append("-")
	if u.size() == 1:
		var ef := _effect_items(d, z)
		if ef.size() > 0:
			it.append_array(ef)
			it.append("-")
	var many := " (%d)" % u.size() if u.size() > 1 else ""
	var heap: Array = boards[Game.pid].pile_of.get(d.u, []).filter(func(x): return Game.find(x).size() > 0) if z == "bf" and v.owner_pid == Game.pid else []
	if heap.size() > 1 and u.size() == 1:
		it.append(["Montón de %d" % heap.size(), _heap_items(heap, d)])
	var more: Array = []
	var two: bool = Cards.get_card(d.get("s", "")).get("faces", []).size() > 1
	var opp := _opponents()
	if z == "bf":
		it.append([("Enderezar" if d.t else "Girar") + many, func(): Game.tap(u)])
		if opp.size() == 1:
			it.append(["Atacar a " + Game.pname(opp[0]) + many, func(): strike(u, opp[0])])
		elif opp.size() > 1:
			it.append(["Atacar a" + many, _per_player(func(p): strike(u, p))])
		var ways := Purse.options(d)
		if not d.t and ways.size() > 1 and u.size() == 1:
			it.append(["Girar para maná", range(ways.size()).map(func(i): return [_mana_text(ways[i]), func():
				Purse.force = i
				Game.tap([d.u])
				Purse.force = -1])])
		if d.has("atk"):
			it.append(["Dejar de atacar", func(): Game.edit(u, func(c): c.erase("atk"))])
		it.append(["Señalar", _point_menu(d.u)])
		it.append(["Resaltar para todos  (rueda)", func(): Game.highlight(d.u)])
		it.append("-")
		if Game.is_saga(d):
			it.append(["Siguiente capítulo", func(): Game.counter(u, "capítulo", 1)])
		if Watch._types(d).contains("Class"):
			it.append(["Subir de nivel", func(): Game.counter(u, "nivel", 1)])
		if two and not d.get("fd", false):
			it.append(["Dar la vuelta", func(): _transform(u)])
		if Watch.triggers(d).size() > 0:
			it.append(["Hacer un trigger a mano" + ("..." if Watch.triggers(d).size() > 1 else ""), func(): choose_trigger(d, heap if heap.size() > 1 else u)])
		it.append(["Contadores", _counter_items(d, u)])
		it.append(["Fuerza y resistencia", _pump_items(d, u)])
		if Combat.text(d).contains("chosen type") or Combat.text(d).contains("choose a creature type") or d.has("ct"):
			it.append(["Elegir tipo de criatura..." if not d.has("ct") else Lang.x("Tipo elegido: %s") % Kin.shown(str(d.ct)), func(): _kin_dialog("¿Qué tipo de criatura eliges?", func(k): Game.set_kin(d.u, k))])
		it.append(["Efecto para toda la mesa...", func(): _fx_dialog(d)])
		if d.get("k", false) and not d.get("fd", false):
			it.append(["Cambiar la imagen...", func(): _art_dialog(d)])
		it.append("-")
		it.append(["Sacrificar" + many, func(): Game.move(u, "gy", {"sac": true})])
		it.append(["Al cementerio" + many, func(): Game.move(u, "gy")])
		if d.has("px"):
			it.append(["Que se coloque sola", func(): Game.tidy(u)])
		if d.has("a"):
			more.append(["Soltar", func(): Game.edit(u, func(c): c.erase("a"), "suelta %s.")])
		more.append(["Crear una copia como ficha", func(): Game.copy_card(d)])
		more.append(["Poner boca arriba" if d.get("fd", false) else "Poner boca abajo", func(): _flip(u)])
		more.append(["Dar el control a", _per_player(func(p):
			for q in u:
				Game.give(q, p))])
		more.append(["Nota...", func(): UI.ask_text(self, "Nota en la carta", d.get("note", ""), "Poner nota", func(t): Game.edit(u, func(c): c["note"] = t.left(24)))])
		more.append(["Endereza con normalidad" if d.get("nu", false) else "No se endereza", func(): Game.edit(u, func(c): c["nu"] = not c.get("nu", false))])
		more.append(["Cambiar de fila", [["Criaturas", func(): Game.move(u, "bf", {"row": 0})], ["En medio", func(): Game.move(u, "bf", {"row": 1})], ["Tierras", func(): Game.move(u, "bf", {"row": 2})]]])
	else:
		var land := Game.default_row(d) == 2
		it.append([("Jugar" if land else "Lanzar") + many, func(): play(u)])
		if two:
			it.append(["Jugar por la otra cara", func():
				Game.edit([d.u], func(c): c["f"] = 1)
				Game.move([d.u], "bf", {"cast": true})])
		if z == "hand":
			if str(Cards.face(d.s, 0).get("or", "")).to_lower().contains("cycling"):
				it.append(["Ciclar", func(): Game.cycle(d.u)])
			it.append(["Descartar" + many, func(): Game.move(u, "gy")])
		more.append(["Poner en mesa sin lanzar", func(): Game.move(u, "bf", {"put": true})])
		more.append(["Poner en mesa girada", func(): Game.move(u, "bf", {"tapped": true})])
		more.append(["Poner en mesa boca abajo", func(): Game.move(u, "bf", {"fd": true, "row": 0})])
		more.append(["Enseñar a todos", func(): _reveal(u)])
		more.append(["Enseñar solo a", _per_player(func(p): _reveal(u, p))])
		if d.has("cm"):
			it.append(["Impuesto: sumar 2", func(): _tax(d.u, 1)])
			it.append(["Impuesto: quitar 2", func(): _tax(d.u, -1)])
	it.append(["¿Qué hace esta carta?", func(): explain(d)])
	if d.get("s", "") != "":
		more.append(["Ver en Scryfall", func(): OS.shell_open("https://scryfall.com/card/" + d.s)])
	it.append(["Mover a", _to_items(u, z)])
	it.append(["Más", more])
	UI.menu(self, it, at)

const COUNTERS := ["+1/+1", "-1/-1", "lealtad", "carga", "tiempo", "escudo", "aturdimiento", "aceite", "saber", "fe", "huevo", "página"]

## Resolver lo que ha saltado; y, aunque no conste, cualquier trigger de la carta.
func _trigger_items(d: Dictionary) -> Array:
	var cut := func(x: String) -> String: return x if x.length() < 64 else x.left(61) + "..."
	var it: Array = []
	var due := Watch.waiting(d.u)
	if due.size() == 1:
		var p: Dictionary = due[0]
		var times: int = maxi(1, int(p.get("times", 1)))
		var mt := _mates(d, p)
		if mt.size() > 0:
			it.append([Lang.x("Resolver los %d a la vez: %s") % [times + _times_of(mt), cut.call(Watch.text_of(p))], func(): resolve_trigger(d, p, mt)])
			it.append(["Resolver solo el de esta", func(): resolve_trigger(d, p)])
		else:
			it.append(["Resolver trigger%s: %s" % [" (%d veces)" % times if times > 1 else "", cut.call(Watch.text_of(p))], func(): resolve_trigger(d, p)])
	elif due.size() > 1:
		it.append(["Resolver trigger (%d)..." % due.size(), func(): choose_trigger(d)])
	if it.size() > 0:
		it.append("-")
	return it

## Con varios, se elige en una ventana donde se lee cada uno entero.
func choose_trigger(d: Dictionary, u := []) -> void:
	var due := Watch.waiting(d.u)
	var rest: Array = Watch.triggers(d).filter(func(q): return not due.any(func(p): return p.i == q.i)).map(func(q): return {"u": d.u, "i": q.i})
	var l: Array = []
	for p in due:
		var times: int = maxi(1, int(p.get("times", 1)))
		var mt := _mates(d, p)
		if mt.size() > 0:
			l.append([Watch.text_of(p), Lang.x("Ha saltado en %d: se hacen a la vez") % (mt.size() + 1), func(): resolve_trigger(d, p, mt)])
		l.append([Watch.text_of(p), "Ha saltado %d veces" % times if times > 1 else ("Ha saltado" if mt.is_empty() else "Solo el de esta"), func(): resolve_trigger(d, p)])
	# a mano, para todas las iguales del montón o de la selección
	var twins: Array = u.filter(func(x): return x != d.u and not Game.find(x).is_empty() and Game.find(x)[2].n == d.n)
	for p in rest:
		if twins.size() > 0:
			l.append([Watch.text_of(p), Lang.x("Para las %d a la vez") % (twins.size() + 1), func(): resolve_trigger(d, p, twins.map(func(x): return {"u": x, "i": p.i}))])
		l.append([Watch.text_of(p), "", func():
			Report.by_hand(d, Watch.text_of(p))
			resolve_trigger(d, p)])
	if l.size() == 1:
		l[0][2].call()
	elif l.size() > 1:
		_choose("¿Qué trigger haces?", l)

## l: [[texto, nota, lo que hace], ...]
func _choose(title: String, l: Array) -> void:
	var v := UI.dialog(self, title, 720)
	for x in l:
		if x[1] != "":
			v.add_child(UI.label(x[1], 15, UI.LIGHT))
		var b := UI.button(x[0], func():
			UI.close(v)
			x[2].call(), x[1] != "")
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(700, 0)
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		v.add_child(b)

## Habilidades que se activan pagando, y lo que dice un conjuro o instantáneo.
func _effect_items(d: Dictionary, z: String) -> Array:
	var cut := func(x: String) -> String: return x if x.length() < 70 else x.left(67) + "..."
	var it: Array = []
	var abs := Resolver.abilities(d).filter(func(a): return a.zone == z)
	if abs.size() == 1:
		it.append(["Usar: " + cut.call(abs[0].text), func(): use_ability(d, abs[0])])
	elif abs.size() > 1:
		it.append(["Usar una habilidad...", func(): _choose("¿Qué habilidad usas?", abs.map(func(a): return [a.text, "", func(): use_ability(d, a)]))])
	if z != "bf" and Resolver.spell(d) != "":
		if z == "hand" or z == "cmd":
			it.append(["Lanzar y hacer su efecto", func():
				if not await play([d.u], false):
					return
				_after_stack(d, Resolver.spell(d))])
		elif z == "gy":
			it.append(["Hacer su efecto", func():
				Game.say("hace el efecto de %s." % Game.tag(d))
				_carry(d, Resolver.spell(d), Resolver.shown(d))])
	return it

func use_ability(d: Dictionary, a: Dictionary) -> void:
	if resolving:
		show_toast("Acaba antes con el efecto de ahora")
		return
	var off := Extra.dead_ability(d) if Game.me.mode != "manual" and a.get("zone", "") == "bf" else ""
	if off != "":
		show_toast(Lang.x("%s no deja usar esa habilidad") % off)
		return
	var only := Combat.rx("activate only if (" + Extra.COND + ")").search(str(a.get("raw", a.text)).to_lower())
	if only and Game.me.mode != "manual" and not Extra.when(only.get_string(1), d, Game.pid):
		if not await ask_yes("No se cumple la condición", str(a.text), "Usarla igualmente", "Dejarla"):
			return
	resolving = true
	var r := Resolver.new(self)
	add_child(r)
	var ok: bool = await r.pay(d, a)
	r.queue_free()
	resolving = false
	if ok:
		var id := Game.stack_push(d, "abil") if not a.eff.begins_with("add ") else ""
		if id != "" and not Net.local and not await Game.resolved(id):
			return
		await _carry(d, a.eff, a.text)

## Hace un efecto y, si no lo entiende, enseña el texto.
func _carry(d: Dictionary, eff: String, say: String, times := 1, cause := "", amt := 0, born := "", more := []) -> void:
	if resolving:
		show_toast("Acaba antes con el efecto de ahora")
		return
	resolving = true
	var kept: Array = Watch.pend.duplicate(true)
	var stored: Array = Watch.credits.duplicate(true)
	var r := Resolver.new(self)
	add_child(r)
	r.say = say
	r.cause = cause
	r.tally = amt
	r.born = born
	var tk := "t" + str(d.get("u", ""))
	Watch.counts[tk] = int(Watch.counts.get(tk, 0)) + 1
	Watch.nth = int(Watch.counts[tk])
	var ok := true
	r.batch = times
	for x in more:
		r.batch += int(x[1])
	for x in [[d, times, cause, amt, born]] + more:
		r.cause = x[2]
		r.tally = x[3]
		r.born = x[4]
		var now := Game.find(str(x[0].get("u", "")))
		for i in int(x[1]):
			r.asked = 0
			ok = await r.run(now[2] if not now.is_empty() else x[0], eff) and ok
	r.queue_free()
	for k in kept:
		if not Watch.pend.any(func(x): return x.u == k.u and x.i == k.i):
			Watch.pend.append(k)
	Watch.credits = stored
	Watch.updated.emit()
	resolving = false
	if not ok:
		_by_you(say)

func _by_you(say: String) -> void:
	var v := UI.dialog(self, "Este tienes que hacerlo tú", 560)
	var l := UI.label(say, 19)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	v.add_child(l)

# ---------------------------------------------------------------- modo automático

var _auto_key := ""
var _auto_on := false

func _busy() -> bool:
	return resolving or _auto_on or get_children().any(func(c): return c is ColorRect and c.visible and not c.is_queued_for_deletion() and c.z_index >= 20)

## Endereza, roba y hace los triggers que entiende. Lo demás lo deja con su aviso.
func _auto() -> void:
	if Game.me.mode != "auto" or not Game.in_game() or Net.paused or Game.me.dead or _busy() or get_viewport().gui_is_dragging():
		return
	_auto_on = true
	await _auto_step()
	_auto_on = false

var _keep: PanelContainer

## La mano inicial la decide el jugador antes de que nada se mueva.
func _ask_keep() -> bool:
	if Game.me.get("kept", "") == Game.me.gid or int(Game.table.turn) > 1:
		if is_instance_valid(_keep):
			_keep.queue_free()
		return true
	if not is_instance_valid(_keep):
		_keep = PanelContainer.new()
		_keep.z_index = 5
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		_keep.add_child(h)
		h.add_child(UI.label("¿Te quedas esta mano?", 18))
		h.add_child(UI.button("Me la quedo", func():
			Game.set_me({"kept": Game.me.gid})
			_opening(), true))
		h.add_child(UI.button("Mulligan", Game.mulligan))
		add_child(_keep)
		_keep.reset_size()
	_keep.position = Vector2(hand_box.position.x + (hand_box.size.x - _keep.size.x) / 2, hand_box.position.y - _keep.size.y - 6)
	return false

## Cartas con las que se puede empezar en la mesa.
func _opening() -> void:
	for c in Game.me.zones.hand.duplicate():
		if Combat.rx("opening hand[^.]*you may begin the game with").search(Combat.text(c)):
			if Combat.text(c).contains("not the starting player") and Game.table.active == Game.pid:
				continue
			if await ask_yes("Mano inicial", Lang.x("¿Empiezas con %s en la mesa?") % Cards.display_name(c.s, c.n), "Sí", "No"):
				Game.move([c.u], "bf", {"put": true})
				if Combat.text(c).contains("exile a card from your hand"):
					var r := Resolver.new(self)
					add_child(r)
					for x in await r.cards("¿Qué carta exilias?", Game.me.zones.hand.map(func(q): return [Game.pid, q])):
						Game.move([x[1].u], "ex")
					r.queue_free()

var _dueing := false
## Lo aplazado que ya toca, y las criaturas atadas a un aura que se ha ido.
func _later_step() -> void:
	if _dueing or resolving or not Game.in_game():
		return
	var lost: Array = Game.me.zones.bf.filter(func(c): return c.has("bind") and Game.find(c.bind).is_empty() or c.has("bind") and Game.find(c.bind)[0] != "bf").map(func(c): return c.u)
	if lost.size() > 0:
		Game.move(lost, "gy", {"sac": true})
	var l := Rules.due()
	if l.is_empty():
		return
	_dueing = true
	Game.set_me({"dly": Game.me.dly.filter(func(d): return not l.has(d))})
	for d in l:
		var m := Combat.rx("^(?:you may )?(exile|sacrifice|return|destroy) (it|them|that token|those tokens|the tokens?|that creature|those creatures|~)").search(d.eff)
		var pay := Combat.rx("^pay ((?:\\{[^}]+\\})+)\\. if you don't, you lose the game").search(d.eff)
		if pay:
			if await ask_yes(Cards.display_name(d.src.s, d.src.n), Lang.x("Tienes que pagar %s o pierdes la partida.") % pay.get_string(1).to_upper(), "Pagar", "No puedo: pierdo"):
				Purse.owe(pay.get_string(1).to_upper(), 0, d.src, true)
				Game._commit()
			else:
				Game.concede()
		elif m:
			var act: String = {"exile": "ex", "return": "hand"}.get(m.get_string(1), "gy")
			Game.say("%s: %s." % [Game.tag(d.src), Lang.x("toca lo que estaba pendiente")])
			for x in ([[Game.pid, d.src.u]] if m.get_string(2) == "~" else d.u):
				if x[0] == Game.pid:
					if not Game.find(x[1]).is_empty() and Game.find(x[1])[0] == "bf":
						Game.move([x[1]], act, {"sac": true} if m.get_string(1) == "sacrifice" else {})
				else:
					Game.tell(x[0], {"act": act, "u": [x[1]], "src": d.src}, "do" if Game.is_bot(x[0]) else "ask")
		else:
			await _carry(d.src, d.eff, d.eff)
	_dueing = false

func _auto_step() -> void:
	# mientras haya algo en la pila, los demás pueden responder
	if not Net.local and Game.stack_all().any(func(e): return e.kind != "trig"):
		return
	if not _ask_keep():
		return
	await _auto_triggers()
	var key := Game._turn_key()
	if Game.table.active != Game.pid or int(Game.table.turn) < 1 or _auto_key == key:
		return
	_auto_key = key
	if int(Game.table.phase) > 0:
		return
	if Game.me.zones.bf.any(func(c): return c.t and not c.get("nu", false)):
		Game.untap_all()
	for ph in [1, 2, 3]:
		await get_tree().create_timer(0.45).timeout
		if not is_inside_tree() or Game._turn_key() != key or int(Game.table.phase) != ph - 1 or Game.me.mode != "auto":
			return
		Game.set_phase(ph)
		if ph == 2 and not Game.me.zones.bf.any(func(c): return Combat.text(c).contains("skip your draw step")):
			Game.draw_cards(1)
		await _auto_triggers()

func _auto_triggers() -> void:
	for i in 40:
		var l: Array = Watch.pend.filter(func(p): return not p.get("skip", false))
		if l.is_empty() or not is_inside_tree():
			return
		var p: Dictionary = l[0]
		p["skip"] = true
		var f := Game.find(p.u)
		if p.u != Watch.MONARCH and f.is_empty():
			continue
		var d: Dictionary = {} if f.is_empty() else f[2]
		var eff := "draw a card"
		if p.u != Watch.MONARCH:
			for q in Watch.triggers(d):
				if q.i == p.i:
					eff = q.eff
			var pl := Resolver.plan(eff)
			if not eff.contains("•") and (pl.steps.is_empty() or pl.rest.size() > 0):
				if p.get("quiet", false):
					Watch.done(p)
				continue
			if eff.contains("you may") and not eff.contains("you may pay"):
				var r := Resolver.new(self)
				add_child(r)
				var twins := _mates(d, p) if not f.is_empty() else []
				r.batch = 1 + twins.size()
				r.src = d if d is Dictionary else {}
				r.say = Watch.text_of(p)
				var yes := await r._pick_one("¿Lo haces?", [Lang.x("Hacerlo")], true, "No hacerlo")
				var joined := r.batch > 1 or twins.is_empty()
				r.queue_free()
				if not joined:
					# uno a uno: este ya está decidido, los demás se preguntan luego
					if yes == "":
						Watch.done(p)
					else:
						await resolve_trigger(d, p)
					continue
				if yes == "":
					Watch.done(p)
					for q in twins:
						Watch.done(q)
					continue
		if Watch.pend.has(p):
			var mt := _mates(d, p) if not f.is_empty() else []
			for q in mt:
				q["skip"] = true
			await resolve_trigger(d, p, mt)
		await get_tree().create_timer(0.25).timeout

## Los demás triggers iguales que esperan: misma carta, misma línea.
func _mates(d: Dictionary, p: Dictionary) -> Array:
	var o: Array = []
	for q in Watch.pend:
		if q == p or q.u == p.u or int(q.i) != int(p.i) or q.u == Watch.MONARCH or bool(q.missed) != bool(p.get("missed", false)):
			continue
		var f := Game.find(q.u)
		if not f.is_empty() and f[2].n == d.get("n", "") and int(f[2].get("f", 0)) == int(d.get("f", 0)) and f[2].get("gt", "") == d.get("gt", ""):
			o.append(q)
	return o

func _times_of(l: Array) -> int:
	var n := 0
	for q in l:
		n += maxi(1, int(q.get("times", 1)))
	return n

func resolve_trigger(d: Dictionary, p: Dictionary, mates := []) -> void:
	if resolving:
		show_toast("Acaba antes con el trigger de ahora")
		return
	resolving = true
	var eff := ""
	if p.u == Watch.MONARCH:
		eff = "venture into the dungeon" if int(p.i) == 1 else "draw a card"
	else:
		for q in Watch.triggers(d):
			if q.i == p.i:
				eff = q.eff
				break
		if eff == "":
			eff = str(p.get("eff", ""))
	var say := Watch.text_of(p)
	Watch.done(p)
	var more: Array = []
	for q in mates:
		var g := Game.find(q.u)
		if not g.is_empty():
			more.append([g[2], maxi(1, int(q.get("times", 1))), str(q.get("from", "")), int(q.get("amt", 0)), str(q.get("born", ""))])
			Watch.done(q)
	if p.u != Watch.MONARCH:
		var many := maxi(1, int(p.get("times", 1))) + _times_of(mates)
		Game.say("resuelve el trigger de %s." % Game.tag(d) if many == 1 else "resuelve %d triggers de %s a la vez." % [many, Game.tag(d)])
		Game.stack_push(d, "trig")
	resolving = false
	await _carry(d, eff, say, maxi(1, int(p.get("times", 1))), str(p.get("from", "")), int(p.get("amt", 0)), str(p.get("born", "")), more)
	# la saga que ha contado su último capítulo se sacrifica
	var f := Game.find(p.u)
	if not f.is_empty() and f[0] == "bf" and Game.me.mode != "manual":
		var most := 0
		for q in Watch.triggers(f[2]):
			for e in q.evs:
				if e.e == "chapter":
					most = maxi(most, e.n.max())
		if most > 0 and int(f[2].get("c", {}).get("capítulo", 0)) >= most and not Watch.pend.any(func(x): return x.u == p.u):
			Game.move([p.u], "gy", {"sac": true})
var resolving := false

## Todos los que ya han saltado, uno detrás de otro.
func resolve_all() -> void:
	for p in Watch.pend.filter(func(x): return x.missed):
		var f := Game.find(p.u)
		if p.u == Watch.MONARCH or not f.is_empty():
			await resolve_trigger({} if f.is_empty() else f[2], p)

func _counter_items(d: Dictionary, u: Array) -> Array:
	var have: Dictionary = d.get("c", {})
	var it: Array = []
	for k in have:
		it.append(["Quitar uno de %s (tiene %d)" % [k, int(have[k])], func(): Game.counter(u, k, -1)])
	if have.size() > 0:
		if have.size() > 1:
			for k in have:
				it.append(["Duplicar %s (pasa a %d)" % [k, int(have[k]) * 2], func(): Game.double_counters(u, k)])
			it.append(["Duplicar todos los contadores", func(): Game.double_counters(u)])
		else:
			it.append(["Duplicar %s (pasa a %d)" % [have.keys()[0], int(have.values()[0]) * 2], func(): Game.double_counters(u, have.keys()[0])])
		it.append("-")
	for k in have.keys() + COUNTERS.slice(0, 7).filter(func(x): return not have.has(x)):
		it.append(["Poner " + k, func(): Game.counter(u, k, 1)])
	it.append(["Más tipos", COUNTERS.slice(7).map(func(k): return ["Poner " + k, func(): Game.counter(u, k, 1)])])
	it.append("-")
	it.append(["Otro, o poner varios...", func(): _other_counter(u)])
	return it

## Lo que se hace con varias iguales a la vez.
func _heap_items(heap: Array, d: Dictionary) -> Array:
	var some := func(title: String, cb: Callable): return func(): _num(title, "Hacerlo", func(n): cb.call(heap.slice(-mini(n, heap.size()))))
	var turn := "Enderezar" if d.t else "Girar"
	var it: Array = [[turn + " todas", func(): Game.tap(heap)], [turn + " varias...", some.call("¿Cuántas?", func(l): Game.tap(l))], "-",
		["Sacrificar varias...", some.call("¿Cuántas sacrificas?", func(l): Game.move(l, "gy", {"sac": true}))], ["Sacrificar todas", func(): Game.move(heap, "gy", {"sac": true})], "-",
		["Elegirlas todas", func(): select(heap)], ["Elegir varias...", some.call("¿Cuántas?", func(l): select(l))]]
	if Game.is_creature(d):
		it.append(["Atacar con todas a", _per_player(func(p): strike(heap, p))])
	if d.has("px"):
		it.append(["Deshacer el montón", func(): Game.spread(heap)])
	return it

func _double_items(u: Array) -> Array:
	return [["Solo la fuerza", func(): Game.double_power(u, true, false)], ["Solo la resistencia", func(): Game.double_power(u, false, true)],
		["Fuerza y resistencia", func(): Game.double_power(u, true, true)]]

## "{2}: BBBBB", "UG, 1 vida"
func _mana_text(o: Dictionary) -> String:
	var g := ""
	for k in o.get:
		k = k.trim_suffix("p")
		g += "{%s}" % (Lang.x("cualquiera") if k.length() >= 5 else "/".join(Array(k.split(""))))
	return (o.cost + " -> " if o.cost != "" else "") + g + (", " + Lang.x("%d vidas" % int(o.life)) if int(o.get("life", 0)) > 0 else "") + (", " + Lang.x("se sacrifica") if o.gone else "")

func _base_dialog(u: Array) -> void:
	if u.is_empty():
		return
	var f := Game.find(u[0])
	if f.is_empty():
		return
	var now := Combat.pt(f[2]) - Combat.extra(f[2]) - Aura.bonus(f[2])
	var v := UI.dialog(self, "Fuerza y resistencia base", 440)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	var n: Array = []
	for i in 2:
		var s := SpinBox.new()
		s.max_value = 999
		s.value = [now.x, now.y][i]
		if i == 1:
			h.add_child(UI.label("/", 22))
		h.add_child(s)
		n.append(s)
	v.add_child(UI.label("Los contadores y los +1/+1 se suman encima.", 16, UI.SOFT))
	for k in [[true, "Hasta final de turno"], [false, "Mientras siga en la mesa"]]:
		v.add_child(UI.button(k[1], func():
			for s in n:
				s.apply()
			Game.set_base(u, int(n[0].value), int(n[1].value), k[0])
			UI.close(v), k[0]))

func _pump_items(d: Dictionary, u: Array) -> Array:
	var list := func(fixed: bool) -> Array:
		var o: Array = []
		for q in [[1, 0], [0, 1], [1, 1], [2, 0], [2, 2], [3, 3], [-1, 0], [-1, -1]]:
			o.append(["%+d/%+d" % q, func(): _pump(u, q[0], q[1], fixed)])
		o.append(["Otra cantidad...", func(): _pump_ask(u, fixed)])
		return o
	var it: Array = [["Hasta final de turno", list.call(false)], ["Mientras siga en la mesa", list.call(true)]]
	it.append(["Cambiar la base...", func(): _base_dialog(u)])
	it.append(["Duplicar", _double_items(u)])
	it.append(["Dar habilidades...", func(): _grant_dialog(u)])
	if d.has("tp") or d.has("pp") or d.has("tk") or d.has("pk") or d.has("bp") or d.has("bt"):
		it.append(["Quitar los cambios", func(): Game.edit(u, func(c):
			c.erase("tp")
			c.erase("bp")
			c.erase("bt")
			c.erase("pp")
			c.erase("tk")
			c.erase("pk"))])
	return it

## Casillas de fuerza, resistencia y habilidades. Devuelve cómo leerlas.
func _power_form(v: VBoxContainer, p: int, t: int, kw: Array) -> Callable:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	var sp: Array = []
	for x in [["Fuerza", p], ["Resistencia", t]]:
		h.add_child(UI.label(x[0], 18))
		var n := SpinBox.new()
		n.min_value = -99
		n.max_value = 99
		n.value = x[1]
		n.custom_minimum_size.x = 100
		h.add_child(n)
		sp.append(n)
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 14)
	v.add_child(g)
	var boxes := {}
	for k in Aura.KW:
		var c := CheckBox.new()
		c.text = k[1]
		c.button_pressed = kw.has(k[0])
		c.size_flags_horizontal = SIZE_EXPAND_FILL
		g.add_child(c)
		boxes[k[0]] = c
	return func() -> Array:
		for n in sp:
			n.apply()
		return [int(sp[0].value), int(sp[1].value), boxes.keys().filter(func(k): return boxes[k].button_pressed)]

func _grant_dialog(u: Array) -> void:
	if u.is_empty():
		show_toast("No tienes criaturas en la mesa")
		return
	var v := UI.dialog(self, "Dar a %d criaturas" % u.size() if u.size() > 1 else "Dar a la criatura", 620)
	var read := _power_form(v, 0, 0, [])
	var o := OptionButton.new()
	o.add_item("Hasta final de turno")
	o.add_item("Mientras siga en la mesa")
	v.add_child(o)
	v.add_child(UI.button("Aplicar", func():
		var r: Array = read.call()
		if r[0] != 0 or r[1] != 0 or r[2].size() > 0:
			Game.grant(u, r[0], r[1], r[2], o.selected == 1)
		UI.close(v), true))

func _fx_dialog(d: Dictionary) -> void:
	var v := UI.dialog(self, "Efecto para toda la mesa", 640)
	var l := UI.label("Dura mientras esta carta siga en la mesa, y cuenta también para lo que entre después.", 17, UI.SOFT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	var auto: Array = Aura.parse(Combat.text(d))
	var now: Dictionary = d.fx if d.has("fx") else (auto[0] if auto.size() > 0 else {"p": 0, "t": 0, "kw": [], "who": "mine"})
	if not d.has("fx") and auto.size() > 0:
		v.add_child(UI.label("Ya se aplica solo por lo que dice la carta. Cámbialo si no es correcto.", 17, UI.LIGHT))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 8)
	v.add_child(g)
	var pick := func(title: String, opts: Array, sel: int) -> OptionButton:
		g.add_child(UI.label(title, 18))
		var o := OptionButton.new()
		o.size_flags_horizontal = SIZE_EXPAND_FILL
		for x in opts:
			o.add_item(x)
		o.select(maxi(0, sel))
		g.add_child(o)
		return o
	var whats := [["", "Criaturas"], ["land", "Tierras"], ["artifact", "Artefactos"], ["enchantment", "Encantamientos"], ["treasure", "Tesoros"], ["token", "Fichas"]]
	var who := [["mine", false, "Las mías"], ["mine", true, "Las mías, menos esta"], ["all", false, "Las de todos"], ["foes", false, "Las de los rivales"]]
	if d.get("a", "") != "":
		who.append(["host", false, "Solo la carta a la que está anexada"])
	g.add_child(UI.label("De qué tipo de criatura", 18))
	var kin := LineEdit.new()
	kin.placeholder_text = "Todos. O escribe uno: Trasgo, Elf..."
	var odd: Array = ["token", "nontoken", "legendary", "artifact"] + Aura.COL.keys()
	var was: Array = now.get("need", []).filter(func(x): return not x in odd)
	kin.text = Kin.shown(str(was[0])) if was.size() > 0 else ""
	var kr := HBoxContainer.new()
	kr.size_flags_horizontal = SIZE_EXPAND_FILL
	kin.size_flags_horizontal = SIZE_EXPAND_FILL
	kr.add_child(kin)
	kr.add_child(UI.button("Los míos...", func(): _kin_dialog("¿Qué tipo de criatura eliges?", func(k): kin.text = Kin.shown(str(k)))))
	g.add_child(kr)
	var kinds := [["", "En nada"], ["creature", "En criaturas"], ["enchantment", "En encantamientos"], ["artifact", "En artefactos"]]
	var o1: OptionButton = pick.call("A qué cartas", whats.map(func(x): return x[1]), whats.map(func(x): return x[0]).find(now.get("what", "")))
	var iw := 0
	for i in who.size():
		if who[i][0] == now.who and who[i][1] == bool(now.get("other", false)):
			iw = i
	var o2: OptionButton = pick.call("De quién", who.map(func(x): return x[2]), iw)
	var o3: OptionButton = pick.call("Se convierten", kinds.map(func(x): return x[1]), kinds.map(func(x): return x[0]).find(now.get("as", "")))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.add_child(UI.label("de", 18))
	var nums: Array = []
	for x in [now.get("bp", 1), now.get("bt", 1)]:
		var n := SpinBox.new()
		n.max_value = 99
		n.value = int(x)
		n.custom_minimum_size.x = 90
		if nums.size() > 0:
			h.add_child(UI.label("/", 18))
		h.add_child(n)
		nums.append(n)
	var mv := CheckBox.new()
	mv.text = "Igual a su coste"
	mv.button_pressed = now.get("mv", false)
	h.add_child(mv)
	v.add_child(h)
	var o4: OptionButton = pick.call("Cuándo", ["Todo el rato", "Solo durante mi turno"], 1 if now.get("when", "") == "mine" else 0)
	h.visible = o3.selected == 1
	o3.item_selected.connect(func(i): h.visible = i == 1)
	v.add_child(UI.label("Y además les da", 18, UI.SOFT))
	var read := _power_form(v, int(now.p), int(now.t), now.kw)
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", 10)
	v.add_child(b)
	b.add_child(UI.button("Aplicar", func():
		var r: Array = read.call()
		for n in nums:
			n.apply()
		var same: bool = who[o2.selected][0] == now.who and whats[o1.selected][0] == now.get("what", "")
		Game.set_fx(d.u, {"p": r[0], "t": r[1], "kw": r[2], "who": who[o2.selected][0], "other": who[o2.selected][1], "need": (now.get("need", []).filter(func(x): return x in odd) if same else []) + ([Kin.eng(kin.text)] if kin.text.strip_edges() != "" else []),
			"what": whats[o1.selected][0], "as": kinds[o3.selected][0], "bp": int(nums[0].value), "bt": int(nums[1].value), "mv": mv.button_pressed, "when": "mine" if o4.selected == 1 else ""})
		UI.close(v), true))
	if d.has("fx"):
		b.add_child(UI.button("Quitar el efecto", func():
			Game.set_fx(d.u, {})
			UI.close(v)))

func _pump(u: Array, p: int, t: int, fixed: bool) -> void:
	if fixed:
		Game.pump_fixed(u, p, t)
	else:
		Game.pump(u, p, t)

func _pump_ask(u: Array, fixed := false) -> void:
	UI.ask_text(self, "Cambio de fuerza y resistencia", "+1/+0", "Aplicar", func(t: String):
		var m := Combat.rx("^\\s*([+-]?\\d+)\\s*[/ ]\\s*([+-]?\\d+)\\s*$").search(t)
		if m:
			_pump(u, int(m.get_string(1)), int(m.get_string(2)), fixed)
		else:
			show_toast("Escríbelo así: +1/+0"))

## Carta bajo el ratón (o las elegidas) para los atajos.
func _under() -> Array:
	if is_instance_valid(hovered) and hovered.owner_pid == Game.pid and hovered.get_global_rect().grow(20).has_point(get_global_mouse_position()):
		return group(hovered)
	return selection.duplicate()

func _transform(u: Array) -> void:
	var fn := func(c): c["f"] = 1 - int(c.get("f", 0))
	Game.edit(u, fn, "transforma %s.")
	Game.act("change")

func _tax(u: String, d: int) -> void:
	Game.mark()
	Game.me.tax[u] = maxi(0, int(Game.me.tax.get(u, 0)) + d)
	Game.set_me({})

func _flip(u: Array) -> void:
	var fn := func(c):
		if c.get("fd", false):
			c.erase("fd")
		else:
			c["fd"] = true
	Game.edit(u, fn, "da la vuelta a %s.")

func _other_counter(u: Array) -> void:
	var v := UI.dialog(self, "Poner contadores", 460)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	var e := LineEdit.new()
	e.placeholder_text = "Tipo: +1/+1, veneno, oro..."
	e.max_length = 14
	e.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(e)
	var n := SpinBox.new()
	n.min_value = 1
	n.max_value = 999
	h.add_child(n)
	var go := func(sg: int):
		var k := e.text.strip_edges().to_lower()
		Game.counter(u, k if k != "" else "+1/+1", sg * int(n.value))
		UI.close(v)
	var h2 := HBoxContainer.new()
	h2.add_theme_constant_override("separation", 10)
	v.add_child(h2)
	h2.add_child(UI.button("Poner", func(): go.call(1), true))
	h2.add_child(UI.button("Quitar", func(): go.call(-1)))
	e.text_submitted.connect(func(_t): go.call(1))
	e.grab_focus()

func _point_menu(from: String) -> Array:
	var o: Array = []
	for p in Game.table.order:
		if not Game.state(p).has("zones"):
			continue
		var sub: Array = [["Al jugador", func(): Game.point(from, p)]]
		for c in Game.state(p).zones.bf:
			if c.u != from and sub.size() < 28 and int(c.get("r", 0)) != 2:
				sub.append([Cards.display_name(c.s, c.n) if c.n != "" else "Boca abajo", func(): Game.point(from, c.u)])
		o.append([Game.pname(p), sub])
	return o

func _point_from(to: String) -> Array:
	var o: Array = []
	for c in Game.me.zones.bf:
		if int(c.get("r", 0)) != 2 and o.size() < 28:
			o.append([Cards.display_name(c.s, c.n), func(): Game.point(c.u, to)])
	if o.is_empty():
		o.append(["No tienes permanentes", Callable()])
	return o

# ---------------------------------------------------------------- montones

## Jugar la de arriba, si algo mío lo permite.
func _top_items() -> Array:
	if Game.me.zones.lib.is_empty() or not (Extra.sees() or Extra.lets(Game.me.zones.lib[0], "lib") != null):
		return []
	var c: Dictionary = Game.me.zones.lib[0]
	var o: Array = [["Ver la de arriba", func(): explain(c)]]
	if Extra.lets(c, "lib") != null:
		o.push_front([Lang.x("Jugar %s") % Cards.display_name(c.s, c.n), func(): play([c.u])])
	return o + ["-"]

func _library_items() -> Array:
	var top1 := func(): return Game.me.zones.lib.slice(0, 1).map(func(c): return c.u)
	return [
		["Robar varias...", func(): _num("Robar cartas", "Robar", func(n): Game.draw_cards(n))],
		["Scry (adivinar)...", func(): _num("¿Scry de cuánto?", "Mirar", func(n): peek(n, false))],
		["Surveil (vigilar)...", func(): _num("¿Surveil de cuánto?", "Mirar", func(n): peek(n, true))],
		["Milear (moler)...", func(): _num("Milear cartas", "Milear", func(n): Game.top_to(n, "gy"))],
		["Mirar las de arriba...", func(): _num("Mirar las de arriba", "Mirar", func(n): browse(Game.pid, "lib", n))],
		"-",
		["Buscar una carta", func(): browse(Game.pid, "lib")],
		["Buscar una tierra", func(): browse(Game.pid, "lib", 0, true)],
		["Barajar", Game.shuffle_library],
		"-",
		["Cascada...", func(): _mv("Cascada: ¿valor de maná del hechizo?", func(n): dig("Cascada %d" % n, func(k): return not _land(k) and int(k.get("cmc", 0)) < n))],
		["Más", [
			["Descubrir (discover)...", func(): _mv("¿Descubrir de cuánto?", func(n): dig("Descubrir %d" % n, func(k): return not _land(k) and int(k.get("cmc", 0)) <= n))],
			["Enseñar hasta que salga", [
				["Una tierra", func(): dig("Hasta una tierra", _land)],
				["Una carta que no sea tierra", func(): dig("Hasta una que no sea tierra", func(k): return not _land(k))],
				["Una criatura", func(): dig("Hasta una criatura", func(k): return str(k.get("type", "")).contains("Creature"))],
				["Un artefacto", func(): dig("Hasta un artefacto", func(k): return str(k.get("type", "")).contains("Artifact"))],
				["Un encantamiento", func(): dig("Hasta un encantamiento", func(k): return str(k.get("type", "")).contains("Enchantment"))],
				["Un instantáneo o conjuro", func(): dig("Hasta un instantáneo o conjuro", func(k): return str(k.get("type", "")).contains("Instant") or str(k.get("type", "")).contains("Sorcery"))]]],
			"-",
			["Enseñar la de arriba", func(): _reveal(top1.call())],
			["Jugar la de arriba", func(): play(top1.call())],
			["Manifestar la de arriba", func(): Game.move(top1.call(), "bf", {"fd": true, "row": 0})],
			["Exiliar de arriba...", func(): _num("Exiliar cartas", "Exiliar", func(n): Game.top_to(n, "ex"))],
			["Exiliar de arriba, boca abajo...", func(): _num("Exiliar boca abajo", "Exiliar", func(n): Game.top_to(n, "ex", true))],
			"-",
			["Mulligan", Game.mulligan]]],
	]

func _land(k: Dictionary) -> bool:
	return str(k.get("type", "")).split("//")[0].contains("Land")

func _mv(title: String, cb: Callable) -> void:
	UI.ask_text(self, title, str(Game.last_mv), "Buscar", func(t):
		if t.is_valid_int() and int(t) >= 0:
			cb.call(int(t)))

## Pasa cartas de arriba hasta dar con una que cumpla (cascada, descubrir...).
func dig(title: String, want: Callable) -> void:
	var passed: Array = []
	var hit := {}
	for c in Game.me.zones.lib:
		if want.call(Cards.db.get(c.s, {})):
			hit = c
			break
		passed.append(c)
	if hit.is_empty():
		show_toast("No queda ninguna carta así en tu biblioteca.")
		return
	Game.say("%s: pasa %d y encuentra %s." % [title.to_lower(), passed.size(), Game.tag(hit)])
	var v := UI.dialog(self, title, 620, false)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	v.add_child(h)
	var o := Control.new()
	o.custom_minimum_size = Vector2(250, 250 * CardView.RATIO)
	h.add_child(o)
	var cv := CardView.new()
	o.add_child(cv)
	cv.setup(hit, Game.pid, "reveal")
	cv.place(Vector2.ZERO, o.custom_minimum_size, 0, false)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(col)
	var txt := UI.label("Has pasado %d cartas: %s." % [passed.size(), ", ".join(passed.slice(0, 14).map(func(c): return Cards.display_name(c.s, c.n))) + ("..." if passed.size() > 14 else "")] if passed.size() > 0 else "Ha salido a la primera.", 16, UI.SOFT)
	txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	txt.custom_minimum_size.x = 340
	col.add_child(txt)
	var ids: Array = passed.map(func(c): return c.u)
	var land := _land(Cards.db.get(hit.s, {}))
	var opts: Array = [["Jugarla" if land else "Lanzarla", func(): play([hit.u])], ["A la mano", func(): Game.move([hit.u], "hand")],
		["Ponerla en el campo", func(): Game.move([hit.u], "bf", {"put": true})], ["Al fondo con las demás", func(): Game.move([hit.u], "lib", {"bottom": true})]]
	for i in opts.size():
		col.add_child(UI.button(opts[i][0], func():
			UI.close(v)
			Game.bury(ids)
			opts[i][1].call(), i == 0))

## Scry y surveil: cada carta se queda arriba o se va, con un clic.
func peek(n: int, surveil: bool) -> void:
	var cards: Array = Game.me.zones.lib.slice(0, n)
	if cards.is_empty():
		show_toast("Tu biblioteca está vacía.")
		return
	var word := "Surveil" if surveil else "Scry"
	Game.say("hace %s %d." % [word.to_lower(), cards.size()])
	var v := UI.dialog(self, "%s %d" % [word, cards.size()], 0, false)
	v.add_child(UI.label("Clic en una carta para mandarla %s. La primera es la de arriba; con < la adelantas." % ("al cementerio" if surveil else "al fondo"), 17, UI.SOFT))
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 12)
	var w := 190.0 if cards.size() < 5 else 140.0
	row.custom_minimum_size.x = minf(1180, cards.size() * (w + 12))
	v.add_child(row)
	var away := {}
	var st := {"o": cards}
	v.set_meta("away", away)
	var fill := func():
		for c in row.get_children():
			c.queue_free()
		for i in st.o.size():
			var c: Dictionary = st.o[i]
			var col := VBoxContainer.new()
			row.add_child(col)
			var b := Button.new()
			b.flat = true
			b.custom_minimum_size = Vector2(w, w * CardView.RATIO)
			col.add_child(b)
			var cv := CardView.new()
			cv.mouse_filter = MOUSE_FILTER_IGNORE
			b.add_child(cv)
			cv.setup(c, Game.pid, "peek")
			cv.place(Vector2.ZERO, b.custom_minimum_size, 0, false)
			cv.modulate = Color(0.45, 0.45, 0.5) if away.has(c.u) else Color.WHITE
			b.mouse_entered.connect(func(): preview(c))
			b.pressed.connect(func():
				if away.has(c.u):
					away.erase(c.u)
				else:
					away[c.u] = true
				v.get_meta("fill").call())
			var h := HBoxContainer.new()
			col.add_child(h)
			var l := UI.label(("Cementerio" if surveil else "Al fondo") if away.has(c.u) else "Arriba", 17, UI.SOFT if away.has(c.u) else UI.LIGHT, UI.bold)
			l.size_flags_horizontal = SIZE_EXPAND_FILL
			h.add_child(l)
			if i > 0:
				h.add_child(UI.button("<", func():
					st.o[i] = st.o[i - 1]
					st.o[i - 1] = c
					v.get_meta("fill").call()))
	v.set_meta("fill", fill)
	fill.call()
	v.add_child(UI.button("Listo", func():
		UI.close(v)
		Game.peeked(st.o, away.keys(), surveil), true))

func pile_menu(p: Pile) -> void:
	var it: Array = []
	if p.pid != Game.pid:
		if p.zone == "lib":
			return
		it = [["Ver", func(): browse(p.pid, p.zone)]]
	elif p.zone == "lib":
		it = _top_items() + _library_items()
	else:
		var all := func(): return Game.me.zones[p.zone].map(func(c): return c.u)
		it = [["Ver", func(): browse(Game.pid, p.zone)]]
		if p.zone == "cmd" and p.count > 0:
			card_menu(p.view)
			return
		if p.count > 0:
			it.append(["Barajar todo en la biblioteca", func():
				Game.move(all.call(), "lib")
				Game.shuffle_library()])
			it.append(["Todo a la mano", func(): Game.move(all.call(), "hand")])
			it.append(["Una al azar a la mano", func(): Game.move([all.call().pick_random()], "hand")])
			if p.zone == "gy":
				it.append(["Exiliar todo", func(): Game.move(all.call(), "ex")])
	UI.menu(self, it, get_global_mouse_position())

func _num(title: String, ok: String, cb: Callable) -> void:
	UI.ask_text(self, title, "1", ok, func(t):
		if t.is_valid_int() and int(t) > 0:
			cb.call(mini(int(t), 200)))

func browse(p: String, z: String, top := 0, lands := false) -> void:
	if browser.has("root") and is_instance_valid(browser.root):
		browser.root.queue_free()
	var title: String = Pile.NAMES.get(z, "Mano") + ("" if p == Game.pid else " de " + Game.pname(p))
	var ids: Array = []
	if top > 0:
		title = "Las %d de arriba" % top if top > 1 else "La de arriba"
		for c in Game.me.zones.lib.slice(0, top):
			ids.append(c.u)
		Game.say("mira %s de su biblioteca." % ("la carta de arriba" if top == 1 else "las %d cartas de arriba" % top))
		Game.act("look")
	elif z == "lib":
		if lands:
			title = "Buscar una tierra"
		Game.say("busca una tierra en su biblioteca." if lands else "busca en su biblioteca.")
		Game.act("look")
		Game.sig({"e": "search"})
	var v := UI.dialog(self, title, 930, z != "lib" or top > 0)
	browser = {"root": v.get_meta("root")}
	var search := LineEdit.new()
	search.placeholder_text = "Filtrar por nombre, tipo o texto"
	v.add_child(search)
	if top > 0:
		v.add_child(UI.label("La primera es la de arriba. Pulsa una carta para decidir adónde va.", 16, UI.SOFT))
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(930, clampf(size.y - 290, 300, 640))
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var g := GridContainer.new()
	g.columns = 6
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	sc.add_child(g)
	var fill := func():
		var q := search.text.to_lower()
		for c in g.get_children():
			c.queue_free()
		var l: Array = Game.state(p).get("zones", {}).get(z, []).duplicate()
		if top > 0:
			l = l.filter(func(c): return ids.has(c.u))
		elif z == "lib":
			l.sort_custom(func(a, b): return Cards.display_name(a.s, a.n) < Cards.display_name(b.s, b.n))
		elif z != "hand":
			l.reverse()
		if lands:
			l = l.filter(func(c): return Cards.is_type(c.s, "Land"))
		for c in l:
			if q != "":
				var k: Dictionary = Cards.db.get(c.s, {})
				var f: Dictionary = k.faces[0] if k.has("faces") else {}
				if not (str(c.n) + " " + str(k.get("pn", "")) + " " + str(k.get("type", "")) + " " + str(f.get("type", "")) + " " + str(f.get("text", ""))).to_lower().contains(q):
					continue
			var h := Control.new()
			h.custom_minimum_size = Vector2(144, 144 * CardView.RATIO)
			h.mouse_filter = MOUSE_FILTER_IGNORE
			var cv := CardView.new()
			cv.table = self
			h.add_child(cv)
			g.add_child(h)
			cv.setup(c, p, "browse")
			cv.place(Vector2.ZERO, h.custom_minimum_size, 0, false)
		if l.is_empty():
			g.add_child(UI.label("No queda ninguna carta aquí.", 18, UI.SOFT))
	search.text_changed.connect(func(_t): fill.call())
	browser["fill"] = fill
	fill.call()
	if z == "lib" and top == 0:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		v.add_child(h)
		h.add_child(UI.button("Barajar y cerrar", func():
			UI.close(v)
			Game.shuffle_library(), true))
		h.add_child(UI.button("Cerrar sin barajar", func(): UI.close(v)))
	elif top > 0:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		v.add_child(h)
		h.add_child(UI.button("El resto al fondo, al azar", func():
			var rest: Array = ids.filter(func(u): return not Game.find(u).is_empty() and Game.find(u)[0] == "lib")
			rest.shuffle()
			if rest.size() > 0:
				Game.move(rest, "lib", {"bottom": true})
			UI.close(v)))

func _revealed(e: Dictionary) -> void:
	var v := UI.dialog(self, "%s enseña %s" % [Game.pname(e.from), e.title])
	var h := HFlowContainer.new()
	h.custom_minimum_size.x = minf(900, e.cards.size() * 208)
	v.add_child(h)
	for c in e.cards:
		var o := Control.new()
		o.custom_minimum_size = Vector2(200, 200 * CardView.RATIO) if e.cards.size() < 9 else Vector2(120, 120 * CardView.RATIO)
		var cv := CardView.new()
		o.add_child(cv)
		h.add_child(o)
		cv.setup(c, "", "reveal")
		cv.place(Vector2.ZERO, o.custom_minimum_size, 0, false)

# ---------------------------------------------------------------- jugador

func player_menu(p: String) -> void:
	var it: Array = []
	if p == Game.pid:
		it = [
			["Volver a seguir el turno" if focus_pid == p else "Fijar mi mesa en grande", func(): focus_on(p)],
			["Resolver mis triggers pendientes (%d)" % Watch.pend.filter(func(x): return x.missed).size(), resolve_all if Watch.pend.any(func(x): return x.missed) else Callable()],
			"-",
			["Vidas", [["+5", func(): Game.set_life(int(Game.me.life) + 5)], ["-5", func(): Game.set_life(int(Game.me.life) - 5)], ["Poner a...", func(): _num("Tus vidas", "Cambiar", func(n): Game.set_life(n))]]],
			["Daño de comandante...", commander_dialog],
			["Veneno", [["+1", func(): Game.stat("poison", 1)], ["-1", func(): Game.stat("poison", -1)]]],
			["Energía", [["+1", func(): Game.stat("energy", 1)], ["-1", func(): Game.stat("energy", -1)]]],
			["Experiencia", [["+1", func(): Game.stat("exp", 1)], ["-1", func(): Game.stat("exp", -1)]]],
			["Dejar de ser monarca" if Game.me.monarch else "Soy el monarca", func():
				Game.set_me({"monarch": not Game.me.monarch})
				Game.act("stat")
				Game.say("es el monarca." if Game.me.monarch else "deja de ser el monarca.")],
			["Quitarme la bendición de la ciudad" if Game.me.get("cb", false) else "Tengo la bendición de la ciudad", func():
				Game.set_me({"cb": not Game.me.get("cb", false)})
				Game.say("tiene la bendición de la ciudad." if Game.me.cb else "ya no tiene la bendición de la ciudad.")],
			["Dejar la iniciativa" if Game.me.get("ini", false) else "Tengo la iniciativa", func():
				Game.set_me({"ini": not Game.me.get("ini", false)})
				Game.say("tiene la iniciativa." if Game.me.ini else "ya no tiene la iniciativa.")],
			"-",
			["Dar algo a todas mis criaturas...", func(): _grant_dialog(Game.me.zones.bf.filter(Game.is_creature).map(func(c): return c.u))],
			["Cambiar la base de todas mis criaturas...", func(): _base_dialog(Game.me.zones.bf.filter(Game.is_creature).map(func(c): return c.u))],
			["Duplicar en todas mis criaturas", _double_items(Game.me.zones.bf.filter(Game.is_creature).map(func(c): return c.u)) + ["-",
				["Los contadores +1/+1", func(): Game.double_counters(Game.me.zones.bf.filter(Game.is_creature).map(func(c): return c.u), "+1/+1")],
				["Todos sus contadores", func(): Game.double_counters(Game.me.zones.bf.filter(Game.is_creature).map(func(c): return c.u))],
				["Contadores de todo lo que tengo en mesa", func(): Game.double_counters(Game.me.zones.bf.map(func(c): return c.u))]]],
			["Enderezar todo", Game.untap_all],
			["Alinear lo colocado a mano", func(): Game.align(boards[Game.pid].places())],
			["Que mi mesa se coloque sola", func(): Game.tidy()],
			["Taparme la mano" if Game.me.show else "Jugar con la mano a la vista", func():
				Game.set_me({"show": not Game.me.show})
				Game.say("juega con la mano a la vista." if Game.me.show else "vuelve a tapar su mano.")],
			["Enseñar la mano a", _per_player(func(q): _reveal(Game.me.zones.hand.map(func(c): return c.u), q))],
			["Descartar una al azar", func(): if Game.me.zones.hand.size() > 0: Game.move([Game.me.zones.hand.pick_random().u], "gy")],
			"-",
			["Volver a la partida" if Game.me.dead else "Rendirme", func(): Game.concede(not Game.me.dead)],
		]
	else:
		it = [["Volver a seguir el turno" if focus_pid == p else "Fijar en grande", func(): focus_on(p)]]
		if Game.state(p).get("show", false):
			it.append(["Ver su mano", func(): browse(p, "hand")])
		if Game.is_bot(p):
			var to := func(a: String, n: int): return func(): Game.tell(p, {"act": a, "n": n})
			it += ["-", ["Que pierda vidas", [["1", to.call("life", -1)], ["2", to.call("life", -2)], ["3", to.call("life", -3)], ["5", to.call("life", -5)], ["Otra cantidad...", func(): _num("Vidas que pierde", "Quitar", func(n): Game.tell(p, {"act": "life", "n": -absi(n)}))]]],
				["Que gane vidas...", func(): _num("Vidas que gana", "Dar", func(n): Game.tell(p, {"act": "life", "n": absi(n)}))],
				["Que descarte una carta", to.call("discard", 1)], ["Que robe una carta", to.call("draw", 1)], ["Que sacrifique una criatura", to.call("sac", 1)],
				["Que muela...", func(): _num("Cartas que muele", "Moler", func(n): Game.tell(p, {"act": "mill", "n": n}))],
				["Destruir todas sus criaturas", to.call("wipe", 1)], "-"]
		it.append(["Daño que me ha hecho su comandante...", commander_dialog])
		if Game.is_host():
			it.append(["Darle el turno", func(): Game.give_turn(p)])
	UI.menu(self, it, get_global_mouse_position())

func commander_dialog() -> void:
	var v := UI.dialog(self, "Daño de comandante recibido", 520)
	v.add_child(UI.label("Es solo la cuenta: las vidas las bajas tú.", 16, UI.SOFT))
	var any := false
	for p in Game.table.order:
		for c in Game.state(p).get("cmds", []):
			any = true
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 10)
			var l := UI.label("%s (%s)" % [Cards.display_name(c.s, c.n), Game.pname(p)])
			l.size_flags_horizontal = SIZE_EXPAND_FILL
			l.clip_text = true
			h.add_child(l)
			var n := UI.label(str(int(Game.me.cd.get(c.u, 0))), 26, UI.TEXT, UI.display)
			n.custom_minimum_size.x = 44
			n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			for d in [-1, 1, 5]:
				if d == 1:
					h.add_child(n)
				h.add_child(UI.button("%+d" % d, func():
					Game.commander_damage(c.u, d)
					n.text = str(int(Game.me.cd.get(c.u, 0)))))
			v.add_child(h)
	if not any:
		v.add_child(UI.label("Nadie tiene comandante en esta mesa.", 18, UI.SOFT))

func dice_menu() -> void:
	var it: Array = []
	for n in [6, 20, 4, 8, 10, 12]:
		it.append(["Dado de %d" % n, func(): Game.roll(n)])
	it.append(["Varios dados de 6...", func(): _num("¿Cuántos dados de 6?", "Tirar", func(n): Game.roll(6, mini(n, 30)))])
	it.append(["Varios dados de 20...", func(): _num("¿Cuántos dados de 20?", "Tirar", func(n): Game.roll(20, mini(n, 30)))])
	it.append(["Moneda", func(): Game.say("lanza una moneda: %s." % ["cara", "cruz"].pick_random())])
	it.append(["Un rival al azar", func(): if _opponents().size() > 0: Game.say("elige un rival al azar: %s." % Game.pname(_opponents().pick_random()))])
	UI.menu(self, it, get_global_mouse_position())

func main_menu() -> void:
	var it: Array = [
		["Modo de juego", [["auto", "Automático"], ["ayudas", "Con avisos"], ["manual", "Manual"]].map(func(k): return [Lang.x(k[1]) + (" (%s)" % Lang.x("ahora") if Game.me.mode == k[0] else ""), func():
			Game.set_mode(k[0])
			_auto_key = Game._turn_key()])],
		["Deshacer (Ctrl+Z)", Game.undo],
		["Enderezar todo (U)", Game.untap_all],
		["Atajos y ayuda (F1)", help],
		["Tiempo para responder", [8, 15, 30, 60].map(func(n): return [Lang.x("%d segundos" % n) + (" (%s)" % Lang.x("ahora") if int(Game.table.get("wait", 15)) == n else ""), func():
			Game.set_table({"wait": n})
			Game.say("pone %d segundos para responder." % n)])],
		["Quitar los avisos de trampas" if Game.profile.get("warn", true) else "Poner los avisos de trampas", func():
			Game.profile["warn"] = not Game.profile.get("warn", true)
			Game.save_profile()],
		["Quitar el sonido" if Game.profile.volume else "Poner el sonido", func():
			Game.profile.volume = not Game.profile.volume
			Game.save_profile()],
		["Pantalla completa (F11)", toggle_full],
		["Tapete y reverso", func(): Look.open(self)],
		["Copiar el código de la sala", func():
			DisplayServer.clipboard_set(Net.pretty_code(Net.room))
			show_toast("Código copiado")],
		"-",
	]
	if Net.local or Net.peers.size() > 0:
		it.append(["Ritmo de la IA", [["Tranquilo", func(): Net.pace = 1.6], ["Normal", func(): Net.pace = 1.0], ["Rápido", func(): Net.pace = 0.45]]])
	elif Game.is_host():
		it.append(["Terminar y volver a la sala", func(): _confirm("¿Terminar la partida para todos?", "Terminar", Game.new_game)])
	it.append(["Salir de la partida", func(): _confirm("¿Salir? La partida contra la IA no se guarda." if Net.local else "¿Salir? Podrás volver con el mismo código.", "Salir", func(): leave.emit())])
	UI.menu(self, it, get_global_mouse_position())

func _confirm(t: String, ok: String, cb: Callable) -> void:
	var v := UI.dialog(self, t, 420)
	v.add_child(UI.button(ok, func():
		UI.close(v)
		cb.call(), true))

static func toggle_full() -> void:
	var f := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED if f else DisplayServer.WINDOW_MODE_FULLSCREEN)

func help() -> void:
	help_on(self)

static func help_on(on: Control) -> void:
	var v := UI.dialog(on, "Cómo se maneja", 760)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 24)
	g.add_theme_constant_override("v_separation", 7)
	v.add_child(g)
	for r in [["Jugar una carta", "Doble clic en la mano, o arrástrala a tu tapete"], ["Girar o enderezar", "Clic en la carta"], ["Todo lo demás de una carta", "Clic derecho sobre ella"],
		["Elegir varias", "Arrastra un recuadro sobre el tapete, o Ctrl + clic"], ["Colocar tus cartas donde quieras", "Arrástralas por tu tapete. Cerca de otra se ponen a su altura; con Alt, no. Para que se coloquen solas: clic derecho en tu nombre"], ["Atacar, señalar, dar el control", "Arrastra tu carta sobre el tapete de un rival"],
		["Anexar un aura o equipo", "Suéltalo encima de la criatura"], ["Robar", "D, o doble clic en la biblioteca"], ["Scry, surveil, milear, buscar, cascada", "Clic derecho en tu biblioteca"],
		["Vidas", "Botones - y +, o clic en el número para escribirlo"], ["Veneno, daño de comandante, monarca", "Clic derecho en tu tapete"], ["Fijar una mesa en grande", "Doble clic en su tapete. V: la tuya o la del turno"],
		["Siguiente fase", "Barra espaciadora"], ["Enderezar todo", "U"], ["No responder hasta mi turno", "N"], ["Resaltar una carta para todos", "Clic con la rueda, o H con el ratón encima"], ["Fichas", "T"], ["Contador +1/+1", "Ratón encima y tecla + o -"], ["Mandar al cementerio", "Ratón encima y tecla Supr"], ["Ver la otra cara", "F"], ["Que te explique una carta", "Clic derecho en ella, o E con el ratón encima"], ["Escribir en el chat", "Intro"], ["Quitar un aviso de trigger", "Clic en el ! de la carta"], ["Deshacer", "Ctrl + Z"]]:
		g.add_child(UI.label(r[0], 18, UI.TEXT, UI.bold))
		g.add_child(UI.label(r[1], 18, UI.SOFT))

func _unhandled_key_input(e: InputEvent) -> void:
	if not e.pressed or e.echo:
		return
	var foc := get_viewport().gui_get_focus_owner()
	if foc is LineEdit:
		return
	match e.keycode:
		KEY_SPACE:
			if int(Game.table.phase) >= Game.PHASES.size() - 1:
				end_turn()
			else:
				Game.next_phase()
		KEY_D:
			Game.draw_cards(1)
		KEY_U:
			Game.untap_all()
		KEY_PLUS, KEY_KP_ADD, KEY_MINUS, KEY_KP_SUBTRACT:
			var on: Array = _under().filter(func(q): return Game.find(q).size() > 0 and Game.find(q)[0] == "bf")
			if on.size() > 0:
				Game.counter(on, "+1/+1", 1 if e.keycode in [KEY_PLUS, KEY_KP_ADD] else -1)
		KEY_DELETE:
			var on := _under().filter(func(q): return Game.find(q).size() > 0 and Game.find(q)[0] in ["bf", "hand"])
			if on.size() > 0:
				Game.move(on, "gy")
				selection = []
		KEY_V:
			focus_on("" if focus_pid != "" else Game.pid)
		KEY_H:
			if is_instance_valid(hovered) and hovered.data.has("u"):
				Game.highlight(hovered.data.u)
		KEY_T:
			token_dialog()
		KEY_E:
			if is_instance_valid(hovered) and not hovered.hide_face:
				explain(hovered.data)
		KEY_O:
			_sort_hand()
		KEY_N:
			if Game.table.active != Game.pid:
				_toggle_easy()
		KEY_Z:
			if e.ctrl_pressed:
				Game.undo()
		KEY_F:
			if big.data.has("s") and not big.data.has("x"):
				big_face = 1 - big_face
				big.setup({"s": big.data.s, "n": big.data.n, "f": big_face}, "", "preview")
		KEY_ENTER, KEY_KP_ENTER:
			chat.grab_focus()
		KEY_F1:
			help()
		KEY_F11:
			toggle_full()
		KEY_ESCAPE:
			select([])
		_:
			return
	get_viewport().set_input_as_handled()

# ---------------------------------------------------------------- fichas

func token_dialog() -> void:
	var v := UI.dialog(self, "Crear fichas", 900)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	v.add_child(top)
	var q := LineEdit.new()
	q.placeholder_text = "Buscar una ficha: Treasure, Soldado, Zombie..."
	q.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(q)
	top.add_child(UI.label("Cantidad"))
	var n := SpinBox.new()
	n.min_value = 1
	n.max_value = 100
	n.value = 1
	top.add_child(n)
	var info := UI.label("Las que crea tu mazo:", 16, UI.SOFT)
	v.add_child(info)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(900, clampf(size.y - 520, 210, 440))
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var g := GridContainer.new()
	g.columns = 6
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	sc.add_child(g)
	var show := func(ids: Array):
		for c in g.get_children():
			c.queue_free()
		for id in ids:
			var h := Button.new()
			h.custom_minimum_size = Vector2(140, 140 * CardView.RATIO)
			h.flat = true
			var cv := CardView.new()
			cv.mouse_filter = MOUSE_FILTER_IGNORE
			h.add_child(cv)
			g.add_child(h)
			if id is Dictionary:
				# una de las tuyas
				var c := {"s": "", "n": id.n, "x": id.x}
				Game.dress(c, id.art)
				cv.setup(c, "", "token")
				h.pressed.connect(func():
					Game.add_token("", id.n, int(n.value), id.x, id.art)
					UI.close(v))
				var x := UI.button("x", func():
					Game.profile["fichas"] = Game.profile.get("fichas", []).filter(func(q): return q != id)
					Game.save_profile()
					h.queue_free())
				x.tooltip_text = "Quitar de tu perfil"
				x.position = Vector2(106, 4)
				x.size = Vector2(30, 28)
				h.add_child(x)
			else:
				cv.setup({"s": id, "n": Cards.db.get(id, {}).get("n", "")}, "", "token")
				h.pressed.connect(func():
					Game.add_token(id, Cards.db.get(id, {}).get("n", "Ficha"), int(n.value))
					UI.close(v))
			cv.place(Vector2.ZERO, h.custom_minimum_size, 0, false)
	var mine: Array = []
	var names := {}
	for z in Game.me.zones:
		for c in Game.me.zones[z]:
			for t in Cards.db.get(c.s, {}).get("tk", []):
				if not names.has(t.n + t.type):
					names[t.n + t.type] = true
					mine.append(t.id)
	var saved: Array = Game.profile.get("fichas", [])
	if saved.size() > 0:
		info.text = "Las tuyas y las que crea tu mazo:"
	elif mine.is_empty():
		info.text = "Tu mazo no crea fichas conocidas. Búscala arriba o invéntala abajo."
	show.call(saved + mine)
	q.text_submitted.connect(func(t: String):
		info.text = "Buscando..."
		var ids: Array = []
		for pre in ["t:token ", "t:token lang:%s " % (Game.profile.cards if Game.profile.cards != "en" else "es")]:
			var r := await Cards.api("/cards/search?unique=art&q=" + (pre + t).uri_encode())
			for c in r.get("data", []).slice(0, 24):
				ids.append(Cards.add(c).id)
			if ids.size() > 0:
				break
		if not is_instance_valid(g):
			return
		info.text = "Pulsa una ficha para crearla:" if ids.size() > 0 else "No hay ninguna ficha con ese nombre. Prueba en inglés o invéntala abajo."
		show.call(ids))
	v.add_child(UI.label("Inventar una ficha", 20, UI.TEXT, UI.display))
	var own := HBoxContainer.new()
	own.add_theme_constant_override("separation", 10)
	v.add_child(own)
	var fields: Array = []
	for f in [["Nombre", 200], ["Tipo, por ejemplo Criatura", 230], ["Fuerza", 90], ["Resist.", 90], ["Texto, por ejemplo Vuela", 240]]:
		var l := LineEdit.new()
		l.placeholder_text = f[0]
		l.custom_minimum_size.x = f[1]
		own.add_child(l)
		fields.append(l)
	fields[4].size_flags_horizontal = SIZE_EXPAND_FILL
	var pic := _art_row(v, "", false)
	var make := UI.button("Crear ficha propia", func(): pass, true)
	pic[2].add_child(make)
	make.pressed.connect(func():
		var nm: String = (fields[0].text if fields[0].text != "" else "Ficha").left(30)
		var x := {"type": fields[1].text if fields[1].text != "" else "Criatura", "p": fields[2].text, "t": fields[3].text, "text": fields[4].text}
		make.disabled = true
		var art = await _art_ready(pic, info)
		if not is_instance_valid(make):
			return
		make.disabled = false
		if art == null:
			return
		var one := {"n": nm, "x": x, "art": art}
		Game.profile["fichas"] = ([one] + Game.profile.get("fichas", []).filter(func(k): return k != one)).slice(0, 40)
		Game.save_profile()
		Game.add_token("", nm, int(n.value), x, art)
		UI.close(v))
	q.grab_focus()

## Fila para pegar el enlace de una imagen: [enlace, forma, fila]
func _art_row(v: VBoxContainer, url: String, full: bool) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var e := LineEdit.new()
	e.placeholder_text = "Enlace de una imagen, si quieres"
	e.text = url
	e.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(e)
	var o := OptionButton.new()
	o.add_item("Con marco y nombre")
	o.add_item("La imagen es la carta entera")
	o.select(1 if full else 0)
	row.add_child(o)
	return [e, o, row]

## Descarga la imagen antes de usarla. Devuelve [enlace, entera], o null si no se puede.
func _art_ready(row: Array, info: Label) -> Variant:
	var url: String = row[0].text.strip_edges()
	var full: bool = row[1].selected == 1
	if url == "":
		return ["", false]
	if url.begins_with("http://"):
		url = "https://" + url.substr(7)
	elif not url.begins_with("https://"):
		url = "https://" + url
	info.text = "Descargando la imagen..."
	info.add_theme_color_override("font_color", UI.SOFT)
	var err: String = "" if Cards.web_tex.get(("card" if full else "tok") + url) else await Cards.load_web(url, "card" if full else "tok")
	if is_instance_valid(info) and err != "":
		info.text = err
		info.add_theme_color_override("font_color", UI.DANGER)
	return [url, full] if err == "" else null

func _art_dialog(d: Dictionary) -> void:
	var v := UI.dialog(self, "Imagen de la ficha", 820)
	var row := _art_row(v, d.get("im", ""), d.get("imf", false))
	row[0].placeholder_text = "Pega el enlace de una imagen"
	var keep := CheckBox.new()
	keep.text = "Usarla también en las próximas fichas con este nombre"
	keep.button_pressed = true
	v.add_child(keep)
	var info := UI.label("La verán todos los de la partida.", 16, UI.SOFT)
	v.add_child(info)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	v.add_child(foot)
	var b := UI.button("Poner la imagen", func(): pass, true)
	foot.add_child(b)
	var go := func(_x = null):
		if row[0].text.strip_edges() == "" or b.disabled:
			return
		b.disabled = true
		var art = await _art_ready(row, info)
		if not is_instance_valid(b):
			return
		b.disabled = false
		if art:
			Game.dress_all(d, art, keep.button_pressed)
			UI.close(v)
	b.pressed.connect(go)
	row[0].text_submitted.connect(go)
	if d.has("im"):
		foot.add_child(UI.button("Quitar la imagen", func():
			Game.dress_all(d, [], false)
			UI.close(v)))
	row[0].grab_focus()

# ---------------------------------------------------------------- contra la IA

func _pause() -> void:
	Net.paused = not Net.paused
	pause_btn.text = "Seguir" if Net.paused else "Pausar IA"

func _check_end() -> void:
	if told or not Game.in_game() or int(Game.table.turn) < 1 or Game.others.is_empty():
		return
	var angel: bool = Extra.said().contains("you can't lose the game")
	var lost: bool = not angel and (int(Game.me.life) <= 0 or int(Game.me.poison) >= 10 or Game.me.cd.values().any(func(v): return int(v) >= 21))
	var won: bool = _opponents().size() > 0 and _opponents().all(func(p): return Game.others[p].dead)
	if not lost and not won:
		return
	told = true
	if lost:
		Game.concede()
	var v := UI.dialog(self, "Has ganado" if won else "Te han eliminado", 420)
	v.add_child(UI.label("En el turno %d." % int(Game.table.turn), 19, UI.SOFT))
	v.add_child(UI.button("Volver a la portada", func(): leave.emit(), true))
	v.add_child(UI.button("Quedarme mirando la mesa", func(): UI.close(v)))

## La IA te pide algo: perder vidas, mandar una carta al cementerio, bloquear...
func _asked(from: String, e: Dictionary) -> void:
	if e.t != "ask" or not Game.is_bot(from) and not str(e.get("act", "")) in ["life", "draw", "mill", "discard", "sac", "wipe", "gy", "ex", "hand", "lib", "take", "tap", "count", "counter", "attack", "blink", "exgy", "takegy", "extop", "mktoken", "phase", "flag", "poison", "show", "eff", "livingdeath", "warp", "gytop", "gybot", "fog", "lose", "showtop", "nu1", "aty", "burnall", "noatk", "strip", "nodmg", "lend", "takeex", "home", "newhand", "must", "hurt", "rad", "blocked"]:
		return
	if e.get("ok", false) and (Game.is_bot(from) or Game.now() - float(Game.struck.get(from, -999.0)) < 180):
		Game.obey(e)
		return
	if e.act == "attack":
		if Game.is_bot(from) or Game.me.mode != "manual":
			_blocks(from, e)
		return
	if e.act == "counter":
		Game.obey(e)
		Game.tell(from, {}, "done")
		return
	var mine: Array = e.get("u", []).map(func(u): return Game.find(u)).filter(func(f): return not f.is_empty()).map(func(f): return f[2])
	if e.has("u") and mine.is_empty():
		Game.tell(from, {}, "done")
		return
	var src: Dictionary = e.get("src", {})
	var v := UI.dialog(self, "%s usa %s" % [Game.pname(from), Cards.display_name(src.s, src.n)] if src.get("s", "") != "" else str(e.get("why", "Pasa algo")), 460, false)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	var l: Array = ([src] if src.get("s", "") != "" else []) + mine
	for c in l.slice(0, 5):
		var o := Control.new()
		o.custom_minimum_size = Vector2(170, 170 * CardView.RATIO)
		var cv := CardView.new()
		o.add_child(cv)
		row.add_child(o)
		cv.setup(c.merged({"t": false}, true), "", "reveal")
		cv.place(Vector2.ZERO, o.custom_minimum_size, 0, false)
	if e.act == "eff":
		var tl := UI.label(str(e.eff).left(400), 18)
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		v.add_child(tl)
	var n := absi(int(e.get("n", 0)))
	var what: String = {"gy": "Al cementerio", "ex": "Al exilio", "hand": "A la mano", "lib": "A la biblioteca", "take": "Dar el control", "takegy": "Dársela", "exgy": "Exiliarlas", "mktoken": "Crear la ficha", "extop": "Exiliar %d de arriba" % n, "blink": "Exiliarla y devolverla", "phase": "Que salga de fase", "flag": "Vale", "poison": "Recibir %d de veneno" % n, "show": "Enseñar mi mano", "livingdeath": "Cambiar mesa y cementerio", "warp": "Barajarla y enseñar la de arriba", "fog": "Vale", "lose": "He perdido", "showtop": "Enseñarle la de arriba", "nu1": "Vale", "aty": "Vale", "noatk": "Vale", "strip": "Vale", "nodmg": "Vale", "lend": "Vale", "takeex": "Dársela", "home": "Vale", "newhand": "Hacerlo", "must": "Vale", "hurt": "Vale", "rad": "Vale", "blocked": "Vale", "burnall": "Hacerlo", "gytop": "Ponerla encima de la biblioteca", "gybot": "Mi cementerio, al fondo de la biblioteca", "life": "Perder %d" % n if int(e.get("n", 0)) < 0 else "Ganar %d" % n,
		"discard": "Descartar una al azar" if n < 2 else "Descartar %d al azar" % n, "draw": "Robar %d" % n, "mill": "Moler %d" % n, "tap": "Girarla o enderezarla", "count": "Poner los contadores", "sac": "Sacrificar la peor criatura", "wipe": "Mis criaturas al %s" % ("exilio" if e.get("to_ex", false) else "cementerio")}.get(e.act, "Hacerlo")
	var end := func():
		Game.tell(from, {}, "done")
		UI.close(v)
	v.add_child(UI.button(what, func():
		Game.obey(e)
		end.call(), true))
	v.add_child(UI.button("No me afecta, o ya lo hago yo", end))

## La carta de otro me dice que haga algo: lo resuelvo con mis cosas.
func _ordered(src: Dictionary, eff: String) -> void:
	while resolving and is_inside_tree():
		await get_tree().process_frame
	if is_inside_tree():
		_carry({"s": src.get("s", ""), "n": src.get("n", ""), "u": ""}, eff, eff)

var _woke := ""
func _seedborn(_p = null) -> void:
	var key := Game._turn_key()
	if not Game.in_game() or Game.me.mode == "manual" or _woke == key or Game.table.active == Game.pid:
		return
	_woke = key
	var l := Rules.others_untap(Game)
	if l.size() > 0:
		Game.edit(l, func(c): c.t = false)
		Game.say("endereza %d en el turno de %s." % [l.size(), Game.pname(Game.table.active)])

## Al acabar mi turno: a la mano le sobran cartas.
func end_turn() -> void:
	if Game.me.mode != "manual" and Game.in_game() and Game.table.active == Game.pid:
		var over: int = Game.me.zones.hand.size() - Rules.max_hand(Game)
		if over > 0:
			if resolving:
				show_toast("Acaba antes con el efecto de ahora")
				return
			resolving = true
			var r := Resolver.new(self)
			add_child(r)
			var got := await r.cards(Lang.x("Tienes %d cartas de más: ¿cuáles descartas?") % over, Game.me.zones.hand.map(func(c): return [Game.pid, c]), over)
			r.queue_free()
			resolving = false
			if got.size() > 0:
				Game.move(got.map(func(x): return x[1].u), "gy")
	Game.pass_turn()

func _blocks(from: String, e: Dictionary) -> void:
	var st := Game.state(from)
	var ab: Array = st.zones.bf
	var atk: Array = ab.filter(func(c): return e.u.has(c.u))
	if atk.is_empty():
		Game.tell(from, {}, "done")
		return
	var mine: Array = Game.me.zones.bf.filter(Game.is_creature)
	var v := UI.dialog(self, "%s te ataca" % Game.pname(from), 700, false)
	var pick := {}
	var sum := UI.label("", 20, UI.TEXT, UI.bold)
	var pairs := func() -> Array:
		return atk.map(func(a):
			var f := Game.find(pick.get(a.u, ""))
			return [a, f[2] if not f.is_empty() else {}])
	var show := func():
		var r := Combat.resolve(pairs.call(), ab, Game.me.zones.bf)
		if Rules.safe(Game):
			r.dmg = 0
		var t := "Recibes %d. Te quedas en %d." % [r.dmg, int(Game.me.life) - r.dmg]
		var nm := func(l: Array): return ", ".join(l.map(func(u):
			var q := Game.find_any(u)
			return Cards.display_name(q[1].s, q[1].n) if not q.is_empty() else "?"))
		if r.da.size() > 0:
			t += "\nMueren suyas: %s." % nm.call(r.da)
		if r.db.size() > 0:
			t += "\nMueren tuyas: %s." % nm.call(r.db)
		sum.text = t
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(700, minf(420, atk.size() * 98))
	v.add_child(sc)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	sc.add_child(box)
	for a in atk:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		box.add_child(h)
		var o := Control.new()
		o.custom_minimum_size = Vector2(66, 66 * CardView.RATIO)
		var cv := CardView.new()
		cv.table = self
		o.add_child(cv)
		h.add_child(o)
		cv.setup(a, from, "reveal")
		cv.place(Vector2.ZERO, o.custom_minimum_size, 0, false)
		var p := Combat.pt(a, ab)
		var kw: Array = []
		for k in [["flying", "vuela"], ["trample", "arrolla"], ["deathtouch", "toque mortal"], ["lifelink", "vínculo vital"], ["first strike", "daña primero"], ["double strike", "daña dos veces"], ["menace", "amenaza"], ["infect", "infectar"]]:
			if Combat.has(a, k[0]):
				kw.append(k[1])
		var tl := UI.label("%s  %d/%d%s" % [Cards.display_name(a.s, a.n), p.x, p.y, "\n" + ", ".join(kw) if kw.size() > 0 else ""], 18)
		tl.size_flags_horizontal = SIZE_EXPAND_FILL
		tl.clip_text = true
		h.add_child(tl)
		var ob := OptionButton.new()
		ob.custom_minimum_size.x = 270
		ob.clip_text = true
		ob.size_flags_vertical = SIZE_SHRINK_CENTER
		ob.add_item("Sin bloquear")
		ob.set_item_metadata(0, "")
		for b in mine:
			if Combat.can_block(b, a):
				var q := Combat.pt(b, Game.me.zones.bf)
				ob.add_item("%s  %d/%d" % [Cards.display_name(b.s, b.n), q.x, q.y])
				ob.set_item_metadata(ob.item_count - 1, b.u)
		if ob.item_count == 1:
			ob.set_item_text(0, "Nadie puede bloquearla")
			ob.disabled = true
		h.add_child(ob)
		ob.item_selected.connect(func(i):
			var u: String = ob.get_item_metadata(i)
			if u != "" and pick.values().has(u):
				Game.notice.emit("Esa criatura ya bloquea a otra.")
				ob.select(0)
				u = ""
			pick[a.u] = u
			show.call())
	v.add_child(sum)
	show.call()
	v.add_child(UI.button("Resolver el combate", func():
		var pr: Array = pairs.call()
		var r := Combat.resolve(pr, ab, Game.me.zones.bf)
		var t: Array = pr.filter(func(q): return not q[1].is_empty()).map(func(q): return "%s con %s" % [Game.tag(q[0]), Game.tag(q[1])])
		if t.size() > 0:
			Game.say("bloquea %s." % ", ".join(t))
		if Rules.safe(Game):
			r.dmg = 0
		if r.dmg > 0:
			Game.set_life(int(Game.me.life) - Extra.loses(Game, r.dmg))
		if r.poison > 0:
			Game.stat("poison", r.poison)
		for u in r.cmd:
			Game.commander_damage(u, r.cmd[u])
		var held: Array = pr.filter(func(q): return not q[1].is_empty()).map(func(q): return q[0].u)
		if held.size() > 0:
			Game.tell(from, {"act": "blocked", "u": held}, "do" if Game.is_bot(from) else "ask")
		if r.hb.size() > 0:
			Game.obey({"act": "hurt", "u": r.hb})
		if r.ha.size() > 0:
			Game.tell(from, {"act": "hurt", "u": r.ha}, "do" if Game.is_bot(from) else "ask")
		if r.db.size() > 0:
			Game.move(Extra.spared(r.db), "gy")
		if r.da.size() > 0:
			Game.tell(from, {"act": "gy", "u": r.da, "ok": true, "why": "Mueren al ser bloqueadas"}, "do" if Game.is_bot(from) else "ask")
		if r.gain > 0:
			Game.tell(from, {"act": "life", "n": r.gain, "ok": true}, "do" if Game.is_bot(from) else "ask")
		Game.tell(from, {}, "done")
		UI.close(v), true))
	v.add_child(UI.button("Lo resuelvo yo a mano", func():
		Game.tell(from, {}, "done")
		UI.close(v)))
