extends Control
## Ver una partida grabada en la misma mesa. Nada se puede tocar: solo mirar y mover el tiempo.

signal leave
var ev: Array = []
var at := 0
var clock := 0.0
var speed := 1.0
var playing := true
var keep := {}
var st := {}
var marks: Array = []        # [índice, turno, de quién]
var snaps := {}              # estados cada tanto, para saltar rápido
var boards := {}
var selection: Array = []
var big: CardView
var slider := HSlider.new()
var log_box := RichTextLabel.new()
var head: Label
var play_b: Button
var _slide := false
var ended := false

func open(path: String) -> bool:
	ev = Replay.read(path)
	if ev.size() < 2:
		return false
	keep = {"me": Game.me, "others": Game.others, "table": Game.table, "pid": Game.pid}
	st = {"people": {}, "table": Game.table.duplicate()}
	var turn := ""
	for i in ev.size():
		if i % 250 == 0:
			snaps[i] = st.duplicate(true)
		Replay.apply(st, ev[i])
		if ev[i].has("b"):
			var k := "%d/%s" % [int(ev[i].b.get("turn", 0)), ev[i].b.get("active", "")]
			if k != turn and int(ev[i].b.get("turn", 0)) > 0:
				turn = k
				marks.append([i, int(ev[i].b.turn), str(ev[i].b.active)])
	return true

func _ready() -> void:
	Replay.viewing = true
	set_anchors_preset(PRESET_FULL_RECT)
	big = CardView.new()
	big.mouse_filter = MOUSE_FILTER_IGNORE
	big.visible = false
	add_child(big)
	log_box.bbcode_enabled = false
	log_box.scroll_following = true
	log_box.add_theme_font_size_override("normal_font_size", 16)
	log_box.add_theme_color_override("default_color", UI.TEXT)
	add_child(log_box)
	head = UI.label("", 20, UI.LIGHT, UI.display)
	add_child(head)
	var bar := HBoxContainer.new()
	bar.name = "Barra"
	bar.add_theme_constant_override("separation", 8)
	add_child(bar)
	bar.add_child(UI.button("Salir", func(): close()))
	bar.add_child(UI.button("Turno anterior", func(): _turn(-1)))
	play_b = UI.button("Pausa", func(): _play(not playing), true)
	bar.add_child(play_b)
	bar.add_child(UI.button("Turno siguiente", func(): _turn(1)))
	bar.add_child(UI.button("Paso", func():
		_play(false)
		_go(at + 1)))
	for v in [1, 2, 4, 8]:
		bar.add_child(UI.button("x%d" % v, func():
			speed = v
			_play(true)))
	slider.max_value = ev.size() - 1
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	slider.size_flags_vertical = SIZE_SHRINK_CENTER
	slider.drag_started.connect(func(): _slide = true)
	slider.drag_ended.connect(func(_c): _slide = false)
	slider.value_changed.connect(func(v): if absi(int(v) - at) > 0: _go(int(v)))
	bar.add_child(slider)
	resized.connect(_place)
	Cards.card_ready.connect(func(_i): _draw_all())
	_go(marks[0][0] if marks.size() > 0 else mini(8, ev.size() - 1))

func _exit_tree() -> void:
	close(false)

func close(tell := true) -> void:
	if ended:
		return
	ended = true
	Replay.viewing = false
	Game.me = keep.me
	Game.others = keep.others
	Game.table = keep.table
	Game.pid = keep.pid
	Aura._frame = -1
	Extra.fresh()
	if tell:
		leave.emit()

func _play(on: bool) -> void:
	playing = on
	play_b.text = "Pausa" if on else "Seguir"
	clock = float(ev[at].get("t", 0))

func _turn(d: int) -> void:
	var to := -1
	for m in marks:
		if d > 0 and m[0] > at:
			to = m[0]
			break
		if d < 0 and m[0] < at - 3:
			to = m[0]
	if to >= 0:
		_go(to)

func _process(d: float) -> void:
	if not playing or _slide or ended:
		return
	clock += d * 1000 * speed
	var to := at
	# los ratos muertos se acortan: nadie quiere ver pensar
	if at + 1 < ev.size() and float(ev[at + 1].get("t", 0)) - clock > 1800:
		clock = float(ev[at + 1].t) - 1800
	while to + 1 < ev.size() and float(ev[to + 1].get("t", 0)) <= clock:
		to += 1
	if to != at:
		_go(to, false)
	if at >= ev.size() - 1:
		_play(false)

func _go(i: int, jump := true) -> void:
	i = clampi(i, 0, ev.size() - 1)
	if i < at or i - at > 250 or jump and at == 0:
		var base := i / 250 * 250
		st = snaps[base].duplicate(true)
		at = base - 1
	for k in range(at + 1, i + 1):
		Replay.apply(st, ev[k])
	at = i
	if jump:
		clock = float(ev[at].get("t", 0))
		var tx: Array = []
		for k in range(maxi(0, at - 400), at + 1):
			if ev[k].has("l"):
				tx.append(_line(ev[k].l))
		log_box.text = "\n".join(tx.slice(-60))
	elif ev[at].has("l"):
		log_box.text += "\n" + _line(ev[at].l)
	slider.set_value_no_signal(at)
	_load()

func _line(l) -> String:
	if not l is Dictionary:
		return str(l)
	var x: String = str(l.get("x", ""))
	if not l.get("chat", false):
		x = Lang.x(x)
	return "%s %s" % [str(st.people.get(l.get("p", ""), {}).get("name", "")), Combat.rx("\\[\\[[^|\\]]*\\|([^\\]]*)\\]\\]").sub(x, "$1", true)]

func _load() -> void:
	var own: String = ev[0].pid
	var people: Dictionary = st.people
	if not people.has(own):
		return
	Game.pid = own
	Game.me = people[own]
	Game.others = {}
	for p in people:
		if p != own:
			Game.others[p] = people[p]
	Game.table = st.table
	Aura._frame = -1
	Extra.fresh()
	for p in people:
		if not boards.has(p):
			var b := BoardView.new(p, self)
			b.low = p == own
			add_child(b)
			for q in [b.minus, b.plus]:
				if q:
					q.visible = false
			move_child(b, 0)
			boards[p] = b
	_place()

func _place() -> void:
	if boards.is_empty():
		return
	var w := size.x - 330
	var h := size.y - 70
	var foes: Array = boards.keys().filter(func(p): return p != ev[0].pid)
	foes.sort()
	var top := h * (0.4 if foes.size() < 4 else 0.46)
	for i in foes.size():
		var b: BoardView = boards[foes[i]]
		b.position = Vector2(8 + i * (w - 8) / foes.size(), 8)
		b.size = Vector2((w - 8) / foes.size() - 6, top - 12)
	var m: BoardView = boards[ev[0].pid]
	m.position = Vector2(8, top)
	m.size = Vector2(w - 14, h - top - 124)
	log_box.position = Vector2(size.x - 312, size.y * 0.56)
	log_box.size = Vector2(300, size.y * 0.44 - 76)
	head.position = Vector2(size.x - 312, size.y * 0.56 - 34)
	var bar: Control = get_node("Barra")
	bar.position = Vector2(10, size.y - 56)
	bar.size = Vector2(size.x - 20, 46)
	_draw_all()

var hand: Array = []
func _draw_all() -> void:
	if ended or boards.is_empty():
		return
	for p in boards:
		boards[p].sync()
	head.text = Lang.x("Turno %d: %s") % [int(Game.table.get("turn", 0)), Game.pname(str(Game.table.get("active", "")))]
	# mi mano, en una fila
	var l: Array = Game.me.zones.get("hand", [])
	while hand.size() < l.size():
		var v := CardView.new()
		v.table = self
		add_child(v)
		hand.append(v)
	var ch := 118.0
	var cw := ch / CardView.RATIO
	var w := size.x - 340
	var step := minf(cw + 6, (w - cw) / maxf(1, l.size() - 1))
	for i in hand.size():
		hand[i].visible = i < l.size()
		if i < l.size():
			hand[i].setup(l[i], Game.pid, "hand")
			hand[i].place(Vector2(12 + (w - step * (l.size() - 1) - cw) / 2.0 + i * step, size.y - 62 - ch), Vector2(cw, ch), 0, false)

# ---------------------------------------------------------------- lo que piden las cartas y los tapetes

var hovered: Control = null

func preview(d: Dictionary, _a = null, _b = null) -> void:
	if str(d.get("s", "")) == "" and not d.has("x"):
		return
	big.visible = true
	big.setup(d, Game.pid, "hand")
	big.place(Vector2(size.x - 312, 10), Vector2(300, 300 * CardView.RATIO), 0, false)

func start_drag(_v): return null
func can_drop_card(_a = null, _b = null, _c = null) -> bool: return false
func drop_on_card(_a = null, _b = null, _c = null) -> void: pass
func drop_on_player(_a = null, _b = null, _c = null) -> void: pass
func card_click(v = null, _b = null, _c = null) -> void:
	if v is CardView:
		preview(v.data)
func card_double(_a = null, _b = null) -> void: pass
func card_menu(v = null, _b = null) -> void:
	if v is CardView:
		preview(v.data)
func pile_menu(p) -> void: browse(p.pid, p.zone)
func player_menu(_p) -> void: pass
func focus_on(_p) -> void: pass
func commander_dialog() -> void: pass
func select(_l) -> void: pass
func bill(_u) -> bool: return false
func paid() -> void: pass

func browse(p: String, zone: String, _n := 0, _x := false) -> void:
	var l: Array = Game.state(p).get("zones", {}).get(zone, [])
	if zone == "lib" or l.is_empty():
		return
	_play(false)
	var v := UI.dialog(self, "%s: %s" % [Pile.NAMES[zone], Game.pname(p)], 860)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(860, 430)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var g := HFlowContainer.new()
	g.size_flags_horizontal = SIZE_EXPAND_FILL
	sc.add_child(g)
	for c in l:
		var box := Control.new()
		box.custom_minimum_size = Vector2(134, 134 * CardView.RATIO)
		var cv := CardView.new()
		cv.mouse_filter = MOUSE_FILTER_IGNORE
		box.add_child(cv)
		g.add_child(box)
		cv.setup(c, p, "gy")
		cv.place(Vector2.ZERO, box.custom_minimum_size, 0, false)
