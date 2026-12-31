extends Node
## Estado de la partida. Cada jugador es dueño de lo suyo (mazo, mano, mesa) y
## envía a los demás solo lo que deben ver. La mano y la biblioteca no salen nunca
## del ordenador de su dueño, salvo que las enseñe.

signal changed(pid: String)
signal table_changed
signal logged(line: Dictionary)
signal notice(text: String)
signal my_turn
signal entering(uid: String, how: Dictionary)   # entra girada, salvo que se haga algo
signal arrow(data: Dictionary)
signal commander_gone(uid: String, zone: String)   # se ha ido de la mesa o ha caído en cementerio o exilio
signal quizzed(from: String, e: Dictionary)   # otro me pregunta si pago, si giro...
signal attack_closing(then: Callable)   # se sale del combate sin haber dicho que ya están todos
signal starved(uid: String)   # planeswalker sin lealtad
signal revealed(data: Dictionary)
signal glow(from: String, uid: String)
signal deck_offered(from: String, deck: Dictionary)
signal game_started
signal asked(from: String, e: Dictionary)

const PHASES := ["Enderezar", "Mantenimiento", "Robar", "Principal 1", "Combate", "Principal 2", "Final"]
const ZONES := {"lib": "la biblioteca", "hand": "la mano", "bf": "el campo de batalla", "gy": "el cementerio", "ex": "el exilio", "cmd": "la zona de mando"}

var pid := ""
var profile := {"name": "", "cards": "es", "lang": "", "volume": true}
var me := {}
var others := {}          # pid -> estado público
var last_seen := {}       # pid -> segundos
var table := {}
var log_lines: Array = []

var sid := ""
var ev_n := 0
var ev_log: Array = []
var rx := {}              # pid -> {sid, n, buf}
var seq := 0
var undo_stack: Array = []
var last_mv := 4          # valor de maná de lo último que lanzaste
var uid_n := 0

var _send := false
var _send_at := 0.0
var _save := false
var _hb := 0.0
var _last_turn := ""
var _late := {}
var _asked := {}

func _ready() -> void:
	W = Watch
	randomize()
	DirAccess.make_dir_recursive_absolute("user://cuentas")
	defaults = profile.duplicate(true)
	# lo que había antes de las cuentas pasa a ser la primera
	if FileAccess.file_exists("user://perfil.json"):
		var id := new_id()
		var to := "user://cuentas/%s/" % id
		DirAccess.make_dir_recursive_absolute(to)
		for d in ["mazos", "salas"]:
			if DirAccess.dir_exists_absolute("user://" + d):
				DirAccess.rename_absolute("user://" + d, to + d)
		DirAccess.rename_absolute("user://perfil.json", to + "perfil.json")
		_set_last(id)
	var last := FileAccess.get_file_as_string("user://cuenta.txt") if FileAccess.file_exists("user://cuenta.txt") else ""
	var all := accounts()
	if all.any(func(x): return x.id == last):
		open_account(last)
	elif all.size() > 0:
		open_account(all[0].id)
	else:
		pid = "p0"
	Net.message.connect(_on_msg)
	Cards.cards_failed.connect(func(ids):
		if _room() != "":
			_tx({"k": "cq", "ids": ids}))
	_blank()

var defaults := {}
var account := ""

func new_id() -> String:
	return Crypto.new().generate_random_bytes(5).hex_encode()

func _set_last(id: String) -> void:
	FileAccess.open("user://cuenta.txt", FileAccess.WRITE).store_string(id)

## Personas que juegan en este ordenador.
func accounts() -> Array:
	var o: Array = []
	for d in DirAccess.get_directories_at("user://cuentas"):
		var j = _read("user://cuentas/%s/perfil.json" % d)
		if j is Dictionary:
			o.append({"id": d, "name": j.get("name", ""), "art": j.get("art", ""), "decks": DirAccess.get_files_at("user://cuentas/%s/mazos" % d).size()})
	o.sort_custom(func(a, b): return a.name.naturalnocasecmp_to(b.name) < 0)
	return o

func open_account(id: String) -> void:
	account = id
	Cards.base = "user://cuentas/%s/" % id
	for d in ["mazos", "salas"]:
		DirAccess.make_dir_recursive_absolute(Cards.base + d)
	profile = defaults.duplicate(true)
	var j = _read(Cards.base + "perfil.json")
	if j is Dictionary:
		profile.merge(j, true)
	if profile.has("es"):
		profile["cards"] = "es" if profile.es else "en"
		profile.erase("es")
	if not profile.has("pid"):
		profile["pid"] = "p" + new_id()
		save_profile()
	pid = profile.pid
	_set_last(id)
	_blank()

func create_account(n: String) -> void:
	var id := new_id()
	open_account(id)
	profile.name = n
	save_profile()
	_blank()

func delete_account(id: String) -> void:
	var p := "user://cuentas/%s" % id
	for d in ["mazos", "salas", ""]:
		var q := p.path_join(d) if d != "" else p
		for f in DirAccess.get_files_at(q):
			DirAccess.remove_absolute(q.path_join(f))
		DirAccess.remove_absolute(q)
	if account == id:
		account = ""

func _read(p: String):
	if FileAccess.file_exists(p):
		return JSON.parse_string(FileAccess.get_file_as_string(p))
	return null

func save_profile() -> void:
	if account == "":
		return
	var f := FileAccess.open(Cards.base + "perfil.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(profile))

# La IA usa este mismo código con otra salida de mensajes y sin vigilante de triggers.
var W: Object
func _tx(m: Dictionary) -> void:
	Net.send(m)
func _room() -> String:
	return Net.room
func _up() -> int:
	return Net.online()

func now() -> float:
	return Time.get_ticks_msec() / 1000.0

func _blank() -> void:
	_ld = 0
	me = {"pid": pid, "name": profile.name, "mode": "ayudas", "ready": false, "deck": "", "ci": [], "art": "",
		"gid": "", "life": 40, "poison": 0, "energy": 0, "exp": 0, "monarch": false, "dead": false, "cd": {}, "tax": {}, "show": false,
		"mat": profile.get("mat", ""), "back": profile.get("back", ""),
		"zones": {"lib": [], "hand": [], "bf": [], "gy": [], "ex": [], "cmd": []}}
	table = {"v": 0, "by": "", "host": "", "on": false, "gid": "", "order": [], "active": "", "phase": 0, "turn": 0}
	others = {}
	last_seen = {}
	log_lines = []
	rx = {}
	ev_n = 0
	ev_log = []
	undo_stack = []
	_last_turn = ""
	_asked = {}
	_late = {}
	sid = Crypto.new().generate_random_bytes(4).hex_encode()

## Elige tapete o reverso y lo guarda en el perfil. what: "mat" o "back".
func set_look(what: String, url: String) -> void:
	profile[what] = url
	var l: Array = profile.get(what + "s", [])
	if url != "" and not l.has(url):
		l.push_front(url)
	profile[what + "s"] = l
	save_profile()
	me[what] = url
	if _room() != "":
		_commit()
	changed.emit(pid)

func forget_look(what: String, url: String) -> void:
	profile[what + "s"] = profile.get(what + "s", []).filter(func(u): return u != url)
	save_profile()
	if profile.get(what, "") == url:
		set_look(what, "")

# ---------------------------------------------------------------- salas

func create_room() -> void:
	var code := Net.new_code()
	_blank()
	table.v = 1
	table.by = pid
	table.host = pid
	Net.join(code, pid)
	W.reset()
	_commit()

## Mesa sin internet, contra la IA.
func solo(rivals: Array, bracket: int) -> void:
	_blank()
	table.v = 1
	table.by = pid
	table.host = pid
	table["bracket"] = bracket
	Net.start_local(pid)
	W.reset()
	for r in rivals:
		var b: Node = load("res://src/bot.gd").new()
		b.setup(r, bracket)
		Net.add_peer(b)
	_commit()

## Un bot más en una sala con amigos. Lo mueve el ordenador de quien lo añade.
func add_bot(r: Dictionary, bracket: int) -> void:
	var b: Node = load("res://src/bot.gd").new()
	b.setup(r, bracket)
	Net.add_peer(b)
	b.table = table.duplicate(true)
	b._commit()

func drop_bot(p: String) -> void:
	if Net.peers.has(p):
		Net.from_peer(p, {"k": "bye"})
		Net.peers[p].queue_free()
		Net.peers.erase(p)
	others.erase(p)
	last_seen.erase(p)
	table_changed.emit()

func is_bot(p: String) -> bool:
	return Net.peers.has(p) or others.get(p, {}).get("ai", false)

## Le pide algo a otro jugador (a la IA, que obedece sola).
func tell(to: String, d: Dictionary, kind := "do") -> void:
	event({"t": kind, "to": to}.merged(d))

## Respuestas de los demás a lo que les he preguntado.
var answers := {}

## Le pregunta algo a otro y espera. null si no contesta.
func ask_other(to: String, what: String, more: Dictionary) -> Variant:
	var id := new_id()
	event({"t": "quiz", "to": to, "id": id, "what": what}.merged(more))
	var until := Time.get_ticks_msec() + (6000 if is_bot(to) else 60000)
	while not answers.has(id) and Time.get_ticks_msec() < until and is_inside_tree():
		await get_tree().process_frame
	if not answers.has(id):
		return null
	var v: bool = answers[id]
	answers.erase(id)
	return v

## Cumple lo que pide una carta de otro.
func obey(e: Dictionary) -> void:
	var mine := func(l: Array): return l.filter(func(u): return not find(u).is_empty() and find(u)[0] == "bf")
	match str(e.get("act", "")):
		"gy", "ex", "hand", "lib":
			var l: Array = mine.call(e.u)
			if e.act == "gy" and self == Game:
				l = Extra.spared(l)
			if l.size() > 0:
				move(l, e.act)
		"counter":
			# algo mío de la pila queda contrarrestado
			for s in me.get("stack", []).filter(func(k): return k.id == str(e.get("id", ""))):
				countered[s.id] = true
				unstack(s.id)
				var l: Array = mine.call([s.u])
				if s.kind == "" and l.size() > 0:
					move(l, "gy", {"quiet": true})
				say("ve contrarrestada %s." % tag(s))
		"mktoken":
			add_token("", str(e.x.get("n", "Ficha")).left(30), clampi(int(e.n), 1, 20), e.x)
		"phase":
			phase_out(mine.call(e.u))
		"flag":
			var key := _turn_key()
			var f := str(e.f)
			if f in ["ub", "nb"]:
				edit(mine.call(e.u), func(c): c[f] = key, "este turno %s no puede " + ("bloquear." if f == "nb" else "ser bloqueada."))
		"warp":
			var l: Array = mine.call(e.u)
			if l.size() > 0:
				move(l, "lib")
				shuffle_library()
				var c: Dictionary = me.zones.lib[0] if me.zones.lib.size() > 0 else {}
				if not c.is_empty():
					say("enseña %s." % tag(c))
					if not Combat.rx("Instant|Sorcery").search(str(Cards.db.get(c.s, {}).get("type", "")).split(" // ")[0]):
						move([c.u], "bf", {"put": true})
		"gytop", "gybot":
			var u: Array = me.zones.gy.map(func(c): return c.u) if e.act == "gybot" else e.u.filter(func(x): return not find(x).is_empty() and find(x)[0] == "gy")
			if u.size() > 0:
				move(u, "lib")
				if e.act == "gybot":
					var low: Array = me.zones.lib.filter(func(c): return u.has(c.u))
					low.shuffle()
					me.zones.lib = me.zones.lib.filter(func(c): return not u.has(c.u)) + low
					_commit()
		"home":
			for c in me.zones.bf.filter(func(q): return is_creature(q) and q.o != pid):
				give(c.u, c.o)
		"newhand":
			var h: Array = me.zones.hand.map(func(c): return c.u)
			move(h, "lib" if e.get("lib", false) else "gy", {"quiet": true})
			if e.get("lib", false):
				shuffle_library()
			draw_cards(int(e.n))
		"must":
			edit(mine.call(e.u), func(c): c["ma"] = _turn_key())
		"hurt":
			for u in mine.call(e.u):
				var pw := find(u)
				if not pw.is_empty() and Watch._types(pw[2]).contains("Planeswalker") and not is_creature(pw[2]):
					var left := int(pw[2].get("c", {}).get("lealtad", 0)) - int(e.get("n", 0))
					counter([u], "lealtad", -int(e.get("n", 0)))
					if left <= 0:
						move([u], "gy")
					continue
				if self == Game and not find(u).is_empty():
					W._fire("hurt", pid, {"c": _pub(find(u)[2]), "n": int(e.get("n", 0))})
		"blocked":
			for u in mine.call(e.u):
				if self == Game and not find(u).is_empty():
					W._fire("blocked", pid, {"c": _pub(find(u)[2])})
		"rad":
			me["rad"] = maxi(0, int(me.get("rad", 0)) + int(e.n))
			_commit()
		"noatk":
			me["noatk"] = [_turn_key(), str(e.get("you", ""))]
			_commit()
		"strip":
			edit(mine.call(e.u), func(c): c["lk"] = c.get("lk", []) + e.kw)
		"nodmg":
			edit(mine.call(e.u), func(c): c["nd"] = str(e.how))
		"lend":
			var perm: bool = e.get("perm", false)
			var slot: String = ("ga" if perm else "gb") if e.get("ab", false) else ("gq" if perm else "gt")
			edit(mine.call(e.u), func(c): c[slot] = (str(c[slot]) + "\n" if c.has(slot) else "") + str(e.tx))
			if e.get("kw", []).size() > 0:
				grant(mine.call(e.u), 0, 0, e.kw, perm)
		"takeex":
			for u in e.u:
				var f := find(u)
				if not f.is_empty() and f[0] in ["ex", "gy"]:
					give(u, e.who, f[0], str(e.to))
		"aty":
			edit(mine.call(e.u), func(c):
				var slot := "atp" if e.get("perm", false) else "aty"
				if not (" " + str(c.get(slot, "")) + " ").contains(" " + str(e.ty) + " "):
					c[slot] = (str(c.get(slot, "")) + " " + str(e.ty)).strip_edges())
		"burnall":
			var dead: Array = me.zones.bf.filter(func(c): return is_creature(c) and c.u != e.but and Combat.pt(c).y <= int(e.n) and not Combat.has(c, "indestructible")).map(func(c): return c.u)
			if self == Game:
				dead = Extra.spared(dead)
			if dead.size() > 0:
				move(dead, "gy")
		"fog":
			me["fog"] = _turn_key()
			_commit()
		"lose":
			concede()
		"showtop":
			if me.zones.lib.size() > 0:
				reveal([me.zones.lib[0]], "Arriba de la biblioteca de %s" % pname(pid), str(e.who))
		"nu1":
			edit(mine.call(e.u), func(c): c["nu1"] = true, "%s no se endereza en su próximo turno.")
		"poison":
			stat("poison", int(e.n))
		"show":
			reveal(me.zones.hand, "Mano de %s" % pname(pid), str(e.who))
		"eff":
			do_eff(e)
		"livingdeath":
			var up: Array = me.zones.gy.filter(is_creature).map(func(c): return c.u)
			var down: Array = me.zones.bf.filter(is_creature).map(func(c): return c.u)
			if down.size() > 0:
				move(down, "gy", {"sac": true})
			if up.size() > 0:
				move(up, "bf", {"put": true})
		"extop":
			top_to(int(e.n), "ex")
		"blink":
			for u in mine.call(e.u):
				move([u], "ex", {"quiet": true})
				if not find(u).is_empty():
					var how := {"put": true}
					if e.get("tap", false):
						how["tapped"] = true
					if e.get("flip", false):
						how["with"] = {"f": 1}
					move([u], "bf", how)
		"exgy":
			var l: Array = e.u.filter(func(u): return not find(u).is_empty() and find(u)[0] == "gy")
			if l.size() > 0:
				move(l, "ex")
		"takegy":
			for u in e.u:
				if not find(u).is_empty() and find(u)[0] == "gy":
					give(u, e.who, "gy")
		"tap":
			var l: Array = mine.call(e.u)
			if l.size() > 0:
				edit(l, func(c): c.t = not c.t)
		"count":
			counter(mine.call(e.u), str(e.kind), int(e.n))
		"take":
			for u in mine.call(e.u):
				give(u, e.who)
		"life":
			if e.get("dmg", false) and int(e.n) < 0 and Rules.safe(self):
				say("no recibe daño.")
				return
			if int(e.n) > 0 and self == Game:
				e = e.merged({"n": Extra.gains(int(e.n))}, true)
			if int(e.n) < 0:
				e = e.merged({"n": -Extra.loses(self, -int(e.n))}, true)
			set_life(int(me.life) + int(e.n))
		"cmd":
			commander_damage(str(e.u), int(e.n))
		"draw":
			draw_cards(int(e.n))
		"mill":
			var twice := 1
			for p in players():
				if p != pid and Extra.said(p).contains("if an opponent would mill one or more cards, they mill twice that many cards instead"):
					twice *= 2
			top_to(int(e.n) * twice, "gy")
		"discard":
			for i in mini(int(e.n), me.zones.hand.size()):
				move([me.zones.hand.pick_random().u], "gy")
		"sac":
			var l: Array = me.zones.bf.filter(is_creature)
			l.sort_custom(func(a, b): return Combat.worth(a) < Combat.worth(b))
			if l.size() > 0:
				move([l[0].u], "gy", {"sac": true})
		"wipe":
			var l: Array = me.zones.bf.filter(func(c): return (is_creature(c) or e.get("all", false) and default_row(c) != 2) and (e.get("to_ex", false) or not Combat.has(c, "indestructible")))
			if l.size() > 0:
				move(l.map(func(c): return c.u), "ex" if e.get("to_ex", false) else "gy")

## Una carta de otro me manda hacer algo con mis cosas.
signal ordered(src: Dictionary, eff: String)
func do_eff(e: Dictionary) -> void:
	ordered.emit(e.get("src", {}), str(e.eff))

## Sale de fase: deja de contar hasta mi próximo enderezar, con todo lo que lleve puesto.
func phase_out(uids: Array) -> void:
	var all: Array = uids.duplicate()
	for c in me.zones.bf:
		if uids.has(c.get("a", "")) and not all.has(c.u):
			all.append(c.u)
	if all.is_empty():
		return
	mark()
	var l: Array = me.zones.bf.filter(func(c): return all.has(c.u))
	me.zones.bf = me.zones.bf.filter(func(c): return not all.has(c.u))
	me["ph"] = me.get("ph", []) + l
	_commit()
	say("%s sale de fase." % ", ".join(l.slice(0, 8).map(tag)) if l.size() < 9 else "%d permanentes salen de fase." % l.size())
	act("remove", l.size())

func phase_in() -> void:
	var l: Array = me.get("ph", [])
	if l.is_empty():
		return
	me["ph"] = []
	me.zones.bf.append_array(l)
	_commit()
	say("vuelve de fase: %s." % ", ".join(l.slice(0, 8).map(tag)))

## Esta carta pasa a ser copia de otra. Se deshace al irse de la mesa, o al acabar el turno.
func become(uid: String, src: Dictionary, turn: bool) -> void:
	var f := find(uid)
	if f.is_empty() or src.is_empty():
		return
	mark()
	var c: Dictionary = f[2]
	if not c.has("was"):
		c["was"] = {"s": c.s, "n": c.n, "f": int(c.get("f", 0))}
		if c.has("x"):
			c.was["x"] = c.x
	if turn:
		c["wt"] = _turn_key()
	c.s = src.get("s", "")
	c.n = src.get("n", "")
	c["f"] = int(src.get("f", 0))
	c.erase("x")
	if src.has("x"):
		c["x"] = src.x
	c["r"] = default_row(c)
	_loyalty(c)
	_commit()
	say("%s pasa a ser una copia." % tag(c))

func _unbecome(c: Dictionary) -> void:
	if not c.has("was"):
		return
	c.s = c.was.s
	c.n = c.was.n
	c["f"] = c.was.f
	c.erase("x")
	if c.was.has("x"):
		c["x"] = c.was.x
	c.erase("was")
	c.erase("wt")

func join_room(code: String) -> void:
	_blank()
	var j = _read(Cards.base + "salas/%s.json" % code)
	if j is Dictionary and j.has("me"):
		me = j.me
		me.name = profile.name
		me["mat"] = profile.get("mat", "")
		me["back"] = profile.get("back", "")
		table = j.table
		sid = j.sid
		ev_n = int(j.ev_n)
		ev_log = j.ev_log
		rx = j.rx
		uid_n = int(j.uid_n)
		log_lines = j.get("log", [])
		_last_turn = _turn_key()
	Net.join(code, pid)
	if j is Dictionary:
		for q in j.get("bots", []):
			var b: Node = load("res://src/bot.gd").new()
			b.unpack(q, table)
			Net.add_peer(b)
			b._commit()
	W.reset()
	_commit()

func leave_room() -> void:
	if _room() != "":
		_flush()
		for k in Net.peers.keys():
			Net.from_peer(k, {"k": "bye"})
		_tx({"k": "bye"})
		Net.leave()
	_blank()

func saved_rooms() -> Array:
	var o: Array = []
	for f in DirAccess.get_files_at(Cards.base + "salas"):
		var p := Cards.base + "salas/" + f
		if Time.get_unix_time_from_system() - FileAccess.get_modified_time(p) < 86400 * 3:
			var j = _read(p)
			if j is Dictionary and j.get("table", {}).get("on", false):
				var names: Array = j.get("names", [])
				o.append({"code": f.get_basename(), "names": names, "t": FileAccess.get_modified_time(p)})
	o.sort_custom(func(a, b): return a.t > b.t)
	return o.slice(0, 3)

func _write_save() -> void:
	if _room() == "" or Net.local:
		return
	var names: Array = []
	for p in others:
		names.append(others[p].name)
	var f := FileAccess.open(Cards.base + "salas/%s.json" % _room(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"me": me, "table": table, "sid": sid, "ev_n": ev_n, "ev_log": ev_log, "rx": rx, "uid_n": uid_n, "names": names, "log": log_lines.slice(-60), "bots": Net.peers.values().map(func(b): return b.pack())}))

func _process(_d: float) -> void:
	if _room() == "" or Motor.busy:
		return
	var t := now()
	if _send and t >= _send_at and _up() > 0:
		_flush()
	if table.on:
		_stack_tick()
	if self == Game and t - _pt > 0.5:
		_pt = t
		Purse.tick()
	if t - _hb > 2.5 and _up() > 0:
		_hb = t
		_tx({"k": "hb", "q": seq, "ver": [Boot.CODE, Boot.VERSION], "tv": [table.v, table.by], "en": ev_n, "sid": sid})
		if _save:
			_save = false
			_write_save()

func _flush() -> void:
	_send = false
	_send_at = now() + 0.15
	_tx({"k": "st", "q": seq, "s": public_state(), "tb": table, "en": ev_n, "sid": sid})

func _commit() -> void:
	Aura._frame = -1
	Extra.fresh()
	# si ya se coloca a mano, lo que entra busca sitio sin mover lo demás
	if by_hand():
		_pin()
	seq = maxi(seq + 1, int(Time.get_unix_time_from_system() * 1000))
	_send = true
	_save = true
	changed.emit(pid)

func _notification(w: int) -> void:
	if w == NOTIFICATION_WM_CLOSE_REQUEST and _room() != "" and not Motor.busy:
		_write_save()
		_flush()
		_tx({"k": "bye"})

func public_state() -> Dictionary:
	var s := me.duplicate(true)
	s["n_lib"] = me.zones.lib.size()
	s["n_hand"] = me.zones.hand.size()
	s.zones.erase("lib")
	if not me.show:
		s.zones.erase("hand")
	for z in ["bf", "ex"]:
		for c in s.zones[z]:
			if c.get("fd", false):
				c.s = ""
				c.n = ""
				c.erase("x")
	return s

func online(p: String) -> bool:
	if Replay.viewing:
		return true
	return p == pid or now() - last_seen.get(p, -99.0) < 16.0

func state(p: String) -> Dictionary:
	return me if p == pid else others.get(p, {})

func pname(p: String) -> String:
	return str(state(p).get("name", "?"))

func players() -> Array:
	var o: Array = [pid]
	for p in others:
		o.append(p)
	o.sort()
	return o

func is_host() -> bool:
	if table.host == pid:
		return true
	if online(table.host):
		return false
	for p in players():
		if online(p):
			return p == pid
	return true

func in_game() -> bool:
	return table.on and me.gid == table.gid

## Avisa a todos (y al vigilante de triggers propio) de algo que ha pasado en la mesa.
func sig(e: Dictionary) -> void:
	if e.e == "cast" and e.cards.size() > 0:
		last_mv = int(Cards.db.get(e.cards[-1].s, {}).get("cmc", 0))
	var pub := e.duplicate(true)
	for c in pub.get("cards", []):
		if c.get("fd", false):
			c.s = ""
			c.n = ""
	event({"t": "sig", "s": pub})
	if e.e == "cast":
		for c in pub.get("cards", []):
			stack_push(c)
	W.happened(pid, e)

# ---------------------------------------------------------------- la pila

var stack_at := 0.0     # desde cuándo está igual
var _stack_was := ""
var _hold_at := 0.0
var countered := {}     # lo que se ha contrarrestado

## Lo que hay sin resolver en toda la mesa, lo último al final.
func stack_all() -> Array:
	var o: Array = []
	for p in players():
		if p == pid or online(p):
			for e in state(p).get("stack", []):
				o.append(e.merged({"p": p}))
	o.sort_custom(func(a, b): return int(a.q) < int(b.q) if int(a.q) != int(b.q) else a.p < b.p)
	return o

func stack_push(c: Dictionary, kind := "") -> String:
	if not table.on:
		return ""
	var l := stack_all()
	var e := {"id": _uid(), "u": c.get("u", ""), "s": c.get("s", ""), "n": c.get("n", ""), "kind": kind, "q": (int(l[-1].q) if l.size() > 0 else 0) + 1}
	for k in ["x", "f", "fd", "im", "imf"]:
		if c.has(k):
			e[k] = c[k]
	me["stack"] = me.get("stack", []) + [e]
	me["hold"] = false
	_commit()
	return e.id

func unstack(id: String) -> void:
	me["stack"] = me.get("stack", []).filter(func(e): return e.id != id)
	_commit()

func set_hold(on: bool) -> void:
	me["hold"] = on
	if on:
		me["easy"] = false
	_hold_at = now()
	_commit()

func holding() -> Array:
	return players().filter(func(p): return state(p).get("hold", false) and (p == pid or online(p)))

## Tiempo para reaccionar. Lo que lanzas tú contra la IA solo es para verlo.
func stack_wait() -> float:
	var l := stack_all()
	if Net.local and l.size() > 0 and not is_bot(l[-1].p):
		return 1.8
	return float(table.get("wait", 15))

## "Por mí, sigue": si lo dicen todos los demás, no hace falta esperar.
func set_pass(id: String) -> void:
	me["pass"] = id
	me["hold"] = false
	_commit()

## "No respondo": acepta todo lo de los demás hasta que me toque.
func set_easy(on: bool) -> void:
	me["easy"] = on
	if on:
		me["hold"] = false
	_commit()

func _all_pass(e: Dictionary) -> bool:
	var l: Array = players().filter(func(p): return p != e.p and online(p) and not state(p).get("ai", false) and not state(p).get("dead", false))
	return l.size() > 0 and l.all(func(p): return state(p).get("easy", false) or state(p).get("pass", "") == e.id)

## Espera a que se resuelva. Falso si la han contrarrestado.
func resolved(id: String) -> bool:
	while me.get("stack", []).any(func(e): return e.id == id):
		await get_tree().process_frame
	return not countered.has(id)

func _stack_tick() -> void:
	var l := stack_all()
	if l.is_empty():
		if me.get("hold", false):
			set_hold(false)
		_stack_was = ""
		return
	var sg := ",".join(l.map(func(e): return e.id))
	if me.get("hold", false) and now() - _hold_at > 180:
		set_hold(false)
	if sg != _stack_was or holding().size() > 0:
		_stack_was = sg
		stack_at = now()
		return
	if l[-1].p == pid and (now() - stack_at > stack_wait() or now() - stack_at > 0.9 and _all_pass(l[-1])):
		unstack(l[-1].id)

## Acción propia que solo sirve para saber que un trigger ya está hecho.
func act(k: String, n := 1) -> void:
	W.happened(pid, {"e": "act", "k": k, "n": n})

func _pub(c: Dictionary) -> Dictionary:
	var k := _clean(c)
	# lo prestado también cuenta para lo que salta al morir
	for f in ["f", "fd", "a", "gt", "gp", "gq", "atp", "aty"]:
		if c.has(f):
			k[f] = c[f]
	if self == Game and c.has("u") and not find(c.u).is_empty() and find(c.u)[0] == "bf":
		var gx := Extra.quotes(c, pid)
		if gx.size() > 0:
			k["gx"] = gx
	return k

# ---------------------------------------------------------------- red

func event(e: Dictionary) -> void:
	ev_n += 1
	var m := {"k": "ev", "n": ev_n, "sid": sid, "e": e}
	ev_log.append(m.duplicate(true))
	if ev_log.size() > 250:
		ev_log.pop_front()
	_save = true
	_tx(m)

func _on_msg(from: String, m: Dictionary) -> void:
	if Motor.busy or str(m.get("k", "")) in ["mt", "me"]:
		return
	var fresh := not last_seen.has(from)
	last_seen[from] = now()
	if m.has("sid") and (not rx.has(from) or rx[from].sid != m.sid):
		var base := int(m.get("en", int(m.get("n", 1)) - 1))
		rx[from] = {"sid": m.sid, "n": base}
	match m.k:
		"cq":
			if self != Game:
				return
			var l: Array = []
			for i in m.ids.slice(0, 40):
				if Cards.db.has(i):
					l.append(Cards.db[i])
			if l.size() > 0:
				_tx({"k": "cr", "to": from, "c": l})
		"cr":
			if m.to == pid:
				for c in m.c:
					if c is Dictionary:
						Cards.add_raw(c)
		"bye":
			last_seen[from] = -99.0
			table_changed.emit()
		"rq":
			if m.to != pid:
				return
			if m.has("from"):
				for e in ev_log:
					if int(e.n) >= int(m.from):
						_tx(e.duplicate(true))
			else:
				_send = true
		"uq", "ud":
			if self == Game:
				Boot.on_msg(from, m)
		"hb":
			if self == Game and m.get("ver") is Array:
				Boot.seen(from, int(m.ver[0]), str(m.ver[1]))
			if not others.has(from) or int(m.q) > int(others[from].get("_q", 0)):
				_ask(from)
			if int(m.tv[0]) > int(table.v) or (int(m.tv[0]) == int(table.v) and m.tv[1] > table.by):
				_ask(from)
			_gap(from, int(m.en))
		"st":
			if not others.has(from) or int(m.q) > int(others[from].get("_q", 0)):
				var is_new := not others.has(from)
				var s: Dictionary = m.s
				s["_q"] = m.q
				others[from] = s
				Aura._frame = -1
				Extra.fresh()
				if is_new:
					_send = true
					table_changed.emit()
				changed.emit(from)
				_admit(from)
			_merge_table(m.tb)
			_gap(from, int(m.en))
		"ev":
			var r: Dictionary = rx[from]
			var n := int(m.n)
			if n == int(r.n) + 1:
				r.n = n
				_save = true
				_event(from, m.e)
				# los que llegaron antes de tiempo, ahora en su orden
				var wait: Dictionary = _late.get(r.sid, {})
				while wait.has(int(r.n) + 1):
					var e = wait[int(r.n) + 1]
					r.n = int(r.n) + 1
					wait.erase(int(r.n))
					_event(from, e)
			elif n > int(r.n):
				if not _late.has(r.sid):
					_late[r.sid] = {}
				if _late[r.sid].size() < 500:
					_late[r.sid][n] = m.e
				_gap(from, n)
	if fresh:
		_send = true
		table_changed.emit()

func _ask(p: String) -> void:
	if now() - _asked.get(p, -9.0) > 1.5:
		_asked[p] = now()
		_tx({"k": "rq", "to": p})

func _gap(p: String, en: int) -> void:
	var r: Dictionary = rx[p]
	if en > int(r.n) and now() - _asked.get(p + "e", -9.0) > 1.0:
		_asked[p + "e"] = now()
		_tx({"k": "rq", "to": p, "from": int(r.n) + 1})

func _merge_table(t: Dictionary) -> void:
	if int(t.v) > int(table.v) or (int(t.v) == int(table.v) and str(t.by) > str(table.by)):
		table = t
		_save = true
		_table_moved()

func set_table(d: Dictionary) -> void:
	table.merge(d, true)
	table.v = int(table.v) + 1
	table.by = pid
	_commit()
	_table_moved()

func _turn_key() -> String:
	return "%s/%d/%s" % [table.gid, int(table.turn), table.active] + ("+%d" % int(table.ext) if int(table.get("ext", 0)) > 0 else "")

func _table_moved() -> void:
	if table.on and me.ready and me.gid != table.gid:
		_deal()
	var k := _turn_key()
	if table.on and k != _last_turn:
		_last_turn = k
		if me.zones.bf.any(func(c): return c.has("tp") or c.has("tk") or c.has("bt") or c.has("gt") or c.has("aty") or c.has("lk") or c.has("nd") or c.has("gb")):
			for c in me.zones.bf:
				c.erase("tp")
				c.erase("bt")
				c.erase("gt")
				for z in ["aty", "lk", "nd", "gb"]:
					c.erase(z)
				c.erase("tk")
			_commit()
		if table.active == pid and me.gid == table.gid and int(table.turn) > 0:
			undo_stack.clear()
			if me.get("easy", false):
				me["easy"] = false
				_commit()
			my_turn.emit()
	W.table_moved()
	if self == Game:
		Purse.moved()
	table_changed.emit()

func _admit(p: String) -> void:
	if table.on and is_host() and others[p].gid == table.gid and not table.order.has(p):
		set_table({"order": table.order + [p]})

func _event(from: String, e: Dictionary) -> void:
	match e.t:
		"log", "chat":
			_add_line({"p": from, "x": e.x, "chat": e.t == "chat", "w": e.get("w", false)})
		"sig":
			var q: Dictionary = e.s
			for c in q.get("cards", []):
				if c.get("fd", false):
					c.s = ""
				else:
					Cards.get_card(c.s)
			W.happened(from, q)
		"glow":
			glow.emit(from, str(e.u))
		"deck":
			if e.d is Dictionary and e.d.get("cards") is Array and e.d.cards.size() < 300:
				deck_offered.emit(from, e.d)
		"arrow":
			arrow.emit(e)
		"ask", "do", "done":
			if e.to == pid:
				asked.emit(from, e)
		"quiz":
			if e.to == pid:
				quizzed.emit(from, e)
		"quizr":
			if e.to == pid:
				answers[str(e.id)] = bool(e.v)
		"reveal":
			if e.get("to", pid) == pid:
				e["from"] = from
				revealed.emit(e)
		"give":
			if e.to == pid and e.gid == me.gid:
				var c: Dictionary = e.card
				c.erase("a")
				c.erase("px")
				c.erase("py")
				c.erase("atk")
				undo_stack.clear()
				if str(e.get("zone", "bf")) == "hand":
					c["free"] = true
				me.zones[str(e.get("zone", "bf")) if str(e.get("zone", "bf")) in ["bf", "hand"] else "bf"].append(c)
				_commit()
		"ret":
			if e.to == pid and e.gid == me.gid:
				var c := _clean(e.card)
				var z: String = e.zone
				undo_stack.clear()
				if e.get("bottom", false) or z != "lib":
					me.zones[z].append(c)
				else:
					me.zones[z].push_front(c)
				_commit()

func _add_line(l: Dictionary) -> void:
	log_lines.append(l)
	if log_lines.size() > 400:
		log_lines.pop_front()
	logged.emit(l)

func say(text: String, chat := false) -> void:
	if not chat:
		text = text.replace(" a el ", " al ").replace(" de el ", " del ")
	event({"t": "chat" if chat else "log", "x": text})
	_add_line({"p": pid, "x": text, "chat": chat})

# ---------------------------------------------------------------- preparación

## Aviso a toda la mesa de algo que no cuadra con las reglas.
func warn(text: String) -> void:
	event({"t": "log", "x": text, "w": true})
	_add_line({"p": pid, "x": text, "chat": false, "w": true})

func _uid() -> String:
	return Crypto.new().generate_random_bytes(6).hex_encode()

var deck := {}

func set_deck(d: Dictionary) -> void:
	deck = d
	me.deck = d.name
	me["list"] = []
	var ci := {}
	me.art = ""
	for c in d.cards:
		if c.cmd:
			if me.art == "":
				me.art = c.id
			for x in Cards.db.get(c.id, {}).get("ci", []):
				ci[x] = true
	me.ci = ci.keys()
	profile["art"] = me.art
	profile["last"] = d.name
	save_profile()
	_commit()

func set_me(d: Dictionary) -> void:
	me.merge(d, true)
	_commit()
	if table.on and me.ready and me.gid != table.gid:
		_table_moved()

func start_game() -> void:
	var order: Array = []
	for p in players():
		if online(p) and state(p).get("ready", false):
			order.append(p)
	order.shuffle()
	set_table({"on": true, "gid": Crypto.new().generate_random_bytes(4).hex_encode(), "order": order, "active": order[0], "phase": 0, "turn": 1})
	say("empieza la partida. Sale %s." % pname(order[0]))

func new_game() -> void:
	set_table({"on": false, "order": [], "active": "", "turn": 0, "phase": 0})
	say("lleva la mesa de vuelta a la sala para otra partida.")

func _deal() -> void:
	if deck.is_empty():
		for d in Cards.list_decks():
			if d.name == me.deck:
				deck = d
	if deck.is_empty():
		return
	var keep := {"mode": me.mode, "deck": me.deck, "ci": me.ci, "art": me.art, "name": me.name}
	me.merge({"gid": table.gid, "life": 40, "poison": 0, "energy": 0, "exp": 0, "monarch": false, "dead": false, "cd": {}, "tax": {}, "show": false,
		"zones": {"lib": [], "hand": [], "bf": [], "gy": [], "ex": [], "cmd": []}}, true)
	me.merge(keep, true)
	me["cmds"] = []
	for k in ["pool", "owe", "ld", "unt", "cc", "stack", "hold", "pass", "easy", "xt", "xc", "ph", "dly", "safe", "fog", "cb", "speed", "spk", "dr", "gyo", "noatk", "fogme", "hxc", "rad", "ini", "dun", "fbk", "ring", "nomax", "ban", "sure", "cs"]:
		me.erase(k)
	for c in deck.cards:
		for i in int(c.q):
			var k := {"u": _uid(), "s": c.id, "n": c.n, "o": pid, "t": false}
			if c.cmd:
				k["cm"] = true
				me.zones.cmd.append(k)
				me.cmds.append({"u": k.u, "s": k.s, "n": k.n})
			else:
				me.zones.lib.append(k)
	_shuffle(me.zones.lib)
	undo_stack.clear()
	W.reset()
	for i in mini(7, me.zones.lib.size()):
		me.zones.hand.append(me.zones.lib.pop_front())
	_commit()
	game_started.emit()

func _shuffle(a: Array) -> void:
	var c := Crypto.new()
	for i in range(a.size() - 1, 0, -1):
		var j := int(c.generate_random_bytes(4).decode_u32(0) % (i + 1))
		var x = a[i]
		a[i] = a[j]
		a[j] = x

# ---------------------------------------------------------------- acciones

func mark() -> void:
	undo_stack.append([me.duplicate(true), W.snapshot()])
	if undo_stack.size() > 40:
		undo_stack.pop_front()

func undo() -> void:
	if undo_stack.is_empty():
		notice.emit("No hay nada que deshacer.")
		return
	var both: Array = undo_stack.pop_back()
	var u: Dictionary = both[0]
	for k in ["mode", "mat", "back"]:
		u[k] = me.get(k, "")
	var live: Array = me.get("stack", []).map(func(e): return e.id)
	u["stack"] = u.get("stack", []).filter(func(e): return live.has(e.id))
	me = u
	if self == Game:
		Purse.lost = 0
	W.restore(both[1])
	if self == Game:
		# en automático, lo que se deshace no se vuelve a hacer solo
		for p in W.pend:
			p["skip"] = true
	_commit()
	say("deshace su última acción.")

func find(uid: String) -> Array:
	for z in me.zones:
		for i in me.zones[z].size():
			if me.zones[z][i].u == uid:
				return [z, i, me.zones[z][i]]
	return []

## Busca una carta en la mesa de cualquiera: [pid, carta]
func find_any(uid: String) -> Array:
	for p in players():
		var s := state(p)
		for z in ["bf", "gy", "ex", "cmd"]:
			for c in s.get("zones", {}).get(z, []):
				if c.u == uid:
					return [p, c]
	return []

func tag(c: Dictionary) -> String:
	if c.get("fd", false):
		return "una carta boca abajo"
	return "[[%s|%s]]" % [c.s, Cards.display_name(c.s, c.n)]

func _clean(c: Dictionary) -> Dictionary:
	if c.has("was"):
		c = c.duplicate(true)
		_unbecome(c)
	var k := {"u": c.u, "s": c.s, "n": c.n, "o": c.o, "t": false}
	for f in ["cm", "k", "x", "im", "imf"]:
		if c.has(f):
			k[f] = c[f]
	return k

func default_row(c: Dictionary) -> int:
	if c.get("fd", false):
		return 0
	var t: String = c.x.get("type", "") if c.has("x") else str(Cards.face(c.s, int(c.get("f", 0))).get("type", ""))
	var en: String = Cards.db.get(c.s, {}).get("type", t)
	if en.contains("//"):
		en = en.split("//")[mini(int(c.get("f", 0)), 1)]
	if en.contains("Creature") or t.contains("Criatura"):
		return 0
	return 2 if en.contains("Land") else 1

func is_creature(c: Dictionary) -> bool:
	if int(c.get("f", 0)) == 1 and c.has("u") and Combat.rx("(?m)^living metal").search(Combat.text(c)):
		var lw := find_any(c.u)
		return not lw.is_empty() and lw[0] == table.active
	if c.has("a") and Combat.rx("(?m)^reconfigure").search(Combat.text(c)):
		return false
	if c.has("u") and not c.get("fd", false) and Cards.db.get(str(c.get("s", "")), {}).get("type", "").contains("God"):
		var dv := Combat.rx("as long as your devotion to ([a-z ]+?) is less than (\\w+), [^.]*isn't a creature").search(Combat.text(c))
		if dv:
			var who := find_any(c.u)
			var v := More.value("your devotion to " + dv.get_string(1), c, who[0] if not who.is_empty() else pid)
			if v >= 0 and v < int(Watch.NUM.get(dv.get_string(2), 5)):
				return false
	if c.has("bp") or c.has("bt") or c.has("u") and Aura.becomes(c).has("creature"):
		return true
	return default_row({"s": c.s, "f": c.get("f", 0), "fd": c.get("fd", false)}.merged({"x": c.x} if c.has("x") else {})) == 0

func cycle(uid: String) -> void:
	if find(uid).is_empty():
		return
	var n := tag(find(uid)[2])
	move([uid], "gy", {"quiet": true})
	say("cicla %s." % n)
	sig({"e": "cycle"})
	draw_cards(1)

## Da fuerza, resistencia y habilidades a varias cartas. fixed: no se va al acabar el turno.
func grant(uids: Array, p: int, t: int, kw: Array, fixed: bool) -> void:
	var fn := func(c):
		if p != 0 or t != 0:
			var f := "pp" if fixed else "tp"
			var v: Array = c.get(f, [0, 0])
			c[f] = [int(v[0]) + p, int(v[1]) + t]
		if kw.size() > 0:
			var l: Array = c.get("pk" if fixed else "tk", []).duplicate()
			for k in kw:
				if not l.has(k):
					l.append(k)
			c["pk" if fixed else "tk"] = l
	edit(uids, fn)
	say("da %s a %d criaturas%s." % [_what(p, t, kw), uids.size(), "" if fixed else " hasta final de turno"])
	act("pump", uids.size())

func _what(p: int, t: int, kw: Array) -> String:
	var o: Array = ["%+d/%+d" % [p, t]] if p != 0 or t != 0 else []
	for k in kw:
		for x in Aura.KW:
			if x[0] == k:
				o.append(x[1].to_lower())
	return ", ".join(o)

## Dobla los contadores. kind vacío: todos los tipos.
func double_counters(uids: Array, kind := "") -> void:
	var l: Array = uids.filter(func(u):
		var f := find(u)
		return not f.is_empty() and (f[2].get("c", {}).size() > 0 if kind == "" else f[2].get("c", {}).has(kind)))
	if l.is_empty():
		notice.emit("No hay contadores que duplicar")
		return
	var fn := func(c):
		for k in c.c.keys():
			if kind == "" or k == kind:
				c.c[k] = int(c.c[k]) * 2
	edit(l, fn, "duplica los contadores de %s.")
	act("counter", l.size())
	W.happened(pid, {"e": "counter", "cards": l.map(func(u): return _pub(find(u)[2]))})

## Dobla la fuerza, la resistencia o las dos hasta final de turno, según lo que tenga ahora.
func double_power(uids: Array, p: bool, t: bool) -> void:
	var now := {}
	for u in uids:
		var f := find(u)
		if not f.is_empty():
			now[u] = Combat.pt(f[2])
	if now.is_empty():
		return
	var fn := func(c):
		var v: Array = c.get("tp", [0, 0])
		c["tp"] = [int(v[0]) + (now[c.u].x if p else 0), int(v[1]) + (now[c.u].y if t else 0)]
	edit(now.keys(), fn, "duplica la %s de " % ("fuerza y la resistencia" if p and t else ("fuerza" if p else "resistencia")) + "%s hasta final de turno.")
	act("pump", now.size())

## Lo que esta carta da mientras siga en la mesa. Vacío: vuelve a lo que diga su texto.
func set_fx(uid: String, fx: Dictionary) -> void:
	var fn := func(c):
		if fx.is_empty():
			c.erase("fx")
		else:
			c["fx"] = fx
	edit([uid], fn)
	var f := find(uid)
	if not fx.is_empty() and not f.is_empty():
		var what := _what(fx.p, fx.t, fx.kw)
		if fx.get("as", "") != "":
			say("%s convierte %s en %s%s." % [tag(f[2]), {"land": "tierras", "artifact": "artefactos", "enchantment": "encantamientos", "treasure": "tesoros", "token": "fichas"}.get(fx.get("what", ""), "criaturas"),
				{"creature": "criaturas", "enchantment": "encantamientos", "artifact": "artefactos"}[fx["as"]], " durante su turno" if fx.get("when", "") == "mine" else ""])
		if what != "":
			say("%s da %s%s." % [tag(f[2]), what, " durante su turno" if fx.get("when", "") == "mine" else ""])
	act("change")

## Cambio de fuerza y resistencia que no se va al acabar el turno.
## Tipo de criatura elegido para esta carta.
func set_kin(uid: String, kin: String) -> void:
	edit([uid], func(c):
		if kin == "":
			c.erase("ct")
		else:
			c["ct"] = kin, "elige %s para " % (kin.capitalize() if kin != "" else "ninguno") + "%s.")

## Cambia la fuerza y resistencia base. "bt" dura el turno; "bp", mientras siga en la mesa.
func set_base(uids: Array, p: int, t: int, turn: bool) -> void:
	edit(uids, func(c):
		c.erase("bt")
		c["bt" if turn else "bp"] = [p, t], "pone la base en %d/%d a " % [p, t] + "%s" + (" hasta final de turno." if turn else "."))
	act("pump", uids.size())

func pump_fixed(uids: Array, p: int, t: int) -> void:
	var fn := func(c):
		var v: Array = c.get("pp", [0, 0])
		c["pp"] = [int(v[0]) + p, int(v[1]) + t]
		if c.pp[0] == 0 and c.pp[1] == 0:
			c.erase("pp")
	edit(uids, fn, "da %+d/%+d a " % [p, t] + "%s.")
	act("pump", uids.size())

## Fuerza y resistencia hasta final de turno.
func pump(uids: Array, p: int, t: int) -> void:
	var fn := func(c):
		var v: Array = c.get("tp", [0, 0])
		c["tp"] = [int(v[0]) + p, int(v[1]) + t]
		if c.tp[0] == 0 and c.tp[1] == 0:
			c.erase("tp")
	edit(uids, fn, "da %+d/%+d hasta final de turno a " % [p, t] + "%s.")
	act("pump", uids.size())

# Lo último que ha mandado buscar en la biblioteca, por si lo que encuentra entra girado.
var seek := ""
var seek_at := -999.0

func _seek(c: Dictionary) -> void:
	var t := Combat.text(c)
	if t.contains("search your library"):
		seek = t
		seek_at = now()

func _enter(k: Dictionary, src: String, slow: Array, asks: Array) -> void:
	if self != Game or me.mode == "manual" or not table.on or k.get("fd", false):
		return
	# contadores con los que entra, suyos o que le dan otras mías
	var cw := More.comes_with(k)
	if cw.size() > 0:
		if int(cw.n) > 0:
			if not k.has("c"):
				k["c"] = {}
			k.c[cw.kind] = int(k.c.get(cw.kind, 0)) + int(cw.n)
		elif int(cw.n) < 0:
			asks.append([k.u, {"counters": cw.kind}])
	for q in me.zones.bf:
		var tx := Combat.text(q)
		if q.u == k.u or not tx.contains("enters with an additional"):
			continue
		var em := Combat.rx("each (?:other )?([^.\\n]*?) you control enters with an additional ([+-]1/[+-]1) counter on it(?: for each ([^.\\n]+))?").search(tx)
		if em and More._board(k, em.get_string(1)):
			var by: int = 1 if em.get_string(3) == "" else maxi(0, More.value("the number of " + em.get_string(3).replace(" you already control", " you control"), q))
			if by > 0:
				if not k.has("c"):
					k["c"] = {}
				k.c[em.get_string(2)] = int(k.c.get(em.get_string(2), 0)) + by
	var cp := Combat.rx("you may have (?:~|this [a-z]+|[^.\\n]{1,40}?) enter(?: the battlefield)?(?: tapped)? as a copy of (?:any|an?|another) ([^.,\\n]*?)(?: on the battlefield)?(?: with mana value [^.,]*)?(?=[.,]|$)").search(Combat.text(k))
	if cp:
		asks.append([k.u, {"copy": cp.get_string(1)}])
		if Combat.text(k).contains("enter tapped as a copy"):
			k.t = true
	var ins := Combat.rx("if (?:~|this [a-z]+|[^.,\\n]{1,40}) would enter, (?:you may )?(discard|sacrifice) (an?|two) ([a-z ]*?)(?: cards?)? instead").search(Combat.text(k))
	var opt := Combat.rx("(?m)^as [^\\n]*enters, choose ((?!a |an |two |any |another)[a-z][a-z' ]+(?:, [a-z][a-z' ]+)*,? or [a-z][a-z' ]+)").search(Combat.text(k))
	if opt:
		asks.append([k.u, {"opts": Array(opt.get_string(1).replace(", or ", ",").replace(" or ", ",").replace(", ", ",").split(","))}])
	elif Combat.rx("(?m)^as [^\\n]*enters, choose a (?:card|permanent) type").search(Combat.text(k)):
		asks.append([k.u, {"opts": ["creature", "artifact", "enchantment", "land", "instant", "sorcery", "planeswalker"]}])
	var num := Combat.rx("(?m)^as [^\\n]*enters, choose a number between (\\d+) and (\\d+)").search(Combat.text(k))
	if num:
		asks.append([k.u, {"opts": range(int(num.get_string(1)), int(num.get_string(2)) + 1).map(func(n): return str(n))}])
	if Combat.own(k, "riot") or is_creature(k) and not k.get("k", false) and Extra.said().contains("creatures you control have riot"):
		asks.append([k.u, {"riot": true}])
	if ins:
		asks.append([k.u, {"instead": [ins.get_string(1), 2 if ins.get_string(2) == "two" else 1, ins.get_string(3).strip_edges()]}])
	if Combat.rx("enters, choose a color(?!,)").search(Combat.text(k)):
		asks.append([k.u, {"color": true}])
	if Combat.text(k).contains("choose a creature type") and default_row(k) != 2:
		asks.append([k.u, {"type": true}])
	if src == "lib" and now() - seek_at < 90 and Combat.rx("onto the battlefield tapped").search(seek):
		k.t = true
		slow.append(tag(k))
		return
	var r := Entry.read(k)
	if r.get("tap", false):
		k.t = true
		slow.append(tag(k))
	elif not r.is_empty():
		asks.append([k.u, r])
	_seek(k)

## o: index, row, tapped, bottom, fd, quiet
func move(uids: Array, zone: String, o := {}) -> void:
	if zone == "bf" and self == Game and me.get("mode", "") != "manual" and not o.get("cast", false):
		# Grafdigger's Cage y Soulless Jailer no dejan salir de ahí
		var jail := ""
		for p in players():
			var ts: String = Extra.said(p)
			if ts.contains("creature cards in graveyards and libraries can't enter the battlefield"):
				jail += "cl"
			if ts.contains("permanent cards in graveyards can't enter the battlefield"):
				jail += "p"
		if jail != "":
			var stop: Array = uids.filter(func(u):
				var f := find(u)
				if f.is_empty() or not f[0] in ["gy", "lib"]:
					return false
				return f[0] == "gy" and jail.contains("p") or jail.contains("cl") and is_creature(f[2]))
			if stop.size() > 0:
				say("%s no puede salir de ahí." % tag(find(stop[0])[2]))
				uids = uids.filter(func(u): return not stop.has(u))
				if uids.is_empty():
					return
	if zone == "gy" and self == Game:
		# Blightsteel Colossus y parecidos vuelven a la biblioteca
		var back: Array = uids.filter(func(u): return not find(u).is_empty() and not find(u)[2].get("k", false) and Combat.rx("would be put into a graveyard from anywhere, reveal [^.]* and shuffle it into its owner's library instead").search(Combat.text(find(u)[2])) != null)
		if back.size() > 0:
			move(back, "lib", {"quiet": true})
			shuffle_library()
			say("lo que iba al cementerio se baraja en la biblioteca.")
			uids = uids.filter(func(u): return not back.has(u))
	if self == Game and me.get("mode", "") != "manual" and o.get("sac", false) and int(table.phase) == 6 and table.active == pid:
		# Zurgo: en tu paso final esos guerreros no se sacrifican
		for m in Combat.rx("during your end step, ([a-z]+) tokens you control have \"this token can't be sacrificed").search_all(Purse._said() if false else "\n".join(me.zones.bf.map(func(c): return Combat.text(c)))):
			uids = uids.filter(func(u): return find(u).is_empty() or not (find(u)[2].get("k", false) and W._types(find(u)[2]).to_lower().contains(m.get_string(1))))
			if uids.is_empty():
				say("no se sacrifican.")
				return
	if zone == "gy" and self == Game and me.get("mode", "") != "manual" and not Extra.to_exile(self):
		var vren := false
		for p in players():
			if p != pid and Combat.rx("if a (?:nontoken )?creature an opponent controls would die, (?:instead )?exile it(?: instead)?").search(Extra.said(p)):
				vren = true
		if vren:
			var dead: Array = uids.filter(func(u): return not find(u).is_empty() and find(u)[0] == "bf" and is_creature(find(u)[2]) and not find(u)[2].get("k", false))
			if dead.size() > 0:
				say("lo que iba a morir se exilia.")
				move(dead, "ex", o)
				uids = uids.filter(func(u): return not dead.has(u))
				if uids.is_empty():
					return
	if zone == "gy" and self == Game and me.get("mode", "") != "manual" and Extra.to_exile(self):
		var toks: Array = uids.filter(func(u): return not find(u).is_empty() and find(u)[2].get("k", false))
		var rest: Array = uids.filter(func(u): return not toks.has(u))
		if rest.size() > 0:
			say("lo que iba al cementerio se exilia.")
			move(rest, "ex", o)
			if Extra.void_by(self):
				edit(rest, func(c): c["c"] = c.get("c", {}).merged({"vacío": 1}, true))
		if toks.is_empty():
			return
		uids = toks
	mark()
	var slow: Array = []   # las que entran giradas por su texto
	var asks: Array = []
	var names: Array = []
	var hidden := 0
	var idx: int = o.get("index", -1)
	var ev := {"cast": [], "land": [], "enter": [], "sac": [], "dies": [], "leave": [], "discard": [], "togy": [], "fromgy": []}
	var milled := false
	var acts := {}
	var chief: Array = []
	var from_zone := ""
	var paid: Array = []   # lo que se lanza o se juega, para el maná
	for uid in uids:
		var f := find(uid)
		if f.is_empty():
			continue
		var c: Dictionary = f[2]
		var src: String = f[0]
		from_zone = src
		me.zones[src].remove_at(f[1])
		var pub: bool = (src in ["bf", "gy", "ex", "cmd"] or zone in ["bf", "gy", "ex", "cmd"]) and not o.get("fd", false) and not c.get("fd", false)
		if src == zone and zone == "bf":
			if o.has("row"):
				c["r"] = o.row
				c.erase("px")
				c.erase("py")
			c.erase("a")
			_insert(me.zones.bf, c, idx, int(c.get("r", 0)))
			pub = false
			o["quiet"] = true
			continue
		if pub:
			names.append(tag(c))
		else:
			hidden += 1
		if src == "bf":
			for q in me.zones.bf:
				if q.get("a", "") == c.u:
					q.erase("a")
			ev["dies" if zone == "gy" else "leave"].append(_pub(c))
			if self == Game and zone == "gy" and not c.t and Purse.source(c).get("gone", false) and Watch._types(c).contains("Treasure"):
				Purse.earn([Purse.ANY])
			if zone == "gy" and (o.get("sac", false) or c.get("k", false) and not is_creature(c)):
				ev.sac.append(_pub(c))
			if c.get("k", false):
				continue
			if c.o != pid:
				event({"t": "ret", "to": c.o, "gid": me.gid, "card": _clean(c), "zone": zone, "bottom": o.get("bottom", false)})
				undo_stack.clear()
				continue
		if self == Game and (src == "bf" or o.get("spell", false)):
			_seek(c)
		var k := _clean(c)
		if zone == "bf":
			if o.get("fd", false):
				k["fd"] = true
			if c.has("f"):
				k["f"] = c.f
			k["r"] = o.get("row", default_row(k))
			k.t = o.get("tapped", false)
			if o.get("cast", false):
				k["cst"] = true
			else:
				k.erase("cst")
			if o.has("with"):
				k.merge(o.with, true)
				if o.with.has("f") and not o.has("row"):
					k["r"] = default_row(k)
			if src != "bf":
				if (src in ["hand", "cmd"] or o.get("cast", false)) and not o.get("tapped", false) and not o.get("put", false):
					var pk := _pub(k)
					pk["from"] = src
					ev["land" if default_row(k) == 2 else "cast"].append(pk)
					if src in ["hand", "cmd"] and not k.get("fd", false):
						paid.append([k, src])
				else:
					acts["remove"] = 1
				var ek := _pub(k)
				ek["from"] = src
				ev.enter.append(ek)
			_loyalty(k)
			if src != "bf" and not o.has("tapped"):
				_enter(k, src, slow, asks)
			_insert(me.zones.bf, k, idx, int(k.r))
		else:
			if zone == "ex" and o.get("fd", false):
				k["fd"] = true
			if zone == "lib" and not o.get("bottom", false):
				me.zones.lib.push_front(k)
			elif idx >= 0:
				me.zones[zone].insert(mini(idx, me.zones[zone].size()), k)
				idx += 1
			else:
				me.zones[zone].append(k)
		if o.get("spell", false) and src in ["hand", "cmd"]:
			paid.append([k, src])
		if k.get("cm", false) and src != zone and (zone in ["gy", "ex"] and not src in ["gy", "ex"] or src == "bf" and zone in ["hand", "lib"]):
			chief.append(k.u)
		if src == "gy" and zone != "gy":
			ev.fromgy.append(_pub(k))
		if zone == "gy" and src != "bf" and src != "gy" and not o.get("spell", false):
			ev.togy.append(_pub(k))
			milled = milled or src == "lib"
		if zone == "gy" and src == "hand" and not o.get("spell", false):
			ev.discard.append(_pub(k))
		elif zone == "gy" and src == "lib":
			acts["mill"] = int(acts.get("mill", 0)) + 1
		elif zone != "bf" and src != "bf" and not o.get("spell", false):
			acts["remove"] = 1
		if src == "lib" and zone != "gy":
			acts["look"] = 1
	if not o.get("quiet", false) and names.size() + hidden > 0:
		var txt := ""
		if names.size() > 0:
			txt = ", ".join(names.slice(0, 12)) + (" y %d más" % (names.size() - 12) if names.size() > 12 else "")
		if hidden > 0:
			txt += (" y " if txt != "" else "") + ("una carta" if hidden == 1 else "%d cartas" % hidden)
		var dest: String = ZONES[zone]
		if zone == "lib":
			dest = "el fondo de la biblioteca" if o.get("bottom", false) else "la parte de arriba de la biblioteca"
		if zone == "bf":
			say("juega %s%s." % [txt, "" if from_zone in ["hand", "cmd"] else " desde " + ZONES[from_zone]])
		elif from_zone == "hand" and zone == "hand":
			pass
		elif o.get("sac", false):
			say("sacrifica %s." % txt)
		elif zone == "gy" and from_zone == "hand":
			say("descarta %s." % txt)
		elif zone == "ex" and not o.get("fd", false):
			say("exilia %s de %s." % [txt, ZONES[from_zone]])
		else:
			say("mueve %s de %s a %s." % [txt, ZONES[from_zone], dest])
	for q in paid:
		if default_row(q[0]) != 2 or o.get("spell", false):
			Rules.count_cast(self, q[0])
	if self == Game:
		for q in paid:
			if default_row(q[0]) == 2 and not o.get("spell", false):
				Purse.land(q[0])
			else:
				Purse.cast(q[0], q[1])
	_commit()
	if slow.size() > 0:
		say("%s entra girada." % ", ".join(slow))
	for q in asks:
		entering.emit(q[0], q[1])
	for k in ["cast", "land"]:
		if ev[k].size() > 0:
			sig({"e": k, "cards": ev[k]})
	for c in ev.enter:
		if self == Game and is_saga(c) and not find(c.u).is_empty() and int(find(c.u)[2].get("c", {}).get("capítulo", 0)) == 1:
			W.happened.call_deferred(pid, {"e": "chapter", "c": c, "n": 1})
	for k in acts:
		act(k, acts[k])
	for k in ["enter", "sac", "dies", "leave", "discard", "togy", "fromgy"]:
		if ev[k].size() > 0:
			sig({"e": k, "cards": ev[k], "lib": milled})
	for u in chief:
		if self != Game:
			move([u], "cmd")
		elif me.get("mode", "") != "manual":
			commander_gone.emit(u, zone)

## Coloca cartas a mano en tu mesa: at va de 0 a 1 en cada eje.
# Colocar a mano es libre: "px" y "py" van de 0 a 1 en el tapete, y nadie mueve lo demás.
const STEP := 0.118

## Instantáneos y conjuros: nunca se quedan en la mesa.
func is_spell(u: String) -> bool:
	var f := find(u)
	if f.is_empty() or f[2].get("fd", false):
		return false
	var ty: String = str(Cards.db.get(f[2].s, {}).get("type", "")).split("//")[0]
	return ty.contains("Instant") or ty.contains("Sorcery")

func by_hand() -> bool:
	return me.zones.bf.any(func(c): return c.has("px") and not c.has("a"))

## Lo que entra cuando ya se coloca a mano: a la derecha de las suyas y a su altura.
func _seat_new(c: Dictionary) -> void:
	# una ficha igual que otra va a su montón
	if c.get("k", false):
		var same: Array = me.zones.bf.filter(func(k): return k.u != c.u and k.has("px") and not k.has("a") and k.s == c.s and k.n == c.n)
		var best: Array = same.filter(func(k): return k.t == c.t)
		for k in best + same:
			c["px"] = k.px
			c["py"] = k.py
			return
	var r := clampi(int(c.get("r", 0)), 0, 2)
	var kin: Array = me.zones.bf.filter(func(k): return k.has("px") and not k.has("a") and k.u != c.u and clampi(int(k.get("r", 0)), 0, 2) == r)
	var y := r / 2.0
	if kin.size() > 0:
		# la altura donde tenga más de las suyas
		var top := 0
		for k in kin:
			var n: int = kin.filter(func(q): return absf(float(q.py) - float(k.py)) < 0.02).size()
			if n >= top:
				top = n
				y = float(k.py)
	var xs: Array = me.zones.bf.filter(func(k): return k.has("px") and not k.has("a") and k.u != c.u and absf(float(k.py) - y) < 0.2).map(func(k): return float(k.px))
	xs.sort()
	var x := 0.5
	if xs.size() > 0:
		x = xs[-1] + STEP
		if x > 1.0:
			x = xs[0] - STEP
		if x < 0.0:
			var gap := 0.0
			x = 1.0
			for i in range(1, xs.size()):
				if xs[i] - xs[i - 1] > gap:
					gap = xs[i] - xs[i - 1]
					x = (xs[i] + xs[i - 1]) / 2.0
	c["px"] = snappedf(clampf(x, 0, 1), 0.001)
	c["py"] = snappedf(y, 0.001)

func _pin(places := {}) -> void:
	for c in me.zones.bf:
		if c.has("px") or c.has("a"):
			continue
		if places.has(c.u):
			c["px"] = snappedf(places[c.u].x, 0.001)
			c["py"] = snappedf(places[c.u].y, 0.001)
		else:
			_seat_new(c)

## at: de 0 a 1 en el tapete. from: la que se agarró, para que un grupo conserve su forma.
## places: dónde se ven ahora las que iban solas, para que se queden ahí.
func put_at(uids: Array, at: Vector2, from := "", places := {}, quiet := false) -> void:
	if not quiet:
		mark()
	_pin(places)
	var base := Vector2.INF
	if from != "" and not find(from).is_empty() and find(from)[2].has("px"):
		base = Vector2(find(from)[2].px, find(from)[2].py)
	var n := 0
	for u in uids:
		var f := find(u)
		if f.is_empty() or f[0] != "bf":
			continue
		var c: Dictionary = f[2]
		var to := at + (Vector2.ZERO if n > 0 and f[2].s == find(uids[0])[2].s and f[2].n == find(uids[0])[2].n else Vector2(n * STEP, 0))
		if base != Vector2.INF and c.has("px"):
			to = at + Vector2(c.px, c.py) - base
		me.zones.bf.remove_at(f[1])
		c.erase("a")
		c["px"] = snappedf(clampf(to.x, 0, 1), 0.001)
		c["py"] = snappedf(clampf(to.y, 0, 1), 0.001)
		me.zones.bf.append(c)
		n += 1
	_commit()

## Reparte un montón en fila.
func spread(uids: Array) -> void:
	mark()
	var step := minf(STEP * 0.8, 0.9 / maxf(1, uids.size()))
	var x := 0.0
	for i in uids.size():
		var f := find(uids[i])
		if f.is_empty() or not f[2].has("px"):
			continue
		if i == 0:
			x = minf(float(f[2].px), 1.0 - step * (uids.size() - 1))
		f[2]["px"] = snappedf(maxf(0, x) + step * i, 0.001)
	_commit()

## Pone a la misma altura las que casi lo están y separa las que se tapan.
func align(places := {}) -> void:
	mark()
	_pin(places)
	var l: Array = me.zones.bf.filter(func(c): return c.has("px") and not c.has("a"))
	l.sort_custom(func(a, b): return a.py < b.py)
	var rows: Array = []
	for c in l:
		if rows.is_empty() or float(c.py) - float(rows[-1][-1].py) > 0.17:
			rows.append([])
		rows[-1].append(c)
	for r in rows:
		var y: float = r.reduce(func(t, c): return t + float(c.py), 0.0) / r.size()
		r.sort_custom(func(a, b): return a.px < b.px)
		var step := minf(STEP, 1.0 / maxf(1, r.size() - 1))
		for i in r.size():
			r[i]["py"] = snappedf(y, 0.001)
			if i > 0 and float(r[i].px) - float(r[i - 1].px) < step:
				r[i]["px"] = float(r[i - 1].px) + step
		var over: float = float(r[-1].px) - 1.0
		if over > 0:
			for i in range(r.size() - 1, -1, -1):
				r[i]["px"] = minf(float(r[i].px), 1.0 - (r.size() - 1 - i) * step)
		for c in r:
			c["px"] = snappedf(clampf(float(c.px), 0, 1), 0.001)
	_commit()

func tidy(uids := []) -> void:
	mark()
	for c in me.zones.bf:
		if uids.is_empty() or uids.has(c.u):
			c.erase("px")
			c.erase("py")
	_commit()

## Solo si la cara que se ve es una saga: hay criaturas que lo son por detrás.
func is_saga(c: Dictionary) -> bool:
	return not c.get("fd", false) and Watch._types(c).contains("Saga")

func _loyalty(k: Dictionary) -> void:
	var l := str(Cards.face(k.s, int(k.get("f", 0))).get("l", ""))
	if l.is_valid_int():
		k["c"] = {"lealtad": int(l)}
	elif Watch._types(k).contains("Class"):
		k["c"] = {"nivel": 1}
	elif is_saga(k):
		k["c"] = {"capítulo": 1}

func _insert(a: Array, c: Dictionary, idx: int, row: int) -> void:
	c["r"] = row
	if idx < 0:
		a.append(c)
		return
	var n := 0
	for i in a.size():
		if int(a[i].get("r", 0)) == row and not a[i].has("a"):
			if n == idx:
				a.insert(i, c)
				return
			n += 1
	a.append(c)

func draw_cards(n: int) -> void:
	mark()
	var got := 0
	if table.on and me.get("mode", "") != "manual":
		var d: Array = Extra.draws(self, n)
		if d[0] != n:
			say("robaría %d y roba %d." % [n, d[0]])
		n = d[0]
		var kd := _turn_key()
		me["dr"] = [kd, (int(me.dr[1]) if me.get("dr", ["", 0])[0] == kd else 0) + n]
		for p in d[1]:
			tell(p, {"act": "draw", "n": d[1][p]}, "ask")
	for i in n:
		if me.zones.lib.is_empty():
			break
		me.zones.hand.append(me.zones.lib.pop_front())
		got += 1
	_commit()
	if got < n and self == Game and me.mode != "manual" and in_game():
		if Combat.rx("while your library has no cards in it, you win the game instead").search(Extra.said()):
			notice.emit("Robas sin biblioteca: ganas la partida")
			say("gana la partida: roba sin cartas en la biblioteca.")
		else:
			notice.emit("No te quedan cartas que robar: pierdes la partida")
	if got > 0:
		say("roba una carta." if got == 1 else "roba %d cartas." % got)
		sig({"e": "draw", "n": got})

func top_to(n: int, zone: String, fd := false) -> void:
	if zone == "gy" and self == Game:
		var nl: int = me.zones.lib.slice(0, n).filter(func(c): return default_row(c) != 2).size()
		sig({"e": "mill", "n": mini(n, me.zones.lib.size()), "nl": nl})
	var u: Array = []
	for c in me.zones.lib.slice(0, n):
		u.append(c.u)
	if u.size() > 0:
		move(u, zone, {"fd": fd})

## Resultado de un scry o surveil: orden de arriba y las que se van.
func peeked(order: Array, away: Array, surveil: bool) -> void:
	if self == Game:
		W._fire.call_deferred("peek", pid, {"how": "surveil" if surveil else "scry"})
	mark()
	var ids: Array = order.map(func(c): return c.u)
	var rest: Array = me.zones.lib.filter(func(c): return not ids.has(c.u))
	var here: Array = order.filter(func(c): return me.zones.lib.any(func(k): return k.u == c.u))
	var keep: Array = here.filter(func(c): return not away.has(c.u))
	var gone: Array = here.filter(func(c): return away.has(c.u))
	me.zones.lib = keep + rest + ([] if surveil else gone)
	if surveil:
		me.zones.gy.append_array(gone)
	_commit()
	act("look")
	if surveil and gone.size() > 0:
		say("deja %d arriba y manda %s al cementerio." % [keep.size(), ", ".join(gone.map(tag))])
		sig({"e": "togy", "cards": gone.map(_pub), "lib": true})
	else:
		say("deja %d arriba y %d %s." % [keep.size(), gone.size(), "al cementerio" if surveil else "al fondo"])

## Manda al fondo, al azar, las cartas pasadas por una cascada o similar.
func bury(ids: Array) -> void:
	mark()
	var gone: Array = me.zones.lib.filter(func(c): return ids.has(c.u))
	_shuffle(gone)
	me.zones.lib = me.zones.lib.filter(func(c): return not ids.has(c.u)) + gone
	_commit()
	act("look")

func shuffle_library() -> void:
	mark()
	_shuffle(me.zones.lib)
	_commit()
	say("baraja su biblioteca.")

func mulligan() -> void:
	mark()
	me.zones.lib.append_array(me.zones.hand)
	me.zones.hand = []
	_shuffle(me.zones.lib)
	for i in mini(7, me.zones.lib.size()):
		me.zones.hand.append(me.zones.lib.pop_front())
	me["mull"] = int(me.get("mull", 0)) + 1 if me.get("mull_gid", "") == me.gid else 1
	me["mull_gid"] = me.gid
	_commit()
	say("hace mulligan (%d)." % me.mull)

func edit(uids: Array, fn: Callable, text := "") -> void:
	mark()
	var t: Array = []
	for u in uids:
		var f := find(u)
		if not f.is_empty():
			fn.call(f[2])
			t.append(tag(f[2]))
	_commit()
	if text != "" and t.size() > 0:
		say(text % ", ".join(t))

func tap(uids: Array) -> void:
	var f := find(uids[0])
	if f.is_empty() or f[0] != "bf":
		return
	var v: bool = not f[2].t
	var spent: Array = []
	edit(uids, func(c):
		if self == Game and c.t != v:
			if v:
				Purse.tapped(c)
			elif Purse.untapped(c):
				spent.append(tag(c))
		c.t = v)
	if self == Game and v and Purse.eaten.size() > 0:
		# Lotus Petal y parecidas: usarlas es sacrificarlas
		var gone := Purse.eaten
		Purse.eaten = []
		move(gone, "gy", {"sac": true})
	if spent.size() > 0 and table.on and not Purse.can_untap():
		warn("endereza %s después de gastar su maná." % ", ".join(spent))
	act("tap", uids.size())
	if v:
		W.happened(pid, {"e": "tapped", "cards": uids.filter(func(u): return not find(u).is_empty()).map(func(u): return _pub(find(u)[2]))})

func untap_all() -> void:
	mark()
	var any: bool = me.zones.bf.any(func(c): return c.t and not c.get("nu", false))
	phase_in()
	var held: Array = []
	var up: Array = me.zones.bf.filter(func(c): return c.t).map(func(c): return c.u)
	for c in me.zones.bf:
		if self == Game and me.mode == "manual":
			if not c.get("nu", false):
				c.t = false
		elif not Rules.stuck(self, c):
			c.t = false
		elif c.t and not c.get("nu", false):
			held.append(tag(c))
	_commit()
	if self == Game and me.mode != "manual":
		for c in me.zones.bf:
			if up.has(c.u) and not c.t:
				W._fire("untapped", pid, {"c": c})
	if held.size() > 0:
		say("%s no se endereza." % ", ".join(held))
	say("endereza todo.")
	if self == Game:
		Purse.fresh(any)
	act("tap")

func counter(uids: Array, kind: String, d: int) -> void:
	var fn := func(c):
		if not c.has("c"):
			c["c"] = {}
		var v := int(c.c.get(kind, 0)) + d
		if v <= 0:
			c.c.erase(kind)
		else:
			c.c[kind] = v
	edit(uids, fn)
	act("counter", uids.size())
	if kind == "lealtad" and d < 0 and self == Game and me.get("mode", "") != "manual":
		for u in uids:
			starved.emit(u)
	if kind == "nivel" and d > 0:
		for u in uids:
			var f := find(u)
			if not f.is_empty():
				W.happened(pid, {"e": "level", "c": _pub(f[2]), "lv": int(f[2].c.get("nivel", 1))})
	if kind == "capítulo" and d > 0:
		for u in uids:
			var f := find(u)
			if not f.is_empty():
				W.happened(pid, {"e": "chapter", "c": _pub(f[2]), "n": int(f[2].c.get("capítulo", 1))})
	if d > 0:
		W.happened(pid, {"e": "counter", "cards": uids.filter(func(u): return not find(u).is_empty()).map(func(u): return _pub(find(u)[2]))})

func set_life(v: int) -> void:
	mark()
	var d := v - int(me.life)
	me.life = v
	_commit()
	_life_log(d)
	if d != 0:
		sig({"e": "life", "n": d})

var _pt := 0.0
var _ld := 0
var _lt := 0
func _life_log(d: int) -> void:
	_ld += d
	_lt += 1
	var k := _lt
	await get_tree().create_timer(1.2).timeout
	if k == _lt and _ld != 0 and _room() != "":
		say("%s %d vidas (tiene %d)." % ["gana" if _ld > 0 else "pierde", absi(_ld), int(me.life)])
		_ld = 0

func stat(k: String, d: int) -> void:
	mark()
	me[k] = maxi(0, int(me[k]) + d)
	_commit()
	say("tiene %d de %s." % [me[k], {"poison": "veneno", "energy": "energía", "exp": "experiencia"}[k]])
	act("stat")
	act("counter")

func commander_damage(uid: String, d: int) -> void:
	mark()
	var v := maxi(0, int(me.cd.get(uid, 0)) + d)
	me.cd[uid] = v
	_commit()

func concede(v := true) -> void:
	mark()
	me.dead = v
	_commit()
	say("queda fuera de la partida." if v else "vuelve a la partida.")
	if v and table.active == pid:
		pass_turn()

func add_token(id: String, n: String, count := 1, custom := {}, art := []) -> void:
	var gid: String = me.gid
	var left := 4.0
	while id != "" and Cards.get_card(id).is_empty() and left > 0:
		await get_tree().create_timer(0.1).timeout
		left -= 0.1
	if me.gid != gid:
		return
	mark()
	var c := {}
	for i in count:
		c = {"u": _uid(), "s": id, "n": n, "o": pid, "t": false, "k": true}
		if not custom.is_empty():
			c["x"] = custom
		dress(c, art if art.size() == 2 else profile.get("fimg", {}).get(n.to_lower(), []))
		c["r"] = default_row(c)
		_enter(c, "", [], [])
		me.zones.bf.append(c)
	_commit()
	say("crea %s%s." % [("%d fichas: " % count) if count > 1 else "una ficha: ", tag(c)])
	act("token", count)
	sig({"e": "create", "cards": me.zones.bf.slice(-count).map(_pub)})
	sig({"e": "enter", "cards": me.zones.bf.slice(-count).map(_pub)})

## Imagen propia de una ficha: [enlace, si la imagen es la carta entera]. Vacío la quita.
func dress(c: Dictionary, art: Array) -> void:
	c.erase("im")
	c.erase("imf")
	if art.size() == 2 and str(art[0]) != "":
		c["im"] = str(art[0])
		if art[1]:
			c["imf"] = true

## Cambia la imagen de todas tus fichas iguales a esta; "always" la deja para las próximas.
func dress_all(like: Dictionary, art: Array, always: bool) -> void:
	var all: Dictionary = profile.get("fimg", {})
	if always and art.size() == 2:
		all[str(like.n).to_lower()] = art
	else:
		all.erase(str(like.n).to_lower())
	profile["fimg"] = all
	save_profile()
	edit(me.zones.bf.filter(func(c): return c.get("k", false) and c.s == like.s and c.n == like.n).map(func(c): return c.u), func(c): dress(c, art))

func copy_card(src: Dictionary, count := 1) -> void:
	mark()
	var c := {}
	for i in count:
		c = _clean(src)
		c.erase("cm")
		c.u = _uid()
		c.o = pid
		c["k"] = true
		if not src.get("k", false) or src.get("cp", false):
			c["cp"] = true
		if src.has("f"):
			c["f"] = src.f
		c["r"] = default_row(c)
		_loyalty(c)
		_enter(c, "", [], [])
		me.zones.bf.append(c)
	_commit()
	say("crea una ficha copia de %s." % tag(c))
	act("token", count)
	sig({"e": "create", "cards": me.zones.bf.slice(-count).map(_pub)})
	sig({"e": "enter", "cards": me.zones.bf.slice(-count).map(_pub)})

func give(uid: String, to: String, from := "bf", zone := "bf") -> void:
	var f := find(uid)
	if f.is_empty() or f[0] != from:
		return
	var c: Dictionary = f[2]
	me.zones[from].remove_at(f[1])
	if from != "bf":
		c["r"] = default_row(c)
	undo_stack.clear()
	var k := c.duplicate(true)
	event({"t": "give", "to": to, "gid": me.gid, "card": k, "zone": zone})
	say("da el control de %s a %s." % [tag(c), pname(to)])
	_commit()
	act("change")

func attach(uids: Array, host: String) -> void:
	var h := find_any(host)
	if h.is_empty():
		return
	mark()
	for u in uids:
		var f := find(u)
		if f.is_empty() or u == host or h[1].get("a", "") == u:
			continue
		var c: Dictionary = f[2]
		if f[0] != "bf":
			me.zones[f[0]].remove_at(f[1])
			c = _clean(c)
			c["r"] = default_row(c)
			me.zones.bf.append(c)
		c["a"] = host
		say("anexa %s a %s." % [tag(c), tag(h[1])])
		if f[0] in ["hand", "cmd"]:
			sig({"e": "cast", "cards": [_pub(c)]})
		if f[0] != "bf":
			sig({"e": "enter", "cards": [_pub(c)]})
	_commit()
	act("change")

func attack(uids: Array, target: String) -> void:
	var fn := func(c):
		c["atk"] = target
		c.t = true
	edit(uids, fn, "ataca a " + pname(target) + " con %s.")
	sig({"e": "attack", "to": target, "cards": uids.filter(func(u): return not find(u).is_empty()).map(func(u): return _pub(find(u)[2]))})

func point(from_uid: String, to: String) -> void:
	var e := {"t": "arrow", "a": from_uid, "b": to}
	event(e)
	arrow.emit(e)
	var a := find_any(from_uid)
	var b := find_any(to)
	if not a.is_empty():
		say("señala a %s con %s." % [tag(b[1]) if not b.is_empty() else pname(to), tag(a[1])])

func reveal(cards: Array, title: String, to := "") -> void:
	var l: Array = []
	for c in cards:
		l.append({"s": c.s, "n": c.n})
	var e := {"t": "reveal", "cards": l, "title": title}
	if to != "":
		e["to"] = to
	event(e)
	say("enseña %s%s." % [title, " a " + pname(to) if to != "" else ""])
	act("look")

func set_mode(k: String) -> void:
	me.mode = k
	profile["mode"] = k
	save_profile()
	W.reset()
	_commit()

## Hace brillar una carta de cualquier mesa para todos.
func highlight(uid: String) -> void:
	var f := find_any(uid)
	if f.is_empty():
		notice.emit("Esa carta no la ven los demás. Para enseñarla usa Enseñar a todos.")
		return
	event({"t": "glow", "u": uid})
	glow.emit(pid, uid)
	say("señala %s%s." % [tag(f[1]), "" if f[0] == pid else " de " + pname(f[0])])

func share_deck(d: Dictionary) -> void:
	event({"t": "deck", "d": {"name": d.name, "by": d.get("by", ""), "src": d.get("src", ""), "cards": d.cards}})
	say("ofrece su mazo %s." % d.name)

func roll(sides: int, count := 1) -> void:
	var v: Array = []
	var sum := 0
	for i in count:
		v.append(randi_range(1, sides))
		sum += v[-1]
	if count == 1:
		say("tira un dado de %d: sale %d." % [sides, v[0]])
	else:
		say("tira %d dados de %d: %s. Suman %d." % [count, sides, ", ".join(v.map(func(x): return str(x))), sum])
	act("roll", count)
	sig({"e": "roll", "v": v, "s": sides})

# ---------------------------------------------------------------- turnos

func can_turn() -> bool:
	return table.active == pid or not online(table.active) or state(table.active).get("dead", false)

var _musted := ""
func set_phase(i: int) -> void:
	if not table.on or not can_turn():
		notice.emit("Es el turno de %s." % pname(table.active))
		return
	if i >= PHASES.size():
		pass_turn()
		return
	if self == Game and i > 4 and int(table.phase) <= 4 and table.active == pid and me.mode != "manual" and _musted != _turn_key():
		var l := Extra.must_go()
		if l.size() > 0:
			_musted = _turn_key()
			notice.emit(Lang.x("%s tiene que atacar si puede. Si no puede, vuelve a pasar.") % l[0].n)
			return
	if self == Game and i == 4 and int(table.phase) > 4 and table.active == pid and me.mode != "manual":
		# un combate por turno, salvo que algo dé otro
		if int(me.get("xc", 0)) > 0:
			me["xc"] = int(me.xc) - 1
		elif not Purse._said().contains("additional combat"):
			notice.emit("Ya has tenido tu combate este turno")
			return
	if self == Game and i != 4 and not W.declaring.is_empty():
		attack_closing.emit(set_phase.bind(i))
		return
	if i != 4 and int(table.phase) == 4 and table.active == pid:
		_strike_people()
	var again := i == int(table.phase) and i in [1, 4, 6] or i < int(table.phase) and i in [1, 4]
	set_table({"phase": i, "x": int(table.get("x", 0)) + (1 if again else 0)})
	if again:
		say("hace otro %s." % ["", "mantenimiento", "", "", "combate", "", "paso final"][i])
	if i > 4 and table.active == pid:
		_end_attack()

## Al acabar el combate, a cada persona atacada le sale su ventana de bloqueos y daño.
var struck := {}
func _strike_people() -> void:
	if self != Game or me.mode == "manual":
		return
	var by := {}
	for c in me.zones.bf:
		if c.has("atk") and not is_bot(c.atk) and others.has(c.atk) and online(c.atk):
			by[c.atk] = by.get(c.atk, []) + [c.u]
	for p in by:
		struck[p] = now()
		tell(p, {"act": "attack", "u": by[p]}, "ask")

func _end_attack() -> void:
	if not me.zones.bf.any(func(c): return c.has("atk")):
		return
	for c in me.zones.bf:
		c.erase("atk")
	_commit()

func next_phase() -> void:
	set_phase(int(table.phase) + 1)

func pass_turn() -> void:
	if not table.on or not can_turn():
		notice.emit("Es el turno de %s." % pname(table.active))
		return
	if self == Game and table.active == pid and not W.declaring.is_empty():
		attack_closing.emit(pass_turn)
		return
	if table.active == pid:
		if int(table.phase) == 4:
			_strike_people()
		_end_attack()
		for c in me.zones.bf:
			if c.has("wt"):
				_unbecome(c)
				c["r"] = default_row(c)
		_commit()
	var o: Array = table.order
	var i := o.find(table.active)
	var turn := int(table.turn)
	for k in o.size():
		i += 1
		if i >= o.size():
			i = 0
			turn += 1
		if not state(o[i]).get("dead", false):
			break
	if o[i] == table.active and turn == int(table.turn):
		turn += 1
	if table.active == pid and int(me.get("xt", 0)) > 0:
		# turno extra: vuelve a tocarle
		me["xt"] = int(me.xt) - 1
		set_table({"active": pid, "phase": 0, "turn": int(table.turn), "ext": int(table.get("ext", 0)) + 1})
		say("juega un turno extra.")
		return
	set_table({"active": o[i], "phase": 0, "turn": turn})
	say("pasa el turno a %s." % pname(o[i]))

func give_turn(p: String) -> void:
	set_table({"active": p, "phase": 0, "turn": int(table.turn) + (1 if p == table.active else 0)})
	say("da el turno a %s." % pname(p))
