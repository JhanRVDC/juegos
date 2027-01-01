extends Control
## La mesa cuando las reglas las lleva el motor. Pinta lo que él dice y le manda lo que eliges.

signal leave
var m: Motor
var view := {}
var ask := {}                # la pregunta abierta: {"k", "d"}
var can := {}                # lo que se puede pulsar ahora
var picked: Array = []
var boards := {}
var selection: Array = []
var hovered: Control = null
var hand: Array = []
var ids := {}                # "SET/número" -> carta de Scryfall
var wanted := {}
var mats := {}               # nombre en el motor -> {"name", "mat", "back"}
var last_logs: Array = []
var over := false
var online := false

var big := CardView.new()
var log_box := RichTextLabel.new()
var chat := LineEdit.new()
var head: Label
var bar := PanelContainer.new()
var msg: RichTextLabel
var btns := HBoxContainer.new()
var phases := HBoxContainer.new()
var pool := Control.new()
var stack_box := VBoxContainer.new()
var panel: Control = null
var auto_pay := true
var auto_pass := true
var _keep := {}
var paid_at := -9            # última vez que se ha preguntado por el pago
var _paying: Array = []      # colores que se esperan de la fuente girada

const SIDE := 330.0
const STEPS := [["UPKEEP", "Mantenimiento"], ["DRAW", "Robar"], ["PRECOMBAT_MAIN", "Principal 1"], ["COMBAT", "Combate"], ["POSTCOMBAT_MAIN", "Principal 2"], ["END_TURN", "Final"]]

func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	_keep = {"me": Game.me, "others": Game.others, "table": Game.table, "pid": Game.pid}
	Replay.viewing = true
	Motor.busy = true
	big.mouse_filter = MOUSE_FILTER_IGNORE
	big.visible = false
	add_child(big)
	log_box.bbcode_enabled = true
	log_box.scroll_following = true
	log_box.add_theme_font_size_override("normal_font_size", 16)
	log_box.add_theme_font_size_override("bold_font_size", 16)
	log_box.add_theme_color_override("default_color", UI.TEXT)
	add_child(log_box)
	chat.placeholder_text = "Escribe a la mesa y pulsa Intro"
	chat.text_submitted.connect(_say)
	add_child(chat)
	head = UI.label("", 20, UI.LIGHT, UI.display)
	add_child(head)
	phases.add_theme_constant_override("separation", 6)
	add_child(phases)
	menu_b = UI.button("Menú", _menu)
	menu_b.focus_mode = FOCUS_NONE
	add_child(menu_b)
	stack_box.add_theme_constant_override("separation", 6)
	stack_box.z_index = 3
	stack_box.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(stack_box)
	pool.draw.connect(_paint_pool)
	pool.gui_input.connect(_click_pool)
	pool.tooltip_text = "Tu maná flotante. Al pagar, pulsa un color para gastar ese"
	Cards.symbol_ready.connect(pool.queue_redraw)
	sort_b = UI.button("Ordenar", _sort_menu)
	sort_b.focus_mode = FOCUS_NONE
	sort_b.tooltip_text = "También puedes arrastrar una carta de la mano a otro sitio"
	sort_b.visible = not watching
	add_child(sort_b)
	back_b = UI.button("Deshacer", go_back)
	back_b.focus_mode = FOCUS_NONE
	back_b.tooltip_text = "Vuelve atrás tu última jugada. También con Ctrl+Z"
	back_b.visible = not watching
	add_child(back_b)
	m.lost.connect(_cut)
	by_hand.t = self
	add_child(by_hand)
	add_child(pool)
	bar.z_index = 6
	arrows.z_index = 4
	arrows.mouse_filter = MOUSE_FILTER_IGNORE
	arrows.set_anchors_preset(PRESET_FULL_RECT)
	arrows.draw.connect(_paint_arrows)
	add_child(arrows)
	bar.add_theme_stylebox_override("panel", UI.box(UI.RAISED, 6, 8, 2, UI.LIGHT))
	var v := HBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	bar.add_child(v)
	msg = RichTextLabel.new()
	msg.bbcode_enabled = true
	msg.fit_content = false
	msg.scroll_active = false
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.size_flags_horizontal = SIZE_EXPAND_FILL
	msg.size_flags_vertical = SIZE_SHRINK_CENTER
	msg.add_theme_font_size_override("normal_font_size", 19)
	msg.add_theme_color_override("default_color", UI.TEXT)
	v.add_child(msg)
	btns.add_theme_constant_override("separation", 8)
	v.add_child(btns)
	add_child(bar)
	bar.visible = false
	resized.connect(_place)
	Cards.card_ready.connect(func(_i): _soon())
	m.event.connect(_on)

var menu_b: Button
var by_hand := XMano.new()
func _menu() -> void:
	UI.menu(self, [
		[("✓ " if auto_pay else "    ") + Lang.x("Pagar el maná solo"), func(): auto_pay = not auto_pay],
		[("✓ " if auto_pass else "    ") + Lang.x("Seguir solo si no puedo hacer nada"), func(): auto_pass = not auto_pass],
		["Deshacer lo último", go_back],
		["Recolocar mis cartas", func():
			pins.clear()
			_repin()],
		["Contar un fallo...", _complain],
		"-",
		["Crear fichas...", by_hand.tokens],
		["A mano, con mi mesa", func(): by_hand.player_menu(Game.pid)],
		"-",
		["Volver a que me pregunte en todo", func(): m.act("PASS_PRIORITY_CANCEL_ALL_ACTIONS")],
		"-",
		["Guardar y salir", save_game if save_info.size() > 0 else Callable()],
		["Salir" if watching else "Rendirse y salir", func():
			if watching:
				leave.emit()
				return
			var v := UI.dialog(self, "¿Salir de la partida?", 420)
			_row(v, ([["Guardar y salir", save_game, true]] if save_info.size() > 0 else []) + [["Rendirme y salir", func():
				Saves.drop(m.table_id)
				leave.emit()], ["Seguir jugando", func(): UI.close(v)]])]], menu_b.global_position + Vector2(0, 40))

func _exit_tree() -> void:
	Replay.viewing = false
	Motor.busy = false
	Game.me = _keep.me
	Game.others = _keep.others
	Game.table = _keep.table
	Game.pid = _keep.pid

# ---------------------------------------------------------------- lo que cuenta el motor

# ---------------------------------------------------------------- mirar a la IA

var watching := false
var line: Array = []         # lo que queda por enseñar, comprimido
var speed := 1.0
var paused := false
var _next := 0
var _sig := ""

## La IA juega mucho más deprisa de lo que se puede mirar: se guarda y se enseña a su paso.
func _store(k: String, d) -> void:
	var v = d if k in ["GAME_INIT", "GAME_UPDATE"] else (d.get("gameView") if d is Dictionary else null)
	if v is Dictionary:
		var s := "%s|%s|%s|%s" % [v.get("turn"), v.get("step") if str(v.get("step", "")) in ["PRECOMBAT_MAIN", "DECLARE_ATTACKERS", "DECLARE_BLOCKERS", "POSTCOMBAT_MAIN"] else "", v.get("stack", {}).keys(), v.players.map(func(p): return [p.life, p.battlefield.keys(), p.graveyard.size(), p.exile.size(), p.battlefield.values().map(func(c): return c.get("tapped", false))])]
		if s == _sig and not k in ["GAME_OVER"]:
			return
		_sig = s
	line.append([k, var_to_bytes(d).compress(FileAccess.COMPRESSION_ZSTD), var_to_bytes(d).size()])

func _show_next() -> void:
	while line.size() > 0:
		var q: Array = line.pop_front()
		var d = bytes_to_var(q[1].decompress(q[2], FileAccess.COMPRESSION_ZSTD))
		_take(q[0], d)
		if q[0] != "CHATMESSAGE":
			break
	_next = Time.get_ticks_msec() + int(1100 / speed)

func _watch_bar() -> void:
	_bar("Mirando a la IA", [["Seguir" if paused else "Pausa", func():
		paused = not paused
		_watch_bar(), true]] + [1, 2, 4, 8].map(func(n): return ["x%d" % n if speed != n else "x%d ✓" % n, func():
			speed = n
			paused = false
			_watch_bar()]))

func _on(k: String, d) -> void:
	if k == "WATCHGAME":
		m.game = str(d.gameId)
		await m.ask("gameWatchStart", [m.game, ""])
		var c = await m.ask("chatFindByGame", [m.game])
		if c is String:
			chat_id = c
			m.tell("chatJoin", [c, "", ""])
		_watch_bar()
		return
	if watching:
		if k.begins_with("GAME_") or k in ["CHATMESSAGE", "END_GAME_INFO"]:
			_store(k, d)
		return
	_take(k, d)

func _take(k: String, d) -> void:
	heard = Time.get_ticks_msec()
	match k:
		"START_GAME":
			if m.game == str(d.gameId):
				return
			m.game = str(d.gameId)
			var hb: Hub = get_parent().hub
			if hub_owner() and hb:
				hb.call["gid"] = m.game
			await m.ask("gameJoin", [m.game, ""])
			var c = await m.ask("chatFindByGame", [m.game])
			if c is String:
				chat_id = c
				m.tell("chatJoin", [c, "", ""])
		"GAME_INIT", "GAME_UPDATE":
			_see(d)
			# algo se ha movido a mano mientras pensaba: puede que ahora se pueda jugar otra cosa
			if ask.get("k", "") == "GAME_SELECT" and not (ask.d.get("options") is Dictionary and (ask.d.options.has("possibleAttackers") or ask.d.options.has("possibleBlockers"))):
				can = {}
				for u in _playable():
					can[u] = true
		"GAME_UPDATE_AND_INFORM":
			_see(d.get("gameView"))
			if ask.is_empty() and not watching:
				_wait(str(d.get("message", "")))
		"GAME_INFORM_PERSONAL":
			_toast(_es(_flat(str(d.get("message", "")))))
		"GAME_ERROR":
			_toast(str(d))
			_note("El motor avisa de un error: %s" % str(d))
		"CHATMESSAGE", "SERVER_MESSAGE":
			if d is Dictionary:
				_log(d)
		"GAME_OVER", "END_GAME_INFO":
			_finish(k, d)
		_:
			if watching:
				if d is Dictionary and d.get("gameView") is Dictionary:
					_see(d.gameView)
			elif k.begins_with("GAME_") and d is Dictionary:
				if d.get("gameView") is Dictionary:
					_see(d.gameView)
				_question(k, d)

func hub_owner() -> bool:
	return online and m.cable == null

var chat_id := ""
func _say(t: String) -> void:
	chat.text = ""
	if t.strip_edges() != "" and chat_id != "":
		m.tell("chatSendMessage", [chat_id, "", t.left(300)])

static func _flat(s: String) -> String:
	s = Combat.rx("(?i)<br ?/?>").sub(s, " ", true)
	s = Combat.rx("<[^>]*>").sub(s, "", true)
	s = Combat.rx(" ?\\[[0-9a-f]{3}\\]").sub(s, "", true)
	return s.replace("\n", " ").replace("\u00a0", " ").replace("&nbsp;", " ").replace("&lt;", "<").replace("&gt;", ">").replace("&amp;", "&").replace("&#39;", "'").replace("&quot;", "\"").strip_edges()

var _echo := -999
func _log(d: Dictionary) -> void:
	var t := _flat(str(d.get("message", "")))
	if t == "" or Combat.rx("has (joined|reconnected|left)").search(t):
		return
	var who := str(d.get("username", d.get("userName", "")))
	last_logs.append(t)
	var tn := Combat.rx("^TURN (\\d+) for (.+?) \\(").search(t)
	if tn:
		t = t.replace("TURN " + tn.get_string(1), "TURN %d" % round_of(int(tn.get_string(1)), tn.get_string(2)))
	# lo hecho a mano ya se cuenta en su línea: la del motor diría lo mismo otra vez
	if t.begins_with("A mano: "):
		_echo = Time.get_ticks_msec()
	elif Time.get_ticks_msec() - _echo < 500 and Combat.rx("^\\S.* (puts|creates|removes|moves|gains|loses|draws) ").search(t) and not t.contains("(source"):
		if not t.contains(" creates "):
			_echo = 0
		return
	if Lang.now == "es" and str(d.get("messageType", "")) != "TALK":
		t = XEs.log(t)
		if t == "":
			return
	if not watching and get_parent().get("rec"):
		get_parent().rec.line(("%s: %s" % [who, t]) if who != "" and str(d.get("messageType", "")) == "TALK" else t)
	log_box.append_text(("[b]%s:[/b] " % who if who != "" and str(d.get("messageType", "")) == "TALK" else "") + t.replace("[", "[lb]") + "\n")

# ---------------------------------------------------------------- de su idioma al nuestro

const COUNTERS := {"loyalty": "lealtad", "charge": "carga", "lore": "capítulo", "shield": "escudo", "stun": "aturdimiento", "time": "tiempo", "oil": "aceite", "corpse": "cadáver", "p1p1": "+1/+1", "m1m1": "-1/-1"}

func _see(v) -> void:
	if not v is Dictionary or not v.has("players"):
		return
	view = v
	if watching:
		# abajo, quien lleva mi mazo
		var low: Array = v.players.filter(func(p): return p.name == mats.keys()[0])
		v["myPlayerId"] = (low[0] if low.size() > 0 else v.players[0]).playerId
	Game.pid = str(v.get("myPlayerId", ""))
	_chiefs(v)
	var all := {}
	for p in v.players:
		all[p.playerId] = _person(p, v)
	# cartas cuyo dueño no es quien las controla
	Game.me = all.get(Game.pid, {})
	if Game.me.is_empty():
		return
	Game.others = {}
	for p in all:
		if p != Game.pid:
			Game.others[p] = all[p]
	var st := str(v.get("step", ""))
	Game.table = Game.table.duplicate()
	Game.table.merge({"on": true, "turn": _now_round(), "active": str(v.get("activePlayerId", "")), "order": all.keys(), "phase": 4, "gid": "motor " + m.game if m else "motor"}, true)
	if not watching and get_parent().get("rec"):
		get_parent().rec.all_dirty()
	step = st
	for p in all:
		if not boards.has(p):
			var b := BoardView.new(p, self)
			b.low = p == Game.pid
			add_child(b)
			for q in [b.minus, b.plus]:
				if q:
					q.visible = false
			move_child(b, 0)
			boards[p] = b
	_mark_turn()
	_soon()

# ---------------------------------------------------------------- en qué turno vamos

## El motor suma uno con cada jugador. Aquí el turno solo sube cuando vuelve a quien empezó.
var rounds := {}             # turno del motor -> [turno de la mesa, de quién]
var first := ""              # nombre de quien empezó

func round_of(n: int, who: String) -> int:
	if n < 1 or who == "":
		return 1
	if rounds.has(n) and rounds[n][1] == who:
		return rounds[n][0]
	# si se ha vuelto atrás, lo de después ya no vale
	for k in rounds.keys():
		if k >= n:
			rounds.erase(k)
	# el motor los da en orden contrario al de juego
	var ord: Array = view.get("players", []).map(func(p): return p.name)
	ord.reverse()
	if first == "" and n == 1:
		first = who
	var start := maxi(0, ord.find(first))
	var at := func(x: String) -> int: return posmod(ord.find(x) - start, maxi(1, ord.size()))
	var last: int = rounds.keys().max() if rounds.size() > 0 else 0
	var r := 1
	if last > 0:
		r = rounds[last][0]
		# el mismo jugador dos veces seguidas es un turno extra; si la cuenta da la vuelta, empieza otro
		if who != rounds[last][1] and at.call(who) <= at.call(rounds[last][1]):
			r += 1
	elif n > 1:
		r = (n - 1) / maxi(1, ord.size()) + 1
	rounds[n] = [r, who]
	if save_info.size() > 0:
		save_info["rounds"] = {"n": n, "r": r, "who": who, "first": first}
	var hb: Hub = get_parent().get("hub") if get_parent() else null
	if hb:
		hb.call["rounds"] = {"n": n, "r": r, "who": who, "first": first}
	return r

## Al entrar a mitad, por dónde iba la mesa.
func round_from(d) -> void:
	if d is Dictionary and d.has("n"):
		rounds = {int(d.n): [int(d.r), str(d.who)]}
		first = str(d.get("first", ""))

func _now_round() -> int:
	return round_of(int(view.get("turn", 0)), str(view.get("activePlayerName", "")))

# ---------------------------------------------------------------- guardar la partida

var save_info := {}          # solo en el ordenador que lleva el motor

## Al empezar cada turno se apunta por dónde va: si algo se cierra de golpe, también se puede seguir.
func _mark_turn() -> void:
	if save_info.is_empty() or over or int(view.get("turn", 0)) == int(save_info.get("turn", 0)):
		return
	save_info["turn"] = int(view.turn)
	save_info["round"] = _now_round()
	save_info["at"] = Time.get_unix_time_from_system()
	save_info["day"] = Time.get_datetime_string_from_system(false, true).left(16)
	save_info["who"] = view.players.map(func(p): return [str(mats.get(p.name, {}).get("name", p.name)), int(p.life)])
	Saves.write(m.table_id, save_info)

func save_game() -> void:
	var id = await m.ask("gameSave", [m.game, ""])
	if not id is String:
		_toast(Lang.x("No se ha podido guardar: %s") % m.error)
		return
	save_info["kept"] = true
	save_info["turn"] = 0
	_mark_turn()
	over = true
	if online:
		Net.send({"k": "me", "a": "guardada"})
		await get_tree().create_timer(.8).timeout
	await m.ask("gameClose", [m.game, "", ",".join(save_info.names.values())], 10)
	leave.emit()

var step := ""
var _due := false
func _soon() -> void:
	if not _due:
		_due = true
		_later.call_deferred()

func _later() -> void:
	_due = false
	if is_inside_tree():
		Aura._frame = -1
		Extra.fresh()
		_place()

func _person(p: Dictionary, v: Dictionary) -> Dictionary:
	var s: Dictionary = Game.me.duplicate() if Game.me.has("zones") else {}
	var look: Dictionary = mats.get(p.name, {})
	s.merge({"name": look.get("name", p.name), "life": int(p.life), "gid": "motor", "dead": p.get("hasLeft", false) or int(p.life) <= 0 and int(v.get("turn", 0)) > 1, "tax": {}, "cd": {}, "pool": {}, "stack": [], "mode": "manual",
		"mat": look.get("mat", ""), "back": look.get("back", ""), "art": look.get("art", ""), "ci": look.get("ci", _colors(p)), "cmds": [], "poison": 0, "energy": 0, "exp": 0, "monarch": p.get("monarch", false), "owe": [], "rad": 0, "cb": false}, true)
	for c in p.get("counters", []):
		var n := str(c.get("name", ""))
		if n in ["poison", "energy", "experience", "rad"]:
			s[{"experience": "exp"}.get(n, n)] = int(c.count)
	var z := {"lib": [], "hand": [], "bf": [], "gy": [], "ex": [], "cmd": []}
	for c in p.get("battlefield", {}).values():
		z.bf.append(_card(c, p.playerId, "bf"))
	for c in p.get("graveyard", {}).values():
		z.gy.append(_card(c, p.playerId, "gy"))
	for c in p.get("exile", {}).values():
		z.ex.append(_card(c, p.playerId, "ex"))
	for c in p.get("commandList", []):
		if str(c.get("mageObjectType", "")) == "COMMANDER":
			var k := _card(c, p.playerId, "cmd")
			k["cm"] = true
			z.cmd.append(k)
	for k in chiefs:
		if chiefs[k].own == p.playerId:
			s.cmds.append(chiefs[k])
	s.cd = wounds.get(p.name, {})
	if p.playerId == v.get("myPlayerId", ""):
		for c in v.get("myHand", {}).values():
			z.hand.append(_card(c, p.playerId, "hand"))
		z.hand = _sorted(z.hand)
	s["zones"] = z
	s["n_lib"] = int(p.get("libraryCount", 0))
	s["n_hand"] = int(p.get("handCount", 0))
	var mp: Dictionary = p.get("manaPool", {})
	for q in [["white", "W"], ["blue", "U"], ["black", "B"], ["red", "R"], ["green", "G"], ["colorless", "C"]]:
		if int(mp.get(q[0], 0)) > 0:
			s.pool[q[1]] = int(mp[q[0]])
	return s

func _colors(p: Dictionary) -> Array:
	var o: Array = []
	for k in chiefs:
		if chiefs[k].own == p.playerId:
			for x in chiefs[k].get("ci", []):
				if not o.has(x):
					o.append(x)
	return o

var chiefs := {}             # nombre del comandante y dueño -> {u, s, n, own}
var wounds := {}             # víctima -> {comandante: daño}

## Quiénes son los comandantes y el daño de combate que ha hecho cada uno, que el motor apunta en su texto.
func _chiefs(v: Dictionary) -> void:
	for p in v.players:
		for c in p.get("commandList", []):
			if str(c.get("mageObjectType", "")) == "COMMANDER":
				var k := "%s|%s" % [c.name, c.get("ownerId", p.playerId)]
				var s := _find(c)
				if not chiefs.has(k) or chiefs[k].s == "":
					chiefs[k] = {"u": str(c.id), "s": s, "n": str(c.name), "own": str(c.get("ownerId", p.playerId)), "ci": Array(Combat.rx("[^WUBRG]").sub(str(c.get("originalColorIdentity", "")), "", true).split("", false))}
	for p in v.players:
		for c in p.battlefield.values() + p.get("commandList", []) + p.graveyard.values() + p.exile.values():
			var k := "%s|%s" % [c.get("name", ""), c.get("ownerId", p.playerId)]
			if not chiefs.has(k):
				continue
			for r in c.get("rules", []):
				if not str(r).contains("combat damage to player"):
					continue
				for q in Combat.rx("did (\\d+) combat damage to player ([A-Za-z0-9_]+)").search_all(_flat(str(r))):
					if not wounds.has(q.get_string(2)):
						wounds[q.get_string(2)] = {}
					wounds[q.get_string(2)][chiefs[k].u] = int(q.get_string(1))

func _sorted(a: Array) -> Array:
	var how: String = Game.profile.get("hsort", "cost")
	var l: Array = a.map(func(c): return [_key(c, how), c])
	l.sort_custom(func(x, y):
		for i in 4:
			if x[0][i] != y[0][i]:
				return x[0][i] < y[0][i]
		return x[1].u < y[1].u)
	l = l.map(func(x): return x[1])
	if horder.is_empty():
		return l
	# ordenada a mano: las nuevas van al final
	var o: Array = []
	for u in horder:
		for c in l:
			if c.u == u:
				o.append(c)
	for c in l:
		if not horder.has(c.u):
			o.append(c)
	return o

var horder: Array = []       # orden de la mano puesto a mano
var pins := {}               # cartas mías colocadas a mano: u -> [x, y]
var sort_b: Button
const SORTS := [["cost", "Por coste"], ["type", "Por tipo"], ["color", "Por color"]]

func _key(c: Dictionary, how: String) -> Array:
	var ty: String = c.ty
	var first := 0
	if how == "type":
		var l := ["CREATURE", "PLANESWALKER", "BATTLE", "ARTIFACT", "ENCHANTMENT", "INSTANT", "SORCERY"]
		first = l.size()
		for i in l.size():
			if ty.contains(l[i]):
				first = i
				break
	elif how == "color":
		var mana := str(Cards.db.get(c.s, {}).get("mana", "")).split("//")[0]
		var on: Array = ["W", "U", "B", "R", "G"].filter(func(x): return mana.contains(x))
		first = 6 if on.is_empty() else (5 if on.size() > 1 else "WUBRG".find(on[0]))
	return [0 if ty.contains("LAND") else 1, first, float(c.mv), str(c.n)]

func _sort_menu() -> void:
	UI.menu(self, SORTS.map(func(s): return [("✓ " if horder.is_empty() and s[0] == Game.profile.get("hsort", "cost") else "    ") + Lang.x(s[1]), func():
		Game.profile["hsort"] = s[0]
		Game.save_profile()
		horder = []
		Game.me.zones.hand = _sorted(Game.me.zones.hand)
		_soon()]), sort_b.global_position + Vector2(0, -120))

## Cambia una carta de sitio en la mano.
func _hand_to(u: String, before: String) -> void:
	horder = Game.me.zones.hand.map(func(c): return c.u)
	var back: bool = horder.find(u) < horder.find(before)
	horder.erase(u)
	horder.insert(horder.find(before) + (1 if back else 0), u)
	Game.me.zones.hand = _sorted(Game.me.zones.hand)
	_soon()

func pin(l: Array, at: Vector2, heap := false) -> void:
	for i in l.size():
		pins[l[i]] = [snappedf(clampf(at.x + (0.0 if heap else i * 0.05), 0, 1), 0.001), snappedf(clampf(at.y, 0, 1), 0.001)]
	_repin()

func _repin() -> void:
	for c in Game.me.zones.bf:
		c.erase("px")
		c.erase("py")
		if pins.has(c.u):
			c["px"] = pins[c.u][0]
			c["py"] = pins[c.u][1]
	_soon()

## Una carta del motor con la forma de las nuestras.
func _card(c: Dictionary, p: String, z: String) -> Dictionary:
	var ty: String = " ".join(c.get("cardTypes", []))
	var token: bool = c.get("isToken", false) or str(c.get("mageObjectType", "")) == "TOKEN"
	var nm := str(c.get("name", ""))
	var down: bool = c.get("faceDown", false) and nm == ""
	# una ficha que es copia de una carta lleva su nombre; las demás acaban en « Token»
	var made: bool = token and nm.ends_with(" Token")
	if made:
		nm = nm.trim_suffix(" Token")
	var k := {"u": str(c.get("id", "")), "n": nm, "s": "" if down else (_token(c, nm) if made else _find(c)), "o": str(c.get("ownerId", p)), "t": c.get("tapped", false), "ty": ty, "mv": c.get("manaValue", 0), "eng": true}
	if str(k.o) == "":
		k.o = p
	k["r"] = 0 if ty.contains("CREATURE") else (2 if ty.contains("LAND") else 1)
	if down:
		k["fd"] = true
	if token:
		k["k"] = true
	if c.get("copy", false):
		k["cp"] = true
	if c.get("transformed", false):
		k["f"] = 1
	var pw := str(c.get("power", ""))
	if ty.contains("CREATURE") or ty.contains("VEHICLE"):
		k["vp"] = [pw, str(c.get("toughness", ""))]
	if made and by_hand.arts.has(nm):
		var f := by_hand.face(by_hand.arts[nm])
		k.s = ""
		k.n = f.n
		k["x"] = f.x
		if f.has("im"):
			k["im"] = f.im
		if f.has("imf"):
			k["imf"] = true
	elif k.s == "":
		k["x"] = {"n": nm, "type": _type(c), "text": "\n".join(c.get("rules", []).map(func(r): return _flat(str(r)).replace("{this}", nm))), "p": pw if k.has("vp") else "", "t": str(c.get("toughness", "")) if k.has("vp") else "", "or": ""}
	var cn := {}
	for q in c.get("counters", []) if c.get("counters") is Array else []:
		var w := str(q.get("name", ""))
		cn[COUNTERS.get(w, w)] = int(q.get("count", 0))
	if ty.contains("PLANESWALKER") and not cn.has("lealtad") and str(c.get("loyalty", "")).is_valid_int():
		cn["lealtad"] = int(c.loyalty)
	if cn.size() > 0:
		k["c"] = cn
	if c.get("attachedToPermanent", false) and str(c.get("attachedTo", "")) != "":
		k["a"] = str(c.attachedTo)
	if int(c.get("damage", 0)) > 0 and z == "bf":
		k["note"] = "%d de daño" % int(c.damage)
	if c.get("summoningSickness", false) and ty.contains("CREATURE"):
		k["sick"] = true
	k["rules"] = c.get("rules", [])
	if k.s != "" and not down:
		Cards.early_big(k.s, int(k.get("f", 0)))
	if z == "bf" and ty.contains("LAND"):
		# las tierras que dan lo mismo se montan unas sobre otras
		var mk: Array = _makes(c)[0].duplicate()
		mk.sort()
		if mk.size() > 0:
			k["mk"] = "".join(mk) + ("!" if _special(c) else "")
	if z == "bf" and pins.has(k.u) and p == Game.pid:
		k["px"] = pins[k.u][0]
		k["py"] = pins[k.u][1]
	for g in view.get("combat", []):
		if g.get("attackers", {}).has(k.u):
			k["atk"] = str(g.get("defenderId", ""))
	return k

static func _type(c: Dictionary) -> String:
	var up := func(a): return " ".join(a.map(func(x): return str(x).capitalize()))
	var l: String = up.call(c.get("superTypes", []) + c.get("cardTypes", []))
	return l + (" — " + up.call(c.subTypes) if c.get("subTypes", []).size() > 0 else "")

const FACES := "user://fichas.json"
var faces := {}              # nombre, fuerza y color de una ficha -> su carta de Scryfall
var _asking := {}

## La imagen de una ficha: la de Scryfall con el mismo nombre, fuerza y colores.
func _token(c: Dictionary, nm: String) -> String:
	if faces.is_empty():
		var j = JSON.parse_string(FileAccess.get_file_as_string(FACES)) if FileAccess.file_exists(FACES) else null
		faces = j if j is Dictionary else {"-": ""}
	var body: bool = c.get("cardTypes", []).has("CREATURE")
	# la fuerza de ahora puede llevar contadores: manda la impresa
	var printed := func(k: String) -> String:
		var o = c.get("original" + k.capitalize())
		return str(int(o.get("cardValue", 0))) if o is Dictionary else str(c.get(k, ""))
	var pt := "%s/%s" % [printed.call("power"), printed.call("toughness")] if body else ""
	var col := ""
	for q in [["white", "W"], ["blue", "U"], ["black", "B"], ["red", "R"], ["green", "G"]]:
		if c.get("color", {}).get(q[0], false):
			col += q[1]
	var key := "%s|%s|%s" % [nm, pt, col]
	if faces.has(key):
		return faces[key]
	if not _asking.has(key):
		_asking[key] = true
		_ask_token.call_deferred(key, nm, pt, col, "\n".join(c.get("rules", [])).to_lower())
	return ""

func _ask_token(key: String, nm: String, pt: String, col: String, rules: String) -> void:
	var r := await Cards.api("/cards/search?unique=cards&q=" + ("t:token !\"%s\"" % nm).uri_encode())
	var best := {}
	var top := -99.0
	for c in r.get("data", []):
		var f: Dictionary = c.card_faces[0] if c.has("card_faces") and not c.has("image_uris") else c
		var v := 0.0
		if pt != "" and "%s/%s" % [f.get("power", ""), f.get("toughness", "")] == pt:
			v += 4
		var cl: Array = f.get("colors", c.get("colors", []))
		var same := cl.size() == col.length()
		for x in cl:
			same = same and col.contains(str(x))
		v += 3 if same else 0
		for w in ["flying", "haste", "trample", "lifelink", "vigilance", "deathtouch", "menace", "can't block"]:
			if rules.contains(w) == str(f.get("oracle_text", "")).to_lower().contains(w):
				v += 0.4
		if v > top:
			top = v
			best = c
	if best.is_empty():
		if r.has("data") or r.get("object", "") == "error" and not r.get("net", false):
			faces[key] = ""
		else:
			_asking.erase(key)
		return
	Cards.add(best)
	faces[key] = best.id
	var w := FileAccess.open(FACES, FileAccess.WRITE)
	if w:
		w.store_string(JSON.stringify(faces))
	if is_inside_tree():
		_resee()

## La carta de Scryfall con esa edición y número. Si no se conoce, se pide.
func _find(c: Dictionary) -> String:
	var by := "n:" + str(c.get("name", ""))
	if ids.has(by) and (c.get("ownerId", "") == Game.pid or not ids.has("%s/%s" % [c.get("expansionSetCode", ""), c.get("cardNumber", "")])):
		return ids[by]
	var key := "%s/%s" % [c.get("expansionSetCode", ""), c.get("cardNumber", "")]
	if ids.has(key):
		return ids[key]
	if names.has(str(c.get("name", ""))):
		return names[str(c.name)]
	if str(c.get("name", "")) != "" and not wanted.has(key):
		wanted[key] = {"set": str(c.get("expansionSetCode", "")).to_lower(), "cn": str(c.get("cardNumber", "")), "n": str(c.name), "state": 0}
		_fetch.call_deferred()
	return ""

var _busy := false
func _fetch() -> void:
	if _busy:
		return
	_busy = true
	await get_tree().create_timer(.03).timeout
	while is_inside_tree():
		var l: Array = wanted.keys().filter(func(k): return int(wanted[k].state) < 2).slice(0, 75)
		if l.is_empty():
			break
		var q: Array = l.map(func(k): return {"set": wanted[k].set, "collector_number": wanted[k].cn} if int(wanted[k].state) == 0 and wanted[k].cn != "" and wanted[k].cn != "0" else {"name": wanted[k].n})
		var r := await Cards.api("/cards/collection", {"identifiers": q})
		if not r.has("data"):
			await get_tree().create_timer(3).timeout
			continue
		for c in r.data:
			Cards.add(c)
			var key := "%s/%s" % [str(c.set).to_upper(), c.collector_number]
			for k in l:
				var w: Dictionary = wanted[k]
				if k == key or int(w.state) == 1 and Motor.bare(str(c.name)).get_slice(" // ", 0) == w.n:
					ids[k] = c.id
					w.state = 2
		for k in l:
			if int(wanted[k].state) < 2:
				wanted[k].state = int(wanted[k].state) + 1
		_resee()
	_busy = false

func _resee() -> void:
	if view.size() > 0:
		_see(view)

var names := {}              # cartas de los mazos de la mesa, por nombre: así no hay que preguntar por ellas

## Los mazos que se conocen desde el principio se van descargando mientras empieza la partida.
func expect(d: Dictionary) -> void:
	for c in d.cards:
		for nm in str(Cards.db.get(c.id, {}).get("n", c.n)).split(" // "):
			if not names.has(Motor.bare(nm)):
				names[Motor.bare(nm)] = c.id
	Cards.preload_deck(d.cards)

var kinds := {}              # tipos de criatura de mi mazo, con cuántas llevo

## Mis cartas salen con la edición que tengo en el mazo.
func know(d: Dictionary) -> void:
	by_hand.deck = d
	expect(d)
	for c in d.cards:
		var k: Dictionary = Cards.db.get(c.id, {})
		var ty: String = str(k.get("type", ""))
		if ty.contains("Creature") or ty.contains("Kindred"):
			for w in ty.get_slice("//", 0).get_slice("—", 1).split(" ", false):
				kinds[w] = int(kinds.get(w, 0)) + int(c.q)
	for c in d.cards:
		var k: Dictionary = Cards.db.get(c.id, {})
		for nm in str(k.get("n", c.n)).split(" // "):
			ids["n:" + Motor.bare(nm)] = c.id
		if k.has("set"):
			ids["%s/%s" % [str(k.set).to_upper(), k.get("cn", "")]] = c.id

# ---------------------------------------------------------------- preguntas

func _question(k: String, d: Dictionary) -> void:
	if panel and is_instance_valid(panel):
		panel.queue_free()
		panel = null
	asks += 1
	ask = {"k": k, "d": d}
	can = {}
	picked = []
	var op: Dictionary = d.get("options") if d.get("options") is Dictionary else {}
	var t := _es(_flat(str(d.get("message", ""))))
	match k:
		"GAME_SELECT":
			if op.has("possibleAttackers"):
				picked = _fighting("attackers")
				for u in op.possibleAttackers + picked:
					can[u] = true
				var l: Array = []
				if picked.size() > 0:
					l.append(["Atacar (%d)" % picked.size(), func(): _yes(true), true])
					l.append(["Quitar atacantes", func(): _text("clear")])
				else:
					l.append(["No atacar", func(): _yes(true), true])
				if str(op.get("specialButton", "")) != "" and op.possibleAttackers.size() > 0:
					l.append(["Atacar con todo", func(): _text("special")])
				_bar("Elige con quién atacas", l)
			elif op.has("possibleBlockers"):
				picked = _fighting("blockers")
				for u in op.possibleBlockers + picked:
					can[u] = true
				_bar("Elige con quién bloqueas y luego a quién", [["Bloquear (%d)" % picked.size() if picked.size() > 0 else "No bloquear", func(): _yes(true), true]] + ([["Quitar bloqueos", func(): _text("clear")]] if picked.size() > 0 else []))
			else:
				_priority()
		"GAME_TARGET":
			picked = op.get("chosenTargets", []) if op.get("chosenTargets") is Array else []
			var from: Dictionary = d.get("cardsView1") if d.get("cardsView1") is Dictionary else {}
			var ts: Array = d.get("targets") if d.get("targets") is Array else []
			if ts.is_empty():
				ts = op.get("possibleTargets") if op.get("possibleTargets") is Array else from.keys()
			for u in ts + picked:
				can[u] = true
			var done := str(op.get("UI.right.btn.text", ""))
			var l: Array = []
			if done != "" or not d.get("flag", false) and picked.is_empty() and from.size() > 0:
				l.append(["Hecho" if picked.size() > 0 or done != "" else "Ninguna", func(): _uuid(null), true])
			elif not d.get("flag", false):
				l.append(["Cancelar", func(): _uuid(null)])
			# en el mismo orden en que están sentados arriba, y yo el último
			for p in seats():
				if can.has(p):
					l.append([Lang.x("A ti") if p == Game.pid else Game.pname(p), func(): _uuid(p)])
			_bar(t, l)
			if from.size() > 0:
				_pick_cards(t, from.values(), l)
			elif ts.any(func(u): return not _on_view(u)):
				_pick_cards(t, _loose(ts), l)
		"GAME_ASK":
			var yes := _es(str(op.get("UI.left.btn.text", "Yes")))
			var no := _es(str(op.get("UI.right.btn.text", "No")))
			var src := _flat(str(op.get("secondMessage", ""))) if op.get("secondMessage") != null else ""
			if str(op.get("webPrompt", "")) == "mulligan":
				_bar("¿Te quedas esta mano?", [["Me la quedo", func(): _yes(false), true], ["Mulligan", func(): _yes(true)]])
			else:
				_bar((src + ". " if src != "" and not t.contains(src) else "") + t, [[yes, func(): _yes(true), true], [no, func(): _yes(false)]])
		"GAME_PLAY_MANA", "GAME_PLAY_XMANA":
			_can_alone = ""
			if auto_pay and k == "GAME_PLAY_MANA" and _pay(str(d.get("message", ""))):
				paid_at = asks
				return
			for u in _playable():
				can[u] = true
			var l: Array = []
			if k == "GAME_PLAY_XMANA":
				l.append(["Hecho", func(): _yes(true), true])
			if str(op.get("specialButton", "")) != "" or view.get("special", false):
				l.append([_es(str(op.get("specialButton", "Pago especial"))), func(): _text("special")])
			if k == "GAME_PLAY_MANA" and auto_pay and _can_alone != "":
				l.append(["Solo, con las normales", func():
					_alone = _can_alone
					_question(k, d), true])
			l.append(["Cancelar", func(): _yes(false)])
			_bar(t, l)
			paid_at = asks
		"GAME_CHOOSE_ABILITY":
			if auto_pay and paid_at == asks - 1:
				var one := _which(d.get("choices", {}))
				if one != "":
					_uuid(one)
					return
			_list(t, d.get("choices", {}), func(u): _uuid(u))
		"GAME_CHOOSE_PILE":
			_piles(t, d)
		"GAME_CHOOSE_CHOICE":
			_choice(t, d.get("choice", {}))
		"GAME_GET_AMOUNT":
			_amount(t, int(d.get("min", 0)), int(d.get("max", 0)), op.get("canCancel", false))
		"GAME_GET_MULTI_AMOUNT":
			_split(t if t != "" else _es(str(op.get("title", ""))), d)
	_soon()

func _playable() -> Array:
	return view.get("canPlayObjects", {}).get("objects", {}).keys()

## Lo que se puede hacer de verdad, sin contar girar tierras.
func _useful() -> Array:
	var o: Dictionary = view.get("canPlayObjects", {}).get("objects", {})
	return o.keys().filter(func(u):
		for k in ["basicPlayAbilities", "basicCastAbilities", "other"]:
			if o[u] is Dictionary and o[u].get(k) is Array and o[u][k].size() > 0:
				return true
		return false)

var asks := 0
var heard := 0
var nudges := 0

## Si pasa un rato sin noticias, se le pide al motor que repita la pregunta por si se ha perdido.
func _process(_d: float) -> void:
	if watching:
		if not paused and line.size() > 0 and Time.get_ticks_msec() > _next:
			_show_next()
		return
	if over or not ask.is_empty() or m == null or not m.up:
		return
	if view.is_empty():
		# al volver a una partida empezada, a veces hay que llamar dos veces
		if m.game != "" and Time.get_ticks_msec() - heard > 4000:
			heard = Time.get_ticks_msec()
			nudges += 1
			m.tell("gameJoin", [m.game, ""])
			m.tell("gameResync", [m.game, ""])
		return
	if Time.get_ticks_msec() - heard > 5000:
		heard = Time.get_ticks_msec()
		nudges += 1
		m.tell("gameResync", [m.game, ""])

func _priority() -> void:
	var mine: bool = view.get("activePlayerId", "") == Game.pid
	var st: Dictionary = view.get("stack", {})
	var main: bool = step in ["PRECOMBAT_MAIN", "POSTCOMBAT_MAIN"]
	for u in _playable():
		can[u] = true
	# sin nada que hacer no se pregunta; se deja ver un momento lo que pasa
	if auto_pass and _useful().is_empty() and not (mine and main and st.is_empty()):
		_wait("Esperando...")
		var asked := asks
		await get_tree().create_timer(.7 if st.size() > 0 else .12).timeout
		if asks == asked and not ask.is_empty() and is_inside_tree():
			_yes(false)
		return
	var l: Array = []
	if st.size() > 0:
		l = [["Que se resuelva", func(): _yes(false), true], ["Todo lo de la pila", func(): _act("PASS_PRIORITY_UNTIL_STACK_RESOLVED")]]
		_bar("¿Respondes?", l)
	elif mine:
		l.append([{"PRECOMBAT_MAIN": "Al combate", "POSTCOMBAT_MAIN": "Acabar el turno"}.get(step, "Seguir"), func(): _yes(false), true])
		if step == "PRECOMBAT_MAIN":
			l.append(["Pasar el turno", func(): _act("PASS_PRIORITY_UNTIL_NEXT_TURN")])
		_bar("Es tu turno. Juega cartas o sigue." if main else "Puedes jugar instantáneos y habilidades.", l)
	else:
		_bar(Lang.x("Turno de %s. ¿Haces algo?") % Game.pname(str(view.get("activePlayerId", ""))), [["Seguir", func(): _yes(false), true], ["Nada hasta mi turno", func(): _act("PASS_PRIORITY_UNTIL_MY_NEXT_TURN")]])

func _fighting(k: String) -> Array:
	var o: Array = []
	for g in view.get("combat", []):
		for u in g.get(k, {}):
			if str(g[k][u].get("controllerId", Game.pid)) == Game.pid:
				o.append(u)
	return o

func _on_view(u: String) -> bool:
	if boards.has(u) or view.get("myHand", {}).has(u) or view.get("stack", {}).has(u):
		return true
	for p in view.players:
		if p.battlefield.has(u) or p.get("commandList", []).any(func(c): return c.id == u):
			return true
	return false

func _loose(l: Array) -> Array:
	var o: Array = []
	for p in view.players:
		for z in ["graveyard", "exile"]:
			for u in p.get(z, {}):
				if l.has(u):
					o.append(p[z][u])
	return o

# contestar cierra la pregunta
func _done() -> void:
	ask = {}
	can = {}
	if panel and is_instance_valid(panel):
		panel.queue_free()
	panel = null
	bar.visible = false
	_soon()

func _yes(v: bool) -> void:
	_done()
	m.yes(v)

# ---------------------------------------------------------------- volver atrás

var back_b: Button

## Antes de cada jugada mía se apunta cómo estaba la mesa.
func mark_play() -> void:
	if ask.get("k", "") == "GAME_SELECT" and view.get("activePlayerId", "") == Game.pid and view.get("stack", {}).is_empty() and step in ["PRECOMBAT_MAIN", "POSTCOMBAT_MAIN"]:
		m.tell("gameManual", [m.game, "", '{"op":"marca"}'])

func go_back() -> void:
	if over or watching:
		return
	if ask.get("k", "") in ["GAME_PLAY_MANA", "GAME_PLAY_XMANA"]:
		# a medio pagar: se cancela y se vuelve a como estaba antes de lanzarla
		_yes(false)
		for i in 20:
			await get_tree().create_timer(.1).timeout
			if ask.get("k", "") == "GAME_SELECT":
				break
	if await m.ask("gameManual", [m.game, "", '{"op":"atras"}'], 10) == true:
		return
	if m.error.contains("espera"):
		_toast(Lang.x("Ahora no se puede: espera a que te toque, con la pila vacía."))
		return
	var v := UI.dialog(self, "Deshacer", 520)
	var l := UI.label("En esta fase no hay ninguna jugada tuya que deshacer. Puedes volver al principio de un turno; afecta a toda la mesa.", 18)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	for q in [["Al principio de este turno", 0], ["Al principio del turno anterior", 1]]:
		v.add_child(UI.button(q[0], func():
			UI.close(v)
			if await m.ask("gameManual", [m.game, "", JSON.stringify({"op": "turno", "n": q[1]})], 10) != true:
				_toast(Lang.x("No se puede volver tan atrás."))))

func _uuid(u) -> void:
	if u != null and ask.get("k", "") == "GAME_SELECT":
		_used = str(u)
	if u != null and ask.get("k", "") == "GAME_SELECT" and can.has(u) and not picked.has(u):
		mark_play()
	_done()
	m.uuid(u)

func _text(s: String) -> void:
	_done()
	m.text(s)

func _act(a: String) -> void:
	# la orden ya contesta por sí sola: otro «no» se colaría en la pregunta siguiente y saltaría mi fase principal
	_done()
	m.act(a)

func _bar(t: String, l: Array) -> void:
	msg.text = Lang.x(t).replace("[", "[lb]")
	for c in btns.get_children():
		btns.remove_child(c)
		c.queue_free()
	for q in l:
		var b := UI.button(Lang.x(q[0]), q[1], q.size() > 2 and q[2])
		b.focus_mode = FOCUS_NONE
		btns.add_child(b)
	bar.visible = true
	_place_bar.call_deferred()

func _wait(t: String) -> void:
	if t == "":
		bar.visible = false
		return
	# mientras juegan los demás basta con la fase y el registro
	bar.visible = false

## Entre los rivales y mi mesa, para no tapar ninguna carta mía.
func _place_bar() -> void:
	var w := size.x - SIDE
	var room := w - 650 - menu_b.size.x - 26
	var need := 0.0
	for b in btns.get_children():
		if not b.is_queued_for_deletion():
			need += b.get_combined_minimum_size().x + 8
	btns.size_flags_vertical = SIZE_SHRINK_CENTER
	# la altura se calcula aquí: si la mide el texto antes de tener su ancho, la barra sale enorme
	var wide := maxf(140, room - need - 40)
	var tall := msg.get_theme_font("normal_font").get_multiline_string_size(msg.get_parsed_text(), HORIZONTAL_ALIGNMENT_LEFT, wide, 19).y
	msg.custom_minimum_size = Vector2(0, minf(tall + 6, 190))
	msg.scroll_active = tall > 190
	bar.size = Vector2(room, 0)
	bar.position = Vector2(650, _top - 2)
	bar.size.x = room

var _top := 0.0

func _toast(t: String) -> void:
	var l := UI.label(t, 19)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.panel(14))
	p.add_child(l)
	p.z_index = 20
	add_child(p)
	p.reset_size()
	p.position = Vector2((size.x - SIDE - p.size.x) / 2, size.y * 0.42)
	get_tree().create_timer(2.6).timeout.connect(p.queue_free)

# ---------------------------------------------------------------- pagar solo

const BASICS := {"PLAINS": "W", "ISLAND": "U", "SWAMP": "B", "MOUNTAIN": "R", "FOREST": "G"}

func _makes(c: Dictionary) -> Array:
	var o: Array = []
	var bad := false
	for s in c.get("subTypes", []):
		if BASICS.has(str(s)):
			o.append(BASICS[str(s)])
	for r in c.get("rules", []):
		var t := _flat(str(r))
		var q := Combat.rx("^\\{T\\}: Add (.+)").search(t)
		if q == null:
			continue
		if q.get_string(1).contains("any color") or q.get_string(1).contains("color in your commander"):
			for x in "WUBRG":
				if not o.has(x):
					o.append(x)
		for z in Combat.rx("\\{([WUBRGC])\\}").search_all(q.get_string(1).get_slice(".", 0)):
			if not o.has(z.get_string(1)):
				o.append(z.get_string(1))
		if t.contains("damage to you") or t.contains("Pay 1 life"):
			bad = true
	return [o, bad]

## Lo que queda por pagar: [[colores que valen para cada símbolo], genérico], o vacío si no se entiende.
func _cost(text: String) -> Array:
	var pips: Array = []
	var gen := 0
	for q in Combat.rx("\\{([^}]+)\\}").search_all(_flat(text.get_slice("<div", 0))):
		var s := q.get_string(1)
		if s.is_valid_int():
			gen += int(s)
		elif s.length() == 1 and s in "WUBRGC":
			pips.append([s])
		elif s.contains("/") and not s.contains("P"):
			pips.append(Array(s.split("/")))
		else:
			return []
	return [pips, gen] if gen > 0 or pips.size() > 0 else []

## ¿Quita vida o da más de un maná? Esas las decide la persona.
static func _special(c: Dictionary) -> bool:
	for r in c.get("rules", []):
		var t := _flat(str(r))
		if not t.contains("Add ") or not t.contains("{T}"):
			continue
		if _costly(t):
			return true
	return false

static func _costly(t: String) -> bool:
	return Combat.rx("damage to you|[Pp]ay \\d+ life|lose \\d+ life|[Ss]acrifice|two mana|three mana|for each|amount of|Add X|Add \\{[^}]+\\} ?\\{").search(t) != null

var _used := ""              # lo último que he pulsado: si su habilidad pide girarla, no puede pagarse con ella misma
var _hands_off := ""         # hechizo que se ha pedido pagar a mano
var _alone := ""             # o que lo pague el juego con las normales
var _due_cost: Array = []

## Gira una fuente que sirva para lo que falta. Falso si hay que elegir a mano.
func _pay(text: String) -> bool:
	var what := _flat(text.get_slice("<div", 1)) if text.contains("<div") else text
	var cost := _cost(text)
	_due_cost = cost
	if cost.is_empty() or _hands_off == what:
		return false
	var pips: Array = cost[0]
	var gen: int = cost[1]
	# lo que ya flota se gasta antes
	var float_: Dictionary = Game.me.get("pool", {})
	var names := {"W": "WHITE", "U": "BLUE", "B": "BLACK", "R": "RED", "G": "GREEN", "C": "COLORLESS"}
	for p in pips:
		for x in p:
			if float_.has(x):
				_done()
				m.mana(Game.pid, names[x])
				return true
	if pips.is_empty() and float_.size() > 0:
		_done()
		m.mana(Game.pid, names[float_.keys()[0]])
		return true
	var mine: Dictionary = {}
	for p in view.players:
		if p.playerId == Game.pid:
			mine = p.battlefield
	var src: Array = []
	var odd := 0
	for u in _playable():
		if mine.has(u) and u != _used and not mine[u].get("tapped", false):
			var k := _makes(mine[u])
			if k[0].is_empty():
				continue
			if _special(mine[u]):
				odd += 1
			elif not " ".join(mine[u].get("cardTypes", [])).contains("CREATURE"):
				src.append([u, k[0]])
	# lo menos útil primero, para guardar las que dan de todo
	src.sort_custom(func(a, b): return a[1].size() < b[1].size())
	pips = pips.duplicate()
	pips.sort_custom(func(a, b): return src.filter(func(s): return s[1].any(func(x): return x in a)).size() < src.filter(func(s): return s[1].any(func(x): return x in b)).size())
	# ¿llegan las normales para todo?
	var left: Array = src.duplicate()
	var plan: Array = []
	var enough := true
	for p in pips:
		var hit = null
		for s in left:
			if s[1].any(func(x): return x in p):
				hit = s
				break
		if hit == null:
			enough = false
			break
		left.erase(hit)
		plan.append([hit[0], p])
	if enough:
		for i in gen:
			if left.is_empty():
				enough = false
				break
			var s: Array = left.pop_front()
			plan.append([s[0], s[1]])
	# con fuentes que quitan vida o dan de más, decide la persona; un botón deja que siga solo con las normales
	if odd > 0 and _alone != what:
		_can_alone = what if enough else ""
		return false
	if not enough:
		_can_alone = ""
		return false
	_paying = plan[0][1]
	_uuid(plan[0][0])
	return true

var _can_alone := ""

## Al girar una tierra para pagar, la habilidad que toca se elige sola. "" si hay que preguntar.
func _which(l: Dictionary) -> String:
	if _due_cost.is_empty():
		return ""
	var ok: Array = []
	for u in l:
		var t := _flat(str(l[u]))
		if not t.contains("Add "):
			return ""
		if _costly(t):
			return ""
		var c: Array = []
		if t.contains("any color") or t.contains("your commander"):
			c = ["W", "U", "B", "R", "G"]
		for q in Combat.rx("\\{([WUBRGC])\\}").search_all(t.get_slice("Add ", 1).get_slice(".", 0)):
			c.append(q.get_string(1))
		ok.append([u, c])
	for p in _due_cost[0]:
		for q in ok:
			if q[1].any(func(x): return x in p):
				_paying = p
				return str(q[0])
	if int(_due_cost[1]) > 0 and ok.size() > 0:
		ok.sort_custom(func(a, b): return a[1].size() < b[1].size())
		_paying = ok[0][1]
		return str(ok[0][0])
	return ""

# ---------------------------------------------------------------- ventanas para elegir

func _open(title: String, w := 760) -> VBoxContainer:
	var v := UI.dialog(self, "", w, false)
	panel = v
	while panel.get_parent() != self and panel.get_parent() != null:
		panel = panel.get_parent()
	var l := UI.label(title, 22)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	bar.visible = false
	return v

func _row(v: Control, l: Array) -> void:
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", 8)
	for q in l:
		h.add_child(UI.button(Lang.x(q[0]), q[1], q.size() > 2 and q[2]))
	v.add_child(h)

func _pick_cards(t: String, l: Array, more: Array) -> void:
	var v := _open(t, 900)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(900, minf(470, 235 * ceilf(l.size() / 5.0)))
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var g := HFlowContainer.new()
	g.size_flags_horizontal = SIZE_EXPAND_FILL
	sc.add_child(g)
	# primero las que se pueden elegir
	l = l.filter(func(c): return can.has(c.id)) + l.filter(func(c): return not can.has(c.id))
	for c in l:
		g.add_child(_tile(c, 160, can.has(c.id), func(): _uuid(c.id)))
	_row(v, more)

func _tile(c: Dictionary, w: float, on: bool, cb: Callable) -> Control:
	var b := Button.new()
	b.flat = true
	b.custom_minimum_size = Vector2(w, w * CardView.RATIO)
	b.disabled = not on
	var cv := CardView.new()
	cv.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(cv)
	var k := _card(c, Game.pid, "gy")
	cv.selected = picked.has(k.u)
	cv.setup(k, Game.pid, "gy")
	cv.place(Vector2.ZERO, b.custom_minimum_size, 0, false)
	cv.modulate = Color.WHITE if on else Color(.45, .45, .45)
	b.mouse_entered.connect(func(): preview(k))
	b.pressed.connect(cb)
	return b

func _list(t: String, l: Dictionary, cb: Callable) -> void:
	var v := _open(t)
	for u in l:
		var b := UI.button(_es(_flat(str(l[u]))), func(): cb.call(u))
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.x = 740
		v.add_child(b)

func _choice(t: String, c: Dictionary) -> void:
	var l := {}
	var keys = c.get("keyChoices")
	if keys is Dictionary and keys.size() > 0:
		l = keys
	else:
		for x in c.get("choices", []):
			l[x] = x
	# el color que hacía falta para pagar se contesta solo
	if _paying.size() > 0 and l.size() <= 6:
		var names := {"W": "White", "U": "Blue", "B": "Black", "R": "Red", "G": "Green", "C": "Colorless"}
		for x in _paying:
			for k in l:
				if str(l[k]).containsn(names[x]) or str(k).containsn(names[x]):
					_paying = []
					_text(str(k))
					return
	_paying = []
	var title := _es(_flat(str(c.get("message", t))))
	if l.size() <= 8:
		_list(title, l, func(k): _text(str(k)))
		return
	# primero los tipos de mi mazo, del que más llevo al que menos; el resto, por orden alfabético.
	# el motor marca con «(me)» y parecidos los que ya están en la mesa o en la mano
	var clean := {}
	for k in l:
		clean[k] = Combat.rx(" *\\([^)]*\\)$").sub(str(l[k]), "")
	var ks: Array = l.keys()
	var mine: Array = ks.filter(func(k): return kinds.has(clean[k]))
	mine.sort_custom(func(a, b): return [-kinds[clean[a]], clean[a]] < [-kinds[clean[b]], clean[b]])
	var rest: Array = ks.filter(func(k): return not kinds.has(clean[k]))
	rest.sort_custom(func(a, b): return clean[a].naturalnocasecmp_to(clean[b]) < 0)
	var v := _open(title)
	if mine.size() > 0:
		v.add_child(UI.label("De tu mazo", 17, UI.LIGHT))
		var gm := HFlowContainer.new()
		v.add_child(gm)
		for k in mine.slice(0, 20):
			gm.add_child(UI.button("%s (%d)" % [_es(clean[k]), kinds[clean[k]]], func(): _text(str(k)), k == mine[0]))
		v.add_child(UI.label("Todos los demás", 17, UI.LIGHT))
		ks = mine.slice(20) + rest
	else:
		ks = rest
	var f := LineEdit.new()
	f.placeholder_text = "Buscar"
	v.add_child(f)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(740, 420)
	v.add_child(sc)
	var g := HFlowContainer.new()
	g.size_flags_horizontal = SIZE_EXPAND_FILL
	sc.add_child(g)
	var fill := func(w: String):
		for q in g.get_children():
			q.queue_free()
		var n := 0
		for k in (ks if w == "" else mine + rest):
			if n < 400 and (w == "" or _es(str(l[k])).containsn(w) or str(l[k]).containsn(w)):
				n += 1
				g.add_child(UI.button(_es(str(l[k])), func(): _text(str(k))))
	f.text_changed.connect(fill)
	fill.call("")
	f.grab_focus.call_deferred()

func _amount(t: String, lo: int, hi: int, cancel: bool) -> void:
	var v := _open(t, 460)
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = mini(hi, 9999)
	s.value = lo
	s.custom_minimum_size.y = 46
	v.add_child(s)
	_row(v, [["Aceptar", func():
		var n := int(s.value)
		_done()
		m.number(n), true]] + ([["Cancelar", func(): _uuid(null)]] if cancel else []))

func _split(t: String, d: Dictionary) -> void:
	var v := _open(t)
	var l: Array = d.get("messages", [])
	var sp: Array = []
	var total := UI.label("", 18, UI.SOFT)
	var sum := func(): return sp.reduce(func(a, s): return a + int(s.value), 0)
	var show := func(): total.text = Lang.x("Repartido: %d de %d") % [sum.call(), int(d.get("max", 0))]
	for q in l:
		var h := HBoxContainer.new()
		var lb := UI.label(_es(_flat(str(q.get("message", "")))), 18)
		lb.size_flags_horizontal = SIZE_EXPAND_FILL
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h.add_child(lb)
		var s := SpinBox.new()
		s.min_value = int(q.get("min", 0))
		s.max_value = int(q.get("max", 0))
		s.value = int(q.get("defaultValue", 0))
		s.value_changed.connect(func(_x): show.call())
		h.add_child(s)
		sp.append(s)
		v.add_child(h)
	v.add_child(total)
	show.call()
	_row(v, [["Aceptar", func():
		var n: int = sum.call()
		if n < int(d.get("min", 0)) or n > int(d.get("max", 0)):
			_toast("Tiene que sumar entre %d y %d" % [int(d.get("min", 0)), int(d.get("max", 0))])
			return
		_text(" ".join(sp.map(func(s): return str(int(s.value))))), true]])

func _piles(t: String, d: Dictionary) -> void:
	var v := _open(t, 900)
	for i in 2:
		var c: Dictionary = d.get("cardsView%d" % (i + 1)) if d.get("cardsView%d" % (i + 1)) is Dictionary else {}
		var h := HFlowContainer.new()
		for x in c.values():
			h.add_child(_tile(x, 110, true, func(): _yes(i == 0)))
		v.add_child(h)
		v.add_child(UI.button("Montón %d" % (i + 1), func(): _yes(i == 0)))

func _finish(k: String, d) -> void:
	if over:
		return
	if d is Dictionary and d.get("gameView") is Dictionary:
		_see(d.gameView)
	if k == "GAME_OVER" and d is Dictionary:
		last_logs.append(_flat(str(d.get("message", ""))))
		return
	over = true
	Saves.drop(m.table_id)
	_done()
	var v := _open(_es(_flat(str(d.get("gameInfo", "La partida ha terminado")) if d is Dictionary else "La partida ha terminado")), 560)
	_row(v, [["Salir", func(): leave.emit(), true], ["Ver la mesa", func(): _done()]])

# ---------------------------------------------------------------- dibujo

## Los rivales de izquierda a derecha, como se ven, y al final yo.
func seats() -> Array:
	var ord: Array = view.get("players", []).map(func(p): return p.playerId)
	ord.reverse()
	var at := ord.find(Game.pid)
	return ord.slice(at + 1) + ord.slice(0, at + 1)

func _place() -> void:
	if boards.is_empty() or size.x < 200 or not boards.has(Game.pid):
		return
	var w := size.x - SIDE
	var h := size.y
	# en orden de turno, empezando por el siguiente a mí
	var ord: Array = view.players.map(func(p): return p.playerId)
	ord.reverse()
	var at := ord.find(Game.pid)
	var foes: Array = ord.slice(at + 1) + ord.slice(0, at)
	var top := h * (0.36 if foes.size() < 4 else 0.42)
	for i in foes.size():
		var b: BoardView = boards[foes[i]]
		b.position = Vector2(8 + i * (w - 8) / foes.size(), 8)
		b.size = Vector2((w - 8) / foes.size() - 6, top - 12)
	_top = top
	phases.position = Vector2(12, top + 8)
	menu_b.position = Vector2(w - menu_b.size.x - 14, top + 6)
	var mb: BoardView = boards[Game.pid]
	mb.position = Vector2(8, top + 54)
	mb.size = Vector2(w - 14, h - top - 54 - 150)
	log_box.position = Vector2(w + 12, h * 0.52)
	log_box.size = Vector2(SIDE - 24, h * 0.48 - 60)
	chat.position = Vector2(w + 12, h - 50)
	chat.size = Vector2(SIDE - 24, 40)
	head.position = Vector2(w + 12, h * 0.52 - 30)
	pool.position = Vector2(12, h - 146)
	pool.size = Vector2(150, 140)
	sort_b.position = Vector2(w - sort_b.size.x - 14, h - sort_b.size.y - 8)
	back_b.position = Vector2(w - back_b.size.x - 14, sort_b.position.y - back_b.size.y - 8)
	stack_box.position = Vector2(w - 250, top + 62)
	if bar.visible:
		_place_bar()
	_draw_all()

func _mark(c: Dictionary) -> void:
	c.erase("can")
	if picked.has(c.u):
		c["can"] = 2
	elif can.has(c.u):
		c["can"] = 1

func _draw_all() -> void:
	for p in boards:
		for z in ["bf", "cmd", "hand"]:
			for c in Game.state(p).get("zones", {}).get(z, []):
				_mark(c)
		boards[p].sync()
	head.text = Lang.x("Turno %d: %s") % [_now_round(), Lang.x("te toca") if view.get("activePlayerId", "") == Game.pid else Game.pname(str(view.get("activePlayerId", "")))]
	for c in phases.get_children():
		phases.remove_child(c)
		c.queue_free()
	for q in STEPS:
		var on: bool = step == q[0] or q[0] == "COMBAT" and str(view.get("phase", "")) == "COMBAT" or q[0] == "END_TURN" and step == "CLEANUP"
		var l := UI.label(q[1], 16, UI.on_accent() if on else UI.SOFT)
		var b := PanelContainer.new()
		b.add_theme_stylebox_override("panel", UI.accent(10) if on else UI.box(Color.TRANSPARENT, 4, 10))
		b.add_child(l)
		phases.add_child(b)
	pool.queue_redraw()
	_stack()
	var l: Array = Game.me.zones.hand
	while hand.size() < l.size():
		var v := CardView.new()
		v.table = self
		add_child(v)
		v.mouse_entered.connect(func(): v.lift(true))
		v.mouse_exited.connect(func(): v.lift(false))
		hand.append(v)
	var ch := 142.0
	var cw := ch / CardView.RATIO
	var w := size.x - SIDE
	var stp := minf(cw + 6, (w - cw - 300) / maxf(1, l.size() - 1))
	for i in hand.size():
		hand[i].visible = i < l.size()
		if i < l.size():
			hand[i].setup(l[i], Game.pid, "hand")
			hand[i].place(Vector2(172 + (w - 172 - stp * (l.size() - 1) - cw) / 2.0 + i * stp, size.y - 6 - ch), Vector2(cw, ch), 0, false)

const LONG := {"W": "WHITE", "U": "BLUE", "B": "BLACK", "R": "RED", "G": "GREEN", "C": "COLORLESS"}

## Maná flotante por colores y, debajo, cuánto podrías sacar con lo que tienes sin girar.
func _paint_pool() -> void:
	pool.draw_style_box(UI.box(Color(UI.PANEL, 0.9), 6, 0, 1, UI.LINE), Rect2(Vector2.ZERO, pool.size))
	var have: Dictionary = Game.me.get("pool", {})
	var i := 0
	for x in LONG:
		var at := Vector2(24 + (i % 2) * 70, 22 + (i / 2) * 32)
		var n := int(have.get(x, 0))
		UI.pip(pool, at, 11, x)
		pool.draw_string(UI.bold, at + Vector2(20, 7), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UI.LIGHT if n > 0 else UI.SOFT)
		i += 1
	pool.draw_string(UI.body, Vector2(8, 128), Lang.x("Sin girar: %d") % _spare(), HORIZONTAL_ALIGNMENT_LEFT, pool.size.x - 12, 15, UI.SOFT)

func _spare() -> int:
	var o := 0
	for p in view.get("players", []):
		if p.playerId != Game.pid:
			continue
		for c in p.battlefield.values():
			if c.get("tapped", false) or c.get("summoningSickness", false) and c.get("cardTypes", []).has("CREATURE"):
				continue
			var best := 0
			for r in c.get("rules", []):
				var q := Combat.rx("\\{T\\}[^:]*: Add (.+)").search(_flat(str(r)))
				if q and not _flat(str(r)).begins_with("{1}") and not _flat(str(r)).begins_with("{2}"):
					best = maxi(best, maxi(1, Combat.rx("(?<!or )(?<!, )\\{[WUBRGC]\\}").search_all(q.get_string(1).get_slice(".", 0)).size()))
			if best == 0 and c.get("subTypes", []).any(func(x): return BASICS.has(str(x))):
				best = 1
			o += best
	return o

func _click_pool(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and ask.get("k", "").begins_with("GAME_PLAY"):
		var k := int((e.position.y - 6) / 32) * 2 + (1 if e.position.x > 75 else 0)
		if k >= 0 and k < 6 and int(Game.me.get("pool", {}).get(LONG.keys()[k], 0)) > 0:
			_done()
			m.mana(Game.pid, LONG[LONG.keys()[k]])

const AIM := Color("ff8a5c")
var lines: Array = []        # flechas de la pila: [caja, a qué apunta]
var arrows := Control.new()

func _named(p: String) -> String:
	return Lang.x("Tú") if p == Game.pid else (Game.pname(p) if boards.has(p) else "")

## «Valakut, de Greta», «ti», o el nombre de un jugador.
func _target_name(u) -> String:
	if boards.has(u):
		return Lang.x("a ti") if u == Game.pid else Game.pname(u)
	for p in view.get("players", []):
		for z in ["battlefield", "graveyard", "exile"]:
			if p.get(z, {}).has(u):
				var nm := str(p[z][u].get("name", ""))
				return (Lang.x("%s, tuya") % nm) if p.playerId == Game.pid else (Lang.x("%s, de %s") % [nm, Game.pname(p.playerId)])
	if view.get("stack", {}).has(u):
		var q: Dictionary = view.stack[u]
		return str((q.sourceCard if q.get("sourceCard") is Dictionary else q).get("name", ""))
	return "?"

## Una flecha de cada hechizo a su objetivo, y el objetivo con borde.
func _paint_arrows() -> void:
	for q in lines:
		if not is_instance_valid(q[0]) or not q[0].is_inside_tree():
			continue
		var from: Vector2 = q[0].global_position + Vector2(0, q[0].size.y * 0.5)
		var to := Vector2.INF
		for p in boards:
			if boards[p].cards.has(q[1]):
				var v: CardView = boards[p].cards[q[1]]
				to = v.get_global_transform() * (v.size / 2)
				var box := Rect2(to - (Vector2(v.size.y, v.size.x) if v.data.get("t", false) else v.size) / 2, Vector2(v.size.y, v.size.x) if v.data.get("t", false) else v.size)
				arrows.draw_rect(box.grow(3), AIM, false, 4)
			elif p == q[1]:
				to = boards[p].global_position + boards[p].life_at()
				arrows.draw_arc(to, 38, 0, TAU, 40, AIM, 5, true)
		if to == Vector2.INF:
			for h in stack_box.get_children():
				if str(h.get_meta("u", "")) == q[1]:
					to = h.global_position + Vector2(0, h.size.y * 0.3)
		if to == Vector2.INF:
			continue
		var mid := (from + to) / 2 + Vector2(0, -40)
		var pts := PackedVector2Array()
		for i in 25:
			var k := i / 24.0
			pts.append(from.lerp(mid, k).lerp(mid.lerp(to, k), k))
		arrows.draw_polyline(pts, Color(0, 0, 0, 0.5), 9, true)
		arrows.draw_polyline(pts, AIM, 5, true)
		var dir := (pts[24] - pts[21]).normalized()
		arrows.draw_colored_polygon(PackedVector2Array([to + dir * 4, to - dir * 20 + dir.orthogonal() * 11, to - dir * 20 - dir.orthogonal() * 11]), AIM)

func _stack() -> void:
	lines.clear()
	# las cartas se mueven un momento: se vuelve a pintar cuando ya están en su sitio
	for t in [0.02, 0.25]:
		get_tree().create_timer(t).timeout.connect(arrows.queue_redraw)
	for c in stack_box.get_children():
		stack_box.remove_child(c)
		c.queue_free()
	var st: Array = view.get("stack", {}).values()
	st.reverse()
	for c in st.slice(0, 5):
		var src: Dictionary = c.get("sourceCard") if c.get("sourceCard") is Dictionary else c
		var h := PanelContainer.new()
		h.add_theme_stylebox_override("panel", UI.panel(8))
		var r := HBoxContainer.new()
		h.add_child(r)
		r.add_child(_tile(src, 62, true, func():
			if can.has(c.id):
				_uuid(c.id)))
		var t := UI.label("%s\n%s" % [str(src.get("name", "")), "" if src == c else " ".join(c.get("rules", []).map(func(x): return _flat(str(x)))).left(110)], 13)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size.x = 160
		var col := VBoxContainer.new()
		col.add_child(t)
		r.add_child(col)
		var who := _named(str(c.get("controllerId", src.get("controllerId", ""))))
		if who != "":
			t.text = "%s: %s" % [who, t.text]
		var to: Array = c.get("targets") if c.get("targets") is Array else []
		if to.size() > 0:
			var a := UI.label("→ " + ", ".join(to.map(_target_name)), 15, AIM, UI.bold)
			a.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			a.custom_minimum_size.x = 160
			a.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			col.add_child(a)
			for u in to:
				lines.append([h, str(u)])
		h.set_meta("u", str(c.get("id", "")))
		if can.has(c.id):
			h.modulate = Color(1.25, 1.2, .8)
		stack_box.add_child(h)

# ---------------------------------------------------------------- lo que piden las cartas y los tapetes

func preview(d: Dictionary, _a = null, _b = null) -> void:
	if str(d.get("s", "")) == "" and not d.has("x"):
		return
	big.visible = true
	big.setup(d, Game.pid, "preview")
	var h := minf(size.y * 0.52 - 44, (SIDE - 24) * CardView.RATIO)
	big.place(Vector2(size.x - SIDE + 12, 8), Vector2(h / CardView.RATIO, h), 0, false)

func card_click(v = null, _b = null, _c = null) -> void:
	if not v is CardView:
		return
	if can.has(v.data.get("u", "")):
		_paying = _due_cost[0][0] if ask.get("k", "") == "GAME_PLAY_MANA" and _due_cost.size() == 2 and _due_cost[0].size() == 1 else []
		_uuid(v.data.u)
	else:
		preview(v.data)

func start_drag(v, _p = Vector2.ZERO):
	if v.owner_pid == Game.pid and not watching and (v.zone in ["hand", "bf", "gy", "ex"] or v.zone == "cmd" and can.has(v.data.u)):
		var g := CardView.new()
		g.setup(v.data, Game.pid, "hand")
		g.modulate.a = 0.85
		g.place(-v.size / 2, v.size, 0, false)
		set_drag_preview(g)
		return {"uids": [v.data.u], "zone": v.zone}
	return null

func _can_drop_data(_p: Vector2, d) -> bool: return d is Dictionary and d.has("uids")
func _drop_data(p: Vector2, d) -> void:
	if p.y > size.y - 160 and d.get("zone", "") != "hand":
		by_hand.order({"op": "mover", "ids": d.uids, "zona": "mano"})
	else:
		_drop(d)

## Soltarla en un montón es moverla a mano.
func drop_on_pile(zone: String, d: Dictionary) -> void:
	if d.get("zone", "") == zone:
		return
	if zone == "lib":
		UI.menu(self, [["Arriba de la biblioteca", func(): by_hand.order({"op": "mover", "ids": d.uids, "zona": "arriba"})], ["Al fondo de la biblioteca", func(): by_hand.order({"op": "mover", "ids": d.uids, "zona": "fondo"})]], get_global_mouse_position())
	else:
		by_hand.order({"op": "mover", "ids": d.uids, "zona": XMano.HERE[zone]})

func _drop(d: Dictionary) -> void:
	if d.get("zone", "") != "bf" and can.has(d.uids[0]):
		_uuid(d.uids[0])
	elif d.get("zone", "") in ["gy", "ex"]:
		by_hand.order({"op": "mover", "ids": d.uids, "zona": "mesa"})
func can_drop_card(_v, d, _p = null) -> bool: return d is Dictionary and d.has("uids")
func drop_on_card(v, d, p = null) -> void:
	if d.get("zone", "") == "hand" and v.zone == "hand":
		if v.data.u != d.uids[0]:
			_hand_to(d.uids[0], v.data.u)
	elif v.zone == "hand":
		by_hand.order({"op": "mover", "ids": d.uids, "zona": "mano"})
	elif d.get("zone", "") == "bf" and v.owner_pid == Game.pid and v.zone == "bf":
		var b: BoardView = boards[Game.pid]
		b.drop_at(b.get_global_transform().affine_inverse() * (v.get_global_transform() * (p if p is Vector2 else v.size / 2)), d)
	else:
		_drop(d)
func drop_on_player(_p, d) -> void: _drop(d)
func card_double(_a = null, _b = null) -> void: pass
func card_menu(v = null, _b = null) -> void:
	if v is CardView:
		preview(v.data)
		by_hand.card_menu(v.data, v.zone)
func pile_menu(p) -> void:
	if p.zone == "lib":
		by_hand.player_menu(p.pid)
	elif p.zone == "cmd":
		var l: Array = Game.state(p.pid).zones.cmd
		if l.size() > 0:
			by_hand.card_menu(l[mini(maxi(0, p.slot), l.size() - 1)], "cmd")
	else:
		browse(p.pid, p.zone)
func player_menu(p) -> void: by_hand.player_menu(p)
func focus_on(p) -> void:
	if can.has(p):
		_uuid(p)
func commander_dialog() -> void: pass
func select(_l) -> void: pass
func bill(_u) -> bool: return false
func paid() -> void: pass
func play(u, _e = true) -> bool:
	_drop({"uids": u})
	return false

func browse(p: String, zone: String, _n := 0, _x := false) -> void:
	var l: Array = Game.state(p).get("zones", {}).get(zone, [])
	if zone == "lib" or l.is_empty():
		return
	if zone == "cmd":
		var ok: Array = l.filter(func(c): return can.has(c.u))
		# con dos comandantes, el que se ha pulsado
		var both: Array = Game.state(p).get("cmds", [])
		if both.size() > 1 and _n < both.size():
			ok = ok.filter(func(c): return c.u == both[_n].u)
		if ok.size() == 1:
			_uuid(ok[0].u)
			return
	var v := UI.dialog(self, "%s: %s" % [Pile.NAMES[zone], Game.pname(p)], 860)
	var g := HFlowContainer.new()
	g.custom_minimum_size = Vector2(860, 200)
	v.add_child(g)
	for c in l:
		var b := Button.new()
		b.flat = true
		b.custom_minimum_size = Vector2(134, 134 * CardView.RATIO)
		var cv := CardView.new()
		cv.mouse_filter = MOUSE_FILTER_IGNORE
		b.add_child(cv)
		_mark(c)
		cv.setup(c, p, "gy")
		cv.place(Vector2.ZERO, b.custom_minimum_size, 0, false)
		b.mouse_entered.connect(func(): preview(c))
		b.gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
				by_hand.card_menu(c, zone))
		b.pressed.connect(func():
			if can.has(c.u):
				UI.close(v)
				_uuid(c.u))
		g.add_child(b)

func _unhandled_key_input(e: InputEvent) -> void:
	if e.pressed and not e.echo and e.keycode == KEY_Z and e.ctrl_pressed and not chat.has_focus():
		go_back()
		return
	if e.pressed and not e.echo and e.keycode == KEY_SPACE and bar.visible and btns.get_child_count() > 0 and not chat.has_focus():
		var b = btns.get_child(0)
		if b is Button:
			b.pressed.emit()

# ---------------------------------------------------------------- informes

var _told := 0
## Deja un informe en el ordenador de quien lleva la sala, con lo que estaba pasando.
func _note(t: String) -> void:
	_told += 1
	if _told > 12:
		return
	var now := {"turno": view.get("turn"), "paso": step, "pregunta": ask.get("k", ""), "texto": msg.text, "vidas": view.get("players", []).map(func(p): return [p.name, p.life, p.battlefield.size(), p.get("handCount", 0)])}
	var all := "%s\n\n%s\n\nÚltimo:\n%s" % [t, JSON.stringify(now), "\n".join(last_logs.slice(-60))]
	Motor.note(all)
	if m.cable:
		Net.send({"k": "me", "a": "inf", "to": m.cable.to, "v": Boot.VERSION, "t": all.left(30000)})

func _complain() -> void:
	var v := UI.dialog(self, "Contar un fallo", 560)
	var l := UI.label("Escribe qué ha pasado. Se guarda con lo que hay en la mesa, y si juegas en la sala de otro, le llega a él.", 17, UI.SOFT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	var e := TextEdit.new()
	e.custom_minimum_size = Vector2(540, 120)
	e.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	v.add_child(e)
	_row(v, [["Guardar", func():
		if e.text.strip_edges() != "":
			_told = 0
			_note("LO CUENTA %s: %s" % [Game.profile.name, e.text.strip_edges()])
			_toast("Guardado. Gracias.")
		UI.close(v), true], ["Cancelar", func(): UI.close(v)]])
	e.grab_focus()

var _cutting := false
func _cut() -> void:
	if over or _cutting:
		return
	_cutting = true
	_note("Se ha cortado la conexión con el motor")
	var v := UI.dialog(self, "Se ha cortado la conexión", 480)
	var l := UI.label("El motor no contesta. Si es un corte de internet puedes esperar: la partida sigue en cuanto vuelva." if m.cable else "El motor de reglas se ha parado. He guardado un informe.", 18)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	_row(v, [["Salir", func(): leave.emit(), true], ["Esperar", func():
		_cutting = false
		UI.close(v)]])

# ---------------------------------------------------------------- frases del motor en español

const ES := [["^Play instants and activated abilities$", "Puedes jugar instantáneos y habilidades"], ["^Play spells and abilities$", "Juega cartas y habilidades"], ["^Select a card to discard$", "Elige qué descartas"],
	["^Select attackers$", "Elige con quién atacas"], ["^Select blockers$", "Elige con quién bloqueas"], ["^Waiting for (.+)$", "Esperando a $1"], ["^Pay (\\{.+\\})(?! *\\?)(.*)$", "Paga $1 $2"], ["^Yes$", "Sí"], ["^Done$", "Hecho"], ["^Cancel$", "Cancelar"], ["^Keep$", "Me la quedo"],
	["^Select (?:a )?starting player$", "Elige quién empieza"], ["^Select a player, planeswalker, or battle.*$", "¿A quién atacas?"], ["^Select (?:a )?target (.+)$", "Elige objetivo: $1"], ["^Select (.+)$", "Elige: $1"], ["^Choose a color$", "Elige un color"], ["^Choose (?:a )?creature type$", "Elige un tipo de criatura"], ["^Pick up to (.+)$", "Elige hasta $1"],
	["^You can only make this choice once per object\\. Move (.+?) to the command zone.*$", "¿Mandas $1 a la zona de mando?"], ["^Move to command$", "A la zona de mando"], ["^Leave in current zone.*$", "Dejarla donde está"],
	["^You still have mana in your mana pool.*$", "Te queda maná sin gastar y se va a perder. ¿Sigues?"], ["^[Pp]ay (\\d+) life\\? \\(otherwise (.+?) (?:will be|enters) tapped\\)$", "¿Pagas $1 vidas? Si no, $2 entra girada"], ["^Pay (.+?)\\?$", "¿Pagas $1?"], ["^Use (.+?)\\?$", "¿Usas $1?"], ["^Draw a card\\?$", "¿Robas una carta?"], ["^No$", "No"],
	["^Choose a player, planeswalker, or battle to attack.*$", "¿A quién atacas?"], ["^Select a player, planeswalker, or battle to attack.*$", "¿A quién atacas?"], ["^Choose spell or ability to (?:play|activate|cast) (.+)$", "¿Qué haces con $1?"], ["^You may (.+)$", "Puedes: $1"],
	["^Choose (.+)$", "Elige: $1"], ["^White$", "Blanco"], ["^Blue$", "Azul"], ["^Black$", "Negro"], ["^Red$", "Rojo"], ["^Green$", "Verde"], ["^Colorless$", "Incoloro"], ["^Move (.+) to command zone\\?.*$", "¿Mandas $1 a la zona de mando?"], ["^You won the game.*$", "¡Has ganado la partida!"], ["^You lost the game.*$", "Has perdido la partida"]]

static func _es(t: String) -> String:
	if Lang.now != "es":
		return t
	for q in ES:
		var r := Combat.rx(q[0]).search(t)
		if r:
			if q[1].contains(": $1"):
				return q[1].replace("$1", XEs.what(r.get_string(1)))
			return Combat.rx(q[0]).sub(t, q[1])
	return t
