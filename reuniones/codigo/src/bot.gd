extends "res://src/game.gd"
## Rival de la IA. Juega con el mismo código que una persona: su mano no la ve
## nadie y a los demás les pide las cosas, no se las cambia.

class Deaf:
	func reset() -> void: pass
	func happened(_a, _b) -> void: pass
	func table_moved() -> void: pass
	func snapshot() -> Dictionary: return {}
	func restore(_a) -> void: pass

const WORDS := {"a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7}
const WUBRG := ["W", "U", "B", "R", "G"]

var level := 3
var sharp := 0.7            # lo fino que juega, de 0 a 1
var came := {}              # carta -> turno en que entró
var busy := false
var waiting := {}           # a quién espera -> desde cuándo
var hits: Array = []        # atacantes contra mí sin resolver
var hit_from := ""
var hit_in := false         # ¿ha llegado a haber combate con este ataque?
var hit_at := 0.0
var turn_done := ""
var fires := 0
var idle := 0.0

func setup(r: Dictionary, bracket: int) -> void:
	level = bracket
	sharp = [0.35, 0.35, 0.5, 0.75, 0.95, 1.0][bracket]
	pid = "ia" + new_id()
	profile.name = r.name
	W = Deaf.new()
	_blank()
	set_deck(r.deck)
	me.mode = "manual"
	me["ai"] = true
	me.ready = true
	asked.connect(_order)
	game_started.connect(_opening)

## Para seguir la partida si se cierra el programa de quien lo puso.
func pack() -> Dictionary:
	return {"pid": pid, "me": me, "sid": sid, "ev_n": ev_n, "ev_log": ev_log, "rx": rx, "uid_n": uid_n, "level": level, "deck": deck}

func unpack(q: Dictionary, t: Dictionary) -> void:
	setup({"name": q.me.name, "deck": q.deck}, int(q.level))
	pid = q.pid
	me = q.me
	sid = q.sid
	ev_n = int(q.ev_n)
	ev_log = q.ev_log
	rx = q.rx
	uid_n = int(q.uid_n)
	table = t.duplicate(true)
	_last_turn = _turn_key()

func _ready() -> void:
	pass
func _tx(m: Dictionary) -> void:
	Net.from_peer(pid, m)
func save_profile() -> void:
	pass
func _write_save() -> void:
	pass
func _notification(_w: int) -> void:
	pass

func pause(t: float) -> void:
	var end := now() + t * Net.pace
	await get_tree().process_frame
	while now() < end or Net.paused or not Net.local and Game.stack_all().any(func(e): return e.p != pid):
		await get_tree().process_frame

func foes() -> Array:
	return table.order.filter(func(p): return p != pid and others.has(p) and not others[p].dead)

func bf() -> Array:
	return me.zones.bf

func kind(c: Dictionary) -> String:
	return str(c.x.get("type", "")) if c.has("x") else str(Cards.db.get(c.s, {}).get("type", "")).split(" // ")[0]

# ---------------------------------------------------------------- mano inicial

func _opening() -> void:
	came = {}
	waiting = {}
	hits = []
	turn_done = ""
	for i in 2:
		var l: int = me.zones.hand.filter(func(c): return kind(c).contains("Land")).size()
		if l >= 2 and l <= 5:
			break
		mulligan()
	if int(me.get("mull", 0)) > 1 and me.get("mull_gid", "") == me.gid:
		var h: Array = me.zones.hand.duplicate()
		h.sort_custom(func(a, b): return float(Cards.db.get(a.s, {}).get("cmc", 0)) > float(Cards.db.get(b.s, {}).get("cmc", 0)))
		move([h[0].u], "lib", {"bottom": true, "quiet": true})

# ---------------------------------------------------------------- maná

## [{u, col:[...], n, gone}] de lo que puedo girar ahora.
func sources() -> Array:
	var o: Array = []
	for c in bf():
		if c.t:
			continue
		var ty := kind(c)
		var t := Combat.text(c)
		if c.has("x") and ty.contains("Treasure") or str(c.n) == "Treasure":
			o.append({"u": c.u, "col": WUBRG, "n": 1, "gone": true})
			continue
		if ty.contains("Creature") and int(came.get(c.u, -1)) == _tn() and not Combat.has(c, "haste"):
			continue
		var col := {}
		var n := 0
		for m in Combat.rx("\\{t\\}: add ([^.\\n]*)").search_all(t):
			var a: String = m.get_string(1)
			var k := 1
			if a.contains("any color") or a.contains("any one color") or a.contains("any type") or a.contains("any combination"):
				for w in WUBRG:
					col[w] = true
				k = int(WORDS.get(a.split(" ")[0], 1))
			else:
				var sy := Combat.rx("\\{([wubrgc])\\}").search_all(a)
				for q in sy:
					col[q.get_string(1).to_upper()] = true
				k = 1 if a.contains(" or ") else maxi(1, sy.size())
			n = maxi(n, k)
		if n == 0 and ty.contains("Land"):
			for b in [["Plains", "W"], ["Island", "U"], ["Swamp", "B"], ["Mountain", "R"], ["Forest", "G"]]:
				if ty.contains(b[0]):
					col[b[1]] = true
					n = 1
		if n > 0:
			o.append({"u": c.u, "col": col.keys(), "n": n, "gone": false})
	o.sort_custom(func(a, b): return a.col.size() < b.col.size() if a.gone == b.gone else b.gone)
	return o

func _tn() -> int:
	return int(table.turn)

## Qué giraría para pagar ese coste; null si no llega.
func pay_plan(cost: String, more := 0):
	var pips: Array = []
	var gen := more
	for m in Combat.rx("\\{([^}]+)\\}").search_all(cost.split(" // ")[0]):
		var s := m.get_string(1)
		if s.is_valid_int():
			gen += int(s)
		elif s == "X":
			gen += 1
		elif s.contains("/"):
			if s.begins_with("2/"):
				gen += 2
			else:
				pips.append(Array(s.split("/")).filter(func(q): return q != "P"))
		elif s in WUBRG or s == "C":
			pips.append([s])
		else:
			gen += 1
	pips.sort_custom(func(a, b): return a.size() < b.size())
	var src := sources()
	var use: Array = []
	var extra := 0
	for p in pips:
		var got = null
		for s in src:
			if s.col.any(func(x): return x in p):
				got = s
				break
		if got == null:
			return null
		src.erase(got)
		use.append(got)
		extra += got.n - 1
	gen -= extra
	src.sort_custom(func(a, b): return a.n > b.n if a.n != b.n else a.col.size() < b.col.size())
	for s in src:
		if gen <= 0:
			break
		use.append(s)
		gen -= s.n
	return null if gen > 0 else use

func pay(use: Array) -> void:
	var t: Array = use.filter(func(s): return not s.gone).map(func(s): return s.u)
	if t.size() > 0:
		edit(t, func(c): c.t = true)
	var g: Array = use.filter(func(s): return s.gone).map(func(s): return s.u)
	if g.size() > 0:
		move(g, "gy", {"quiet": true})

# ---------------------------------------------------------------- turno

func _process(d: float) -> void:
	super(d)
	if not in_game() or Net.paused:
		return
	if not me.dead and (int(me.life) <= 0 or int(me.poison) >= 10 or me.cd.values().any(func(v): return int(v) >= 21)):
		concede()
		return
	# un ataque solo hace daño si de verdad hay fase de combate
	if hits.size() > 0 and int(table.phase) == 4 and not hit_in:
		hit_in = true
		hit_at = maxf(hit_at, now() - 0.5)
	if hits.size() > 0 and table.active != hit_from and others.has(hit_from) and not hit_in:
		hits = []
	if hits.size() > 0 and hit_in and int(table.phase) != 4 and now() - hit_at > 0.4 * Net.pace:
		_defend()
	if busy or table.active != pid:
		idle = now()
		return
	# si dos cambios de turno se pisan, nadie se queda parado
	if (me.dead or turn_done == _turn_key()) and now() - idle > 2.5:
		idle = now()
		pass_turn()
		return
	if me.dead:
		return
	if table.active == pid and turn_done != _turn_key():
		turn_done = _turn_key()
		_turn()

func alive() -> bool:
	return is_inside_tree() and in_game() and table.active == pid and not me.dead

func _turn() -> void:
	busy = true
	fires = 0
	await pause(0.7)
	if alive():
		untap_all()
		await _go(1)
		await _triggers("at the beginning of your upkeep, ")
	if alive():
		await _go(2)
		if not (table.order.size() == 2 and _tn() == 1 and table.order[0] == pid):
			draw_cards(1)
	if alive():
		await _go(3)
		await _main()
	if alive() and foes().size() > 0:
		await _attack()
	if alive():
		await _go(5)
		await _main()
	if alive():
		await _go(6)
		await _triggers("at the beginning of your end step, ")
		while me.zones.hand.size() > Rules.max_hand(self):
			var h: Array = me.zones.hand.duplicate()
			h.sort_custom(func(a, b): return _want(a) < _want(b))
			move([h[0].u], "gy")
		await pause(0.5)
	busy = false
	if alive():
		pass_turn()

func _go(i: int) -> void:
	set_phase(i)
	await pause(0.45)

func _want(c: Dictionary) -> float:
	if kind(c).contains("Land"):
		return 0.5 if bf().filter(func(k): return kind(k).contains("Land")).size() > 6 else 5.0
	return Combat.worth(c)

func _main() -> void:
	await _land()
	for guard in 14:
		if not alive() or foes().is_empty():
			return
		var best := {}
		var plan: Array = []
		var top := 0.0
		for c in me.zones.hand + me.zones.cmd:
			var s := _score(c)
			if s <= top:
				continue
			if Rules.forbids(self, c, "cmd" if me.zones.cmd.has(c) else "hand") != "":
				continue
			var p = pay_plan(str(Cards.db.get(c.s, {}).get("mana", "")), int(me.tax.get(c.u, 0)) * 2)
			if p != null:
				top = s
				best = c
				plan = p
		if best.is_empty() or randf() > 0.72 + sharp * 0.28 and guard > 0:
			break
		pay(plan)
		await _cast(best)
		await pause(1.1)
		await _land()
	await _walkers()
	await _equip()
	var gone: Array = bf().filter(func(c): return is_creature(c) and Combat.pt(c, bf()).y <= 0)
	if gone.size() > 0:
		move(gone.map(func(c): return c.u), "gy")

func _score(c: Dictionary) -> float:
	var ty := kind(c)
	var k: Dictionary = Cards.db.get(c.s, {})
	if ty == "" or ty.contains("Land"):
		return -1.0
	var t := Combat.text(c)
	if ty.contains("Instant") or ty.contains("Sorcery"):
		var fx := effects(t)
		if fx.is_empty() or not fx.any(_useful):
			return -1.0
		return float(k.cmc) + (2.0 if fx.any(func(e): return e[0] in ["zap", "wipe", "ramp"]) else 0.5)
	if ty.contains("Aura"):
		return float(k.cmc) + 0.5 if _aura_host(c) != "" else -1.0
	if ty.contains("Creature") and str(k.mana).contains("{X}"):
		return 0.2
	var s := float(k.cmc) + 1.0
	if t.contains("{t}: add") or t.contains("land card") and t.contains("battlefield"):
		s += 6.0 - mini(6, _tn())
	if c.get("cm", false):
		s += 2.5
	return s

func _land() -> void:
	if not alive() or came.get("land", "") == _turn_key():
		return
	var l: Array = me.zones.hand.filter(func(c): return kind(c).contains("Land"))
	if l.is_empty():
		return
	var have := {}
	for s in bf():
		for x in Cards.db.get(s.s, {}).get("ci", []):
			have[x] = true
	var lw := {}
	for q in l:
		lw[q.u] = _land_worth(q, have)
	l.sort_custom(func(a, b): return lw[a.u] > lw[b.u])
	var c: Dictionary = l[0]
	came["land"] = _turn_key()
	var t := Combat.text(c)
	move([c.u], "bf", {"cast": true})
	if Combat.rx("enters (the battlefield )?tapped").search(t) and not t.contains("unless") and not t.contains("you may pay"):
		edit([c.u], func(k): k.t = true)
	if t.contains("search your library for") and t.contains("sacrifice"):
		await pause(0.5)
		move([c.u], "gy", {"sac": true})
		_fetch(1, true, t.contains("tapped"))
	await _triggers("landfall — whenever a land you control enters, ")
	await _triggers("whenever a land you control enters, ")
	await pause(0.5)

func _land_worth(c: Dictionary, have: Dictionary) -> float:
	var v := 1.0 + randf() * 0.2
	for x in Cards.db.get(c.s, {}).get("ci", []):
		if not have.has(x):
			v += 2.0
	if Combat.text(c).contains("any color"):
		v += 2.5
	return v

func _cast(c: Dictionary) -> void:
	var ty := kind(c)
	var t := Combat.text(c)
	if me.zones.cmd.any(func(k): return k.u == c.u):
		me.tax[c.u] = int(me.tax.get(c.u, 0)) + 1
	if ty.contains("Instant") or ty.contains("Sorcery"):
		move([c.u], "ex" if t.contains("exile " + str(c.n).to_lower()) else "gy", {"quiet": true, "spell": true})
		say("lanza %s." % tag(c))
		sig({"e": "cast", "cards": [_pub(c)]})
		if not await _settled(c.u):
			return
		await _run(effects(t), c)
	elif ty.contains("Aura"):
		var h := _aura_host(c)
		if h != "":
			attach([c.u], h)
	else:
		move([c.u], "bf", {"cast": true})
		came[c.u] = _tn()
		if not await _settled(c.u):
			return
		var m := Combat.rx("when(?:ever)? [^.\\n]*? enters(?: the battlefield)?(?: or [^,\\n]*)?, ([^\\n]*)").search(t)
		var nm := str(c.n).split(" // ")[0].to_lower()
		if m and (Combat.rx("^when(ever)? this ").search(m.get_string(0)) or m.get_string(0).contains(nm) or m.get_string(0).contains(nm.split(",")[0])):
			await _run(effects(m.get_string(1)), c)
		if ty.contains("Creature"):
			await _entered(c.u)
	await _triggers("whenever you cast a%s spell, " % (" creature" if ty.contains("Creature") else "n instant or sorcery" if ty.contains("Instant") or ty.contains("Sorcery") else ""))

## Deja tiempo a que respondan. Falso si la han contrarrestado.
func _settled(u: String) -> bool:
	await pause(0.3)
	for e in me.get("stack", []):
		if e.u == u:
			return await resolved(e.id)
	return true

func _entered(_u: String) -> void:
	for q in ["a creature you control", "another creature you control", "one or more creatures you control", "a creature", "another creature"]:
		await _triggers("whenever %s enters, " % q)

func _aura_host(c: Dictionary) -> String:
	var t := Combat.text(c)
	if not t.contains("enchant creature"):
		return ""
	if t.contains("can't attack") or t.contains("loses all abilities") or t.contains("gets -"):
		var q := _target("creature", false)
		return "" if q.is_empty() else q[1].u
	var l: Array = bf().filter(is_creature)
	l.sort_custom(func(a, b): return Combat.worth(a) > Combat.worth(b))
	return "" if l.is_empty() else l[0].u

func _walkers() -> void:
	for c in bf().duplicate():
		if alive() and kind(c).contains("Planeswalker") and not find(c.u).is_empty():
			var m := Combat.rx("(?:^|\\n)\\+(\\d+): ([^\\n]*)").search(Combat.text(c))
			if m and came.get("w" + c.u, -1) != _tn():
				came["w" + c.u] = _tn()
				counter([c.u], "lealtad", int(m.get_string(1)))
				say("usa el +%s de %s." % [m.get_string(1), tag(c)])
				await _run(effects(m.get_string(2)), c)
				await pause(0.8)

func _equip() -> void:
	for c in bf().duplicate():
		if not alive() or not kind(c).contains("Equipment") or c.get("a", "") != "" and find(c.a).size() > 0:
			continue
		var m := Combat.rx("equip (\\{[^\\n ]*\\})").search(Combat.text(c))
		var l: Array = bf().filter(is_creature)
		if m == null or l.is_empty():
			continue
		var p = pay_plan(m.get_string(1).to_upper())
		if p == null:
			continue
		l.sort_custom(func(a, b): return Combat.worth(a) > Combat.worth(b))
		pay(p)
		attach([c.u], l[0].u)
		await pause(0.8)

## Habilidades disparadas propias con ese comienzo.
func _triggers(start: String) -> void:
	for c in bf().duplicate():
		var t := Combat.text(c)
		var i := t.find(start)
		if i >= 0 and fires < 14 and is_inside_tree():
			var fx := effects(t.substr(i + start.length()).split("\n")[0])
			if fx.any(_useful):
				fires += 1
				await _run(fx, c)
				await pause(0.4)

# ---------------------------------------------------------------- lo que hacen las cartas

func _n(w: String) -> int:
	return int(w) if w.is_valid_int() else int(WORDS.get(w, 0))

## Lee un texto en inglés y saca lo que la IA sabe hacer: [[qué, ...]]
func effects(t: String) -> Array:
	var o: Array = []
	t = Combat.rx("\\([^)]*\\)").sub(t, "", true)
	if t.contains("choose one") and t.contains("•"):
		var best: Array = []
		for p in t.split("•").slice(1):
			var f := effects(p)
			if f.any(_useful) and f.size() > best.size():
				best = f
		return best
	var m := Combat.rx("(destroy|exile) (all|each) ([^.\\n]*)").search(t)
	if m and (m.get_string(3).contains("creature") or m.get_string(3).contains("nonland permanent")):
		o.append(["wipe", m.get_string(1) == "exile", m.get_string(3).contains("nonland")])
	m = Combat.rx("(destroy|exile|gain control of) target ([^.,\\n]*)").search(t)
	if m and not m.get_string(2).contains("graveyard") and not m.get_string(2).contains("spell") and not m.get_string(2).contains("you control") or m and m.get_string(2).contains("don't control"):
		o.append(["zap", {"destroy": "gy", "exile": "ex", "gain control of": "take"}[m.get_string(1)], m.get_string(2)])
	m = Combat.rx("return target ([^.\\n]*) to its owner's hand").search(t)
	if m and not m.get_string(1).contains("graveyard") and not m.get_string(1).contains("spell"):
		o.append(["zap", "hand", m.get_string(1)])
	m = Combat.rx("deals (\\d+) damage to (any target|target creature|target player|target opponent|each opponent|each creature|each player)").search(t)
	if m:
		o.append(["burn", int(m.get_string(1)), m.get_string(2)])
	m = Combat.rx("search your library for ([^.\\n]*?)(?:land|plains|island|swamp|mountain|forest)[^.\\n]*(battlefield|hand)").search(t)
	if m:
		var two: bool = m.get_string(1).contains("two")
		o.append(["ramp", 2 if two else 1, m.get_string(2) == "battlefield"])
	elif Combat.rx("search your library for an? [^.\\n]*card").search(t) and not t.contains("search your library for a card named"):
		var w := Combat.rx("search your library for an? ([^.\\n]*?) ?card").search(t)
		o.append(["tutor", w.get_string(1) if w else ""])
	m = Combat.rx("(?:^|you |\\. |, |then |and |may )draws? (a|an|one|two|three|four|five|six|seven|\\d+) (?:additional )?cards?").search(t)
	if m:
		o.append(["draw", mini(7, _n(m.get_string(1)))])
	m = Combat.rx("create (a|one|two|three|four|five|six|\\d+) ([^.\\n]*?) tokens?").search(t)
	if m:
		o.append(["token", mini(12, _n(m.get_string(1))), m.get_string(2), m.get_string(0)])
	m = Combat.rx("gain (\\d+) life").search(t)
	if m:
		o.append(["life", int(m.get_string(1))])
	m = Combat.rx("each opponent loses (\\d+) life").search(t)
	if m:
		o.append(["drain", int(m.get_string(1))])
	m = Combat.rx("each opponent (discards|sacrifices) (a|an|one|two) ").search(t)
	if m:
		o.append(["each", "discard" if m.get_string(1) == "discards" else "sac"])
	m = Combat.rx("put (a|one|two|three|four|five|\\d+) \\+1/\\+1 counters? on").search(t)
	if m:
		o.append(["grow", _n(m.get_string(1)), t.contains("on each creature you control")])
	if Combat.rx("return target creature card from your graveyard to (the battlefield|your hand)").search(t):
		o.append(["raise", t.contains("to the battlefield")])
	return o

func _useful(e: Array) -> bool:
	match e[0]:
		"zap":
			return not _target(e[2], true).is_empty()
		"wipe":
			var mine := 0.0
			var theirs := 0.0
			for c in bf():
				if is_creature(c):
					mine += Combat.worth(c)
			for p in foes():
				for c in others[p].zones.bf:
					if is_creature(c):
						theirs = maxf(theirs, theirs * 0.4 + Combat.worth(c))
			return theirs > mine + 5.0
		"raise":
			return me.zones.gy.any(is_creature)
		"grow":
			return bf().any(is_creature)
		"burn":
			return foes().size() > 0
		"life":
			return true
	return true

## Mejor carta rival que encaja: [pid, carta] o []
func _target(what: String, big: bool) -> Array:
	var out: Array = []
	var top := 2.4 if big else 1.0
	var mean := 0.0
	for p in foes():
		mean += _threat(p) / foes().size()
	for p in foes():
		for c in others[p].zones.bf:
			var ty := kind(c)
			if ty == "" or Combat.has(c, "hexproof") or Combat.has(c, "shroud"):
				continue
			var land: bool = ty.contains("Land") and not ty.contains("Creature")
			var good := false
			for w in ["creature", "artifact", "enchantment", "planeswalker"]:
				if what.contains(w) and not what.contains("non" + w) and ty.to_lower().contains(w):
					good = true
			if what.contains("permanent"):
				good = not (what.contains("nonland") and land)
			var v := Combat.worth(c) * clampf(_threat(p) / maxf(1.0, mean), 0.75, 1.3) + randf() * (1.2 - sharp)
			if good and not land and v > top:
				top = v
				out = [p, c]
	return out

func _ask_foe(p: String, d: Dictionary, src: Dictionary) -> void:
	waiting[p] = true
	tell(p, d.merged({"src": {"s": src.get("s", ""), "n": src.get("n", "")}}), "ask")
	var t := now()
	while is_inside_tree() and waiting.has(p) and in_game():
		await get_tree().process_frame
		if is_bot(p) and now() - t > 6.0:
			waiting.erase(p)

func _run(fx: Array, src: Dictionary) -> void:
	for e in fx:
		if not in_game() or not is_inside_tree():
			return
		match e[0]:
			"draw":
				draw_cards(e[1])
			"life":
				set_life(int(me.life) + e[1])
			"drain":
				for p in foes():
					await _ask_foe(p, {"act": "life", "n": -e[1]}, src)
			"each":
				for p in foes():
					await _ask_foe(p, {"act": e[1], "n": 1}, src)
			"zap":
				var q := _target(e[2], true)
				if q.is_empty():
					continue
				point(src.u, q[1].u)
				await _ask_foe(q[0], {"act": e[1], "u": [q[1].u], "who": pid}, src)
			"burn":
				var kill := []
				if e[2] in ["any target", "target creature"]:
					for p in foes():
						for c in others[p].zones.bf:
							if is_creature(c) and Combat.pt(c, others[p].zones.bf).y <= e[1] and Combat.worth(c) > 2.5 and (kill.is_empty() or Combat.worth(c) > Combat.worth(kill[1])):
								kill = [p, c]
				if kill.size() > 0:
					point(src.u, kill[1].u)
					await _ask_foe(kill[0], {"act": "gy", "u": [kill[1].u]}, src)
				elif e[2] == "each creature":
					pass
				elif e[2] != "target creature":
					var l: Array = foes()
					l.sort_custom(func(a, b): return (int(others[a].life) <= e[1]) if (int(others[a].life) <= e[1]) != (int(others[b].life) <= e[1]) else _threat(a) > _threat(b))
					for p in (l if e[2].begins_with("each") else l.slice(0, 1)):
						await _ask_foe(p, {"act": "life", "n": -e[1]}, src)
			"wipe":
				for p in foes():
					await _ask_foe(p, {"act": "wipe", "to_ex": e[1], "all": e[2]}, src)
				obey({"act": "wipe", "to_ex": e[1], "all": e[2]})
			"ramp":
				_fetch(e[1], e[2], true)
			"tutor":
				var l: Array = me.zones.lib.filter(func(c): return _fits_word(c, e[1]) and not kind(c).contains("Land"))
				l.sort_custom(func(a, b): return Combat.worth(a) > Combat.worth(b))
				if l.size() > 0:
					move([l[randi() % mini(l.size(), 1 + int((1.0 - sharp) * 12))].u], "hand", {"quiet": true})
					say("busca una carta en su biblioteca.")
				_shuffle(me.zones.lib)
			"token":
				await _make(e, src)
			"grow":
				var l: Array = bf().filter(is_creature)
				l.sort_custom(func(a, b): return Combat.worth(a) > Combat.worth(b))
				if l.size() > 0:
					counter(l.map(func(c): return c.u) if e[2] else [l[0].u], "+1/+1", e[1])
			"raise":
				var l: Array = me.zones.gy.filter(is_creature)
				l.sort_custom(func(a, b): return Combat.worth(a) > Combat.worth(b))
				if l.size() > 0:
					move([l[0].u], "bf" if e[1] else "hand")
					came[l[0].u] = _tn()

func _fits_word(c: Dictionary, w: String) -> bool:
	for k in ["creature", "artifact", "enchantment", "instant", "sorcery", "planeswalker"]:
		if w.contains(k):
			return kind(c).to_lower().contains(k) or w.contains(" or ")
	return true

func _fetch(n: int, table_: bool, tapped: bool) -> void:
	for i in n:
		var l: Array = me.zones.lib.filter(func(c): return kind(c).contains("Basic"))
		if l.is_empty():
			l = me.zones.lib.filter(func(c): return kind(c).contains("Land"))
		if l.is_empty():
			break
		var c: Dictionary = l.pick_random()
		move([c.u], "bf" if table_ else "hand", {"put": true, "tapped": tapped} if table_ else {})
	_shuffle(me.zones.lib)

func _make(e: Array, src: Dictionary) -> void:
	var what: String = e[2]
	for tk in Cards.db.get(src.get("s", ""), {}).get("tk", []):
		var words: String = (tk.n + " " + tk.type).to_lower()
		if what.contains(str(tk.n).to_lower()) or words.contains("creature") and what.contains("creature"):
			await add_token(tk.id, tk.n, e[1])
			for c in bf().slice(-e[1]):
				came[c.u] = _tn()
			return
	var m := Combat.rx("(\\d+)/(\\d+)").search(what)
	var x := {"n": "Ficha", "type": "Token Artifact", "text": "", "p": "", "t": ""}
	if m:
		var nm: String = Combat.rx("(\\d+/\\d+|white|blue|black|red|green|colorless|and|artifact|creature|tapped|legendary)").sub(what, "", true).strip_edges().capitalize()
		x = {"n": nm if nm != "" else "Ficha", "type": "Token Creature", "text": e[3].get_slice("with ", 1) if e[3].contains("with ") else "", "p": m.get_string(1), "t": m.get_string(2)}
	elif what.contains("treasure"):
		x = {"n": "Tesoro", "type": "Token Artifact Treasure", "text": "", "p": "", "t": ""}
	else:
		x.n = what.capitalize()
	await add_token("", x.n, e[1], x)
	for c in bf().slice(-e[1]):
		came[c.u] = _tn()

# ---------------------------------------------------------------- combate

func _can_attack(c: Dictionary) -> bool:
	return is_creature(c) and not c.t and not c.has("a") and not Combat.has(c, "defender") and not Extra.barred(c, "attack") and (int(came.get(c.u, -1)) != _tn() or Combat.has(c, "haste")) and Combat.pt(c, bf()).x > 0

## Lo peligroso que parece cada uno: su mesa, su mano y lo sobrado que va de vida.
func _threat(p: String) -> float:
	var s: Dictionary = others[p]
	var v := 2.0
	for c in s.zones.bf:
		v += Combat.worth(c) * (1.0 if is_creature(c) else 0.6)
	return v + int(s.get("n_hand", 0)) * 0.5 + maxf(0, int(s.life) - 25) * 0.15

## Ataques que ha recibido cada uno desde mi turno anterior, vengan de quien vengan.
var beaten := {}

func _attack() -> void:
	await _go(4)
	var can: Array = bf().filter(_can_attack)
	if can.is_empty():
		return
	var best := ""
	var plan: Array = []
	var top := 0.0
	var mean := 0.0
	for p in foes():
		mean += _threat(p) / foes().size()
	for p in foes():
		var fee := Rules.toll(self, p)
		if fee > 0 and pay_plan("{%d}" % fee) == null:
			continue
		var b: Array = others[p].zones.bf
		var walls: Array = b.filter(func(c): return is_creature(c) and not c.t)
		var go: Array = []
		var dmg := 0
		var all := 0
		for a in can:
			var pw := Combat.pt(a, bf()).x
			all += pw
			var bad := 0.0
			for w in walls:
				if Combat.can_block(w, a):
					var r := Combat.resolve([[a, w]], bf(), b)
					bad = maxf(bad, (Combat.worth(a) if r.da.size() > 0 else 0.0) - (Combat.worth(w) * 0.8 if r.db.size() > 0 else 0.0))
			if bad <= 0.3 + randf() * (1.3 - sharp) * 1.5:
				go.append(a)
				dmg += pw
		var life := int(others[p].life)
		if all >= life and can.size() > walls.size():
			go = can.duplicate()
			dmg = all + 100
		var kill: bool = dmg >= life
		# va a por quien más asusta, no a por el más flojo, y no se ceban todas con el mismo
		var rel := clampf(_threat(p) / maxf(1.0, mean), 0.3, 2.5)
		var v := (4.0 + dmg) * pow(rel, 1.4) * pow(0.55, int(beaten.get(p, 0))) * randf_range(0.75, 1.25)
		if kill:
			v = 100.0 + rel * 10.0
		elif foes().size() > 1 and rel < 0.6 and int(table.turn) < 7 and randf() < 0.7:
			continue
		if go.size() > 0 and v > top:
			top = v
			best = p
			plan = go
	beaten = {}
	if plan.is_empty():
		return
	var cost := Rules.toll(self, best)
	if cost > 0:
		# paga por las que pueda, de la más fuerte a la más floja
		plan.sort_custom(func(a, b): return Combat.pt(a, bf()).x > Combat.pt(b, bf()).x)
		while plan.size() > 0 and pay_plan("{%d}" % (cost * plan.size())) == null:
			plan.pop_back()
		if plan.is_empty():
			return
		pay(pay_plan("{%d}" % (cost * plan.size())))
		say("paga %d por atacar." % (cost * plan.size()))
	# con poca vida se guarda a alguien en casa
	if int(me.life) < 14 and top < 100 and plan.size() > 1:
		plan.sort_custom(func(a, b): return Combat.pt(a, bf()).y < Combat.pt(b, bf()).y)
		plan = plan.slice(0, ceili(plan.size() / 2.0))
	var u: Array = plan.map(func(c): return c.u)
	var stay: Array = plan.filter(func(c): return Combat.has(c, "vigilance")).map(func(c): return c.u)
	attack(u, best)
	if stay.size() > 0:
		edit(stay, func(c): c.t = false)
	_flush()
	for c in plan:
		var m := Combat.rx("whenever [^.,\\n]* attacks, ([^\\n]*)").search(Combat.text(c))
		if m and fires < 14:
			fires += 1
			await _run(effects(m.get_string(1)), c)
	await _ask_foe(best, {"act": "attack", "u": u}, plan[0])
	await pause(0.6)

## Alguien me ha atacado: bloqueo, hago las cuentas y le digo qué se le muere.
func _defend() -> void:
	var from := hit_from
	var ids := hits
	hits = []
	hit_in = false
	if not others.has(from):
		return
	var ab: Array = others[from].zones.bf
	var atk: Array = ab.filter(func(c): return ids.has(c.u))
	if atk.is_empty():
		return
	var mine: Array = bf().filter(is_creature)
	var how := Combat.choose(atk, ab, mine, bf(), int(me.life), sharp)
	var pairs: Array = []
	var txt: Array = []
	for a in atk:
		var b: Dictionary = how.get(a.u, {})
		pairs.append([a, b])
		if not b.is_empty():
			txt.append("%s con %s" % [tag(a), tag(b)])
	var r := Combat.resolve(pairs, ab, bf())
	say(("bloquea " + ", ".join(txt) + "." if txt.size() > 0 else "no bloquea.") + (" Recibe %d de daño." % r.dmg if r.dmg > 0 else ""))
	if r.dmg > 0:
		set_life(int(me.life) - r.dmg)
	if r.poison > 0:
		stat("poison", r.poison)
	for u in r.cmd:
		commander_damage(u, r.cmd[u])
	if r.db.size() > 0:
		move(r.db, "gy")
	var held: Array = pairs.filter(func(q): return not q[1].is_empty()).map(func(q): return q[0].u)
	if held.size() > 0:
		tell(from, {"act": "blocked", "u": held}, "ask")
	if r.ha.size() > 0:
		tell(from, {"act": "hurt", "u": r.ha}, "ask")
	if r.gain > 0:
		tell(from, {"act": "life", "n": r.gain, "ok": true}, "ask")
	if r.da.size() > 0:
		tell(from, {"act": "gy", "u": r.da, "why": "Mueren al ser bloqueadas", "src": {"s": "", "n": ""}}, "ask")

# ---------------------------------------------------------------- lo que me dicen

func do_eff(e: Dictionary) -> void:
	var t := str(e.eff)
	var lose := Combat.rx(" or you lose (\\d+) life$").search(t)
	if lose:
		# con vidas de sobra, las paga; si no, suelta lo otro
		if int(me.life) - int(lose.get_string(1)) > 12:
			obey({"act": "life", "n": -int(lose.get_string(1))})
			return
		t = t.replace(lose.get_string(0), "")
	var fx := effects(t)
	if fx.size() > 0:
		_run(fx, e.get("src", {}))
	elif t.contains("sacrifice"):
		obey({"act": "sac"})
	elif t.contains("discard"):
		obey({"act": "discard", "n": 1})

func _event(from: String, e: Dictionary) -> void:
	super(from, e)
	if e.t == "quiz" and e.to == pid:
		_answer(from, e)
	if e.t == "sig" and e.s.get("e", "") == "attack" and from != pid:
		var hit := str(e.s.get("to", ""))
		beaten[hit] = int(beaten.get(hit, 0)) + 1
	if e.t == "sig" and e.s.get("e", "") == "attack" and e.s.get("to", "") == pid and not is_bot(from):
		if hit_from != from:
			hits = []
		hit_from = from
		hit_at = now()
		for c in e.s.cards:
			if not hits.has(c.u):
				hits.append(c.u)

## Me preguntan si pago o si giro algo para evitar lo que hace la carta de otro.
func _answer(from: String, e: Dictionary) -> void:
	await get_tree().create_timer(.5).timeout
	var yes := false
	match str(e.what):
		"pay":
			var cost := str(e.cost)
			if cost.ends_with(" life"):
				yes = int(me.life) - int(cost) > 25
				if yes:
					obey({"act": "life", "n": -int(cost)})
			else:
				var use = pay_plan(cost.to_upper())
				# solo si le sobra: en su turno prefiere guardarse el maná para jugar
				yes = use != null and (sources().size() - use.size() >= 3 or table.active != pid or int(table.phase) >= 5)
				if yes:
					pay(use)
		"tap":
			var f := find(str(e.u))
			if not f.is_empty() and f[0] == "bf" and not f[2].get("t", false):
				var foe := 0
				for c in others.get(from, {}).get("zones", {}).get("bf", []):
					if is_creature(c):
						foe += maxi(0, Combat.pt(c, others[from].zones.bf).x)
				# la deja derecha si le hace falta para bloquear, o si da maná
				yes = is_creature(f[2]) and foe * 3 < int(me.life)
				if yes:
					edit([f[2].u], func(c): c.t = true)
					say("gira %s." % tag(f[2]))
	event({"t": "quizr", "to": from, "id": e.id, "v": yes})

func _order(from: String, e: Dictionary) -> void:
	match e.t:
		"done":
			waiting.erase(from)
		"do":
			obey(e)
		"ask":
			if e.act == "attack":
				hit_from = from
				hits = e.u
				_defend()
			else:
				obey(e)
			tell(from, {}, "done")
