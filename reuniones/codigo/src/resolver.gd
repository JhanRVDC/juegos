class_name Resolver
extends Node
## Hace lo que dice un trigger: lee el efecto en inglés, lo parte en pasos y los
## cumple en orden. Donde hay que elegir, pregunta. Lo que no entiende, lo enseña.

const KINDS := {"charge": "carga", "loyalty": "lealtad", "time": "tiempo", "shield": "escudo", "stun": "aturdimiento", "oil": "aceite", "lore": "saber", "faith": "fe", "egg": "huevo", "page": "página"}
const N := "(an?|one|two|three|four|five|six|seven|eight|nine|ten|\\d+|x|that many|that much|a number of|any number of)"

var t: Control
var src := {}
var cur := ""

# ---------------------------------------------------------------- habilidades y conjuros

const KEYLINE := "^(flashback|overload|kicker|multikicker|buyback|cycling|entwine|escalate|evoke|madness|suspend|foretell|spree|jump-start|storm|convoke|delve|cascade|replicate|retrace|splice|epic|rebound|split second|affinity|improvise|this spell costs|this spell can't|cast this spell only|if this spell)"

static func _lines(c: Dictionary) -> Array:
	if c.get("fd", false) or c.get("s", "") == "" and not c.has("x"):
		return []
	var n := str(c.get("n", "")).split(" // ")
	var nm := n[mini(int(c.get("f", 0)), n.size() - 1)].to_lower()
	var t := Combat.rx("\\([^)]*\\)").sub(Combat.text(c), "", true).replace(nm, "~")
	if nm.contains(","):
		t = t.replace(nm.split(",")[0], "~")
	t = Combat.rx("\\bthis (card|creature|artifact|enchantment|land|planeswalker|permanent|aura|equipment|vehicle|token|saga|spacecraft|spell)\\b").sub(t, "~", true)
	return Array(t.split("\n")).map(func(l): return l.strip_edges()).filter(func(l): return l != "")

## El texto tal como está impreso.
static func shown(c: Dictionary) -> String:
	return str((c.x if c.has("x") else Cards.face(c.get("s", ""), int(c.get("f", 0)))).get("text", ""))

## [{cost, eff, text, zone}] de lo que se puede activar. El maná de girar ya sale al girarla.
static func abilities(c: Dictionary) -> Array:
	var o: Array = []
	var low := _lines(c)
	var print_ := Array(shown(c).split("\n")).map(func(l): return Combat.rx("\\([^)]*\\)").sub(l, "", true).strip_edges()).filter(func(l): return l != "")
	for i in low.size():
		var l: String = low[i]
		var say: String = print_[i] if print_.size() == low.size() else l
		var m := Combat.rx("^equip(?: [a-z ]+)?(?:—| )(\\{.*\\}|[^{]*)\\.?$").search(l)
		if m:
			o.append({"cost": m.get_string(1), "eff": "equip", "text": say, "zone": "bf"})
			continue
		m = Combat.rx("^(?:[^:.]{1,30} — )?([^:\"]*): (.+)$").search(l)
		if m == null:
			continue
		var cost := m.get_string(1).strip_edges()
		var eff := m.get_string(2)
		if not Combat.rx("^[+−-]?(\\d+|x)$|\\{[^}]+\\}|sacrifice|discard|pay |remove |exile |tap |return |put ").search(cost):
			continue
		if eff.begins_with("add ") and cost.contains("{t}"):
			continue
		for k in range(i + 1, low.size()):
			if not low[k].begins_with("•"):
				break
			eff += " " + low[k]
		var zone := "bf"
		if cost.contains("discard ~"):
			zone = "hand"
		elif (cost + eff).contains("~ from your graveyard"):
			zone = "gy"
		o.append({"cost": cost, "eff": eff, "text": say, "zone": zone})
	return o

## Todo lo que hace un conjuro o instantáneo, seguido. Vacío si no lo es.
static func spell(c: Dictionary) -> String:
	var ty := str(Cards.db.get(c.get("s", ""), {}).get("type", "")).split(" // ")
	var k := ty[mini(int(c.get("f", 0)), ty.size() - 1)]
	if not (k.contains("Instant") or k.contains("Sorcery")):
		return ""
	var l := _lines(c).filter(func(x): return Combat.rx(KEYLINE).search(x) == null)
	return " ".join(l.map(func(x): return x if x.ends_with(".") or x.begins_with("•") or x.contains("—") else x + "."))

## Paga lo que cuesta activarla. Falso si no se puede.
func pay(c: Dictionary, a: Dictionary) -> bool:
	src = c
	var f := Game.find(c.u)
	if f.is_empty():
		return false
	var cost: String = a.cost
	var l := Combat.rx("^([+−-]?)(\\d+|x)$").search(cost)
	if l:
		var n := await number("¿Cuánto vale X?") if l.get_string(2) == "x" else int(l.get_string(2))
		if l.get_string(1) != "+":
			n = -n
		if n < 0 and int(f[2].get("c", {}).get("lealtad", 0)) < -n:
			t.show_toast("No le queda lealtad para eso")
			return false
		Game.say("activa %s (%s)." % [Game.tag(c), cost])
		if n != 0:
			Game.counter([c.u], "lealtad", n)
		return true
	if cost.contains("{t}") and f[2].t:
		t.show_toast("Ya está girada")
		return false
	Game.say("activa %s." % Game.tag(c))
	var mana := ""
	for m in Combat.rx("\\{([^}tqe]+)\\}").search_all(cost):
		mana += m.get_string(0)
	if mana != "":
		Game.mark()
		Purse.owe(mana, 0, c, Purse._mine().contains("less to activate") == false and not cost.contains("costs"))
		Game._commit()
	if cost.contains("{t}"):
		Game.edit([c.u], func(k): k.t = true)
		Game.act("tap")
	for p in Combat.rx("\\{[^}]+\\}").sub(cost, "", true).split(","):
		p = p.strip_edges()
		if p == "" or p == ".":
			continue
		var m := Combat.rx("^pay (\\d+) life").search(p)
		if m:
			Game.set_life(int(Game.me.life) - int(m.get_string(1)))
			continue
		m = Combat.rx("^remove (an?|one|two|three|four|five|six|\\d+|x) ([^ ]+) counters? from ~").search(p)
		if m:
			var kind: String = KINDS.get(m.get_string(2), m.get_string(2))
			var n: int = await number("¿Cuánto vale X?") if m.get_string(1) == "x" else int(Watch.NUM.get(m.get_string(1), int(m.get_string(1))))
			Game.counter([c.u], kind, -n)
			continue
		if p.begins_with("sacrifice ~"):
			Game.move([c.u], "gy", {"sac": true})
		elif p.begins_with("discard ~"):
			Game.move([c.u], "gy")
		elif p.begins_with("exile ~"):
			Game.move([c.u], "ex")
		elif not await run(c, p):
			t.show_toast("Falta esto, hazlo tú: %s" % p)
	return true

func _init(table: Control) -> void:
	t = table

# ---------------------------------------------------------------- leer

## [[qué, trozo que coincide, ...]] en el orden del texto, y lo que queda sin entender.
static func plan(eff: String) -> Dictionary:
	eff = Combat.rx("\\([^)]*\\)").sub(eff, "", true).strip_edges()
	eff = Combat.rx("\\b(on|sacrifice|return|untap|tap) (him|her)\\b").sub(eff, "$1 ~", true).replace(" and lose ", " and you lose ").replace("they lose ", "that player loses ").replace("they discard ", "that player discards ")
	var all: Array = []
	for r in [
		["cost", "(?:you may )?pay (\\{[^ .,]*\\}|\\d+ life)"],
		["own", "return (an?|two) ([a-z ]*?)(?: you control)? to (?:its|their) owner's hand"],
		["connive", "(?:~|it|that creature|target creature you control) connives?"],
		["amass", "amass (?:[a-z]+ )?" + N], ["discover", "(?:discover) (\\d+|x)"],
		["pumpall", "(each creature|creatures you control|other creatures you control|each creature you control)(?: with [^.,]*?)? (?:gains? ([a-z ,]+?) and )?gets? ([+-](?:\\d+|x))/([+-](?:\\d+|x))(?: and gains? ([a-z ,]+?))? until end of turn"],
		["hand", "put (?:an?|up to one|up to two) ([a-z ]*?)cards? from your hand onto the battlefield"],
		["handex", "exile (?:an?) ([a-z ,]*?)cards?(?: with [^.]*?)? from your hand"],
		["look", "look at the top (?:(card)|" + N + " cards) of your library"],
		["damagex", "deals damage equal to ([^.]*?) to (any target|each opponent|target [^.,]+|that player|you)"],
		["gainx", "(?:you )?gains? life equal to ([^.,]+)"], ["losex", "(you|each opponent|that player|target player|target opponent) loses? life equal to ([^.,]+)"],
		["topyard", "put target ([a-z ]*?)cards? from your graveyard on top of your library"],
		["draw", "(each player |target player |target opponent |each opponent |that player )?(?:you )?(?:may )?draws? " + N + " (?:additional )?cards?(?: for each ([^.,]+))?"],
		["drawx", "(?:you )?(?:may )?draws? cards equal to ([^.,]+)"],
		["lose", "(you|each opponent|each player|target player|target opponent|that player|defending player) loses? " + N + " life(?: for each ([^.,]+))?"],
		["gain", "(each player |target player )?(?:you )?(?:may )?gains? " + N + " life(?: for each ([^.,]+))?"],
		["damage", "deals? " + N + " damage to (any target|each opponent|each player|each creature|target [^.,]+|that player|you|defending player)"],
		["mill", "(each player |each opponent |target player |target opponent |that player )?(?:you )?(?:may )?mills? " + N + " cards?"],
		["scry", "scry " + N], ["surveil", "surveil " + N],
		["prolif", "proliferate"], ["clue", "investigate"],
		["copy", "creates? (?:a|" + N + ") tokens? that(?:'s| is|'re| are) (?:a )?cop(?:y|ies) of ([^.,]+)"],
		["token", "creates? " + N + " ([^.]*?) tokens?(?: for each ([^.,]+))?"],
		["count", "puts? " + N + " ([+-]\\d+/[+-]\\d+|[a-z]+) counters? on (each other [^.,]+|each [^.,]+|another target [^.,]+|(?:up to (?:one|two|three) )?target [^.,]+|~|it|that creature|a [^.,]+)(?: for each ([^.,]+))?"],
		["pump", "(~|it|that creature|creatures you control|each other [^.,]+?|other creatures you control|(?:another |up to one )?target [^.,]+?|equipped creature|enchanted creature) gets? ([+-](?:\\d+|x))/([+-](?:\\d+|x))(?: and gains? ([a-z ,]+?))? until end of turn"],
		["give", "(~|it|that creature|creatures you control|(?:another |up to one )?target [^.,]+?) gains? ([a-z ,]+?) until end of turn"],
		["zap", "(destroy|exile|gain control of|return|tap|untap) ((?:up to (?:one|two) )?(?:another )?target [^.,]+?)(?: to (its owner's hand|their owner's hand|your hand|the battlefield)(?: under your control)?| from your graveyard to (your hand|the battlefield)| until [^.]*)?(?=[.,]|$)"],
		["back", "return (~|it|this card)(?: from your graveyard)? to (your hand|its owner's hand|the battlefield)"],
		["wipe", "(destroy|exile) (?:all|each) creatures?(?=[.,]|$)"],
		["untap", "untap (~|it|all creatures you control|each creature you control|all lands you control)"],
		["tapme", "(?<!un)tap (~|it)(?=[.,]|$)"],
		["search", "search your library for ([^.,]+)"],
		["sac", "(each opponent|each player|target opponent|target player|that player|defending player)?(?:you )?(?: ?may )? ?sacrifices? (~|it|an?|another|two|three)( [^.,]+)?"],
		["discard", "(each opponent|each player|target opponent|target player|that player)?(?:you )?(?: ?may )? ?discards? " + N + " cards?"],
		["top", "exile the top (?:(card)|" + N + " cards) of your library"],
		["monarch", "becomes? the monarch"], ["energy", "(?:you )?gets? ((?:\\{e\\})+)"],
		["flip", "transform ~|convert ~"],
		["stop", "counter target ([a-z ,]*?)(?:spell|ability)(?: or [a-z ]*?ability)?"],
	]:
		for m in Combat.rx(r[1]).search_all(eff):
			all.append({"k": r[0], "a": m.get_start(), "b": m.get_end(), "m": m.strings})
	all.sort_custom(func(x, y): return x.a < y.a or x.a == y.a and x.b > y.b)
	var out: Array = []
	var end := -1
	for s in all:
		if s.a >= end:
			out.append(s)
			end = s.b
	# lo que ningún paso cubre
	var rest: Array = []
	var from := 0
	for cut in eff.split("."):
		var to: int = from + cut.length()
		if cut.strip_edges().length() > 6 and not out.any(func(s): return s.a < to and s.b > from) and not Combat.rx("only once each turn|^ ?then shuffle|shuffle").search(cut):
			rest.append(cut.strip_edges())
		from = to + 1
	return {"steps": out, "rest": rest, "eff": eff}

# ---------------------------------------------------------------- preguntar

## Espera a que se cierre la ventana. st.v trae la respuesta.
func _wait(v: Control, st: Dictionary) -> Variant:
	while is_instance_valid(v) and v.is_inside_tree() and not st.done:
		await get_tree().process_frame
	return st.get("v")

func number(title: String, now := 1) -> int:
	var v := UI.dialog(t, title, 420, false)
	var st := {"done": false, "v": 0}
	var n := SpinBox.new()
	n.max_value = 999
	n.value = now
	v.add_child(n)
	v.add_child(UI.button("Seguir", func():
		n.apply()
		st.v = int(n.value)
		st.done = true
		UI.close(v), true))
	return await _wait(v, st)

func player(title: String, foes := true) -> String:
	var l: Array = Game.players().filter(func(p): return not Game.state(p).get("dead", false) and (not foes or p != Game.pid))
	if l.size() <= 1:
		return l[0] if l.size() == 1 else ""
	var v := UI.dialog(t, title, 420, false)
	var st := {"done": false, "v": ""}
	for p in l:
		v.add_child(UI.button(Game.pname(p), func():
			st.v = p
			st.done = true
			UI.close(v)))
	v.add_child(UI.button("A nadie", func():
		st.done = true
		UI.close(v)))
	return await _wait(v, st)

## Elegir cartas de una lista de [jugador, carta].
func cards(title: String, l: Array, most := 1) -> Array:
	if l.is_empty():
		t.show_toast("No hay nada que elegir")
		return []
	var v := UI.dialog(t, title, 860, false)
	var st := {"done": false, "v": []}
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(860, 420 if l.size() > 6 else 215)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var g := HFlowContainer.new()
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	sc.add_child(g)
	for x in l:
		var b := Button.new()
		b.flat = true
		b.custom_minimum_size = Vector2(134, 134 * CardView.RATIO)
		g.add_child(b)
		var cv := CardView.new()
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(cv)
		cv.setup(x[1], x[0], "bf")
		cv.place(Vector2.ZERO, b.custom_minimum_size, 0, false)
		b.mouse_entered.connect(func(): t.preview(x[1]))
		b.pressed.connect(func():
			if st.v.has(x):
				st.v.erase(x)
			else:
				st.v.append(x)
			cv.selected = st.v.has(x)
			cv.over.queue_redraw()
			if st.v.size() >= most:
				st.done = true
				UI.close(v))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	if most > 1:
		h.add_child(UI.button("Listo", func():
			st.done = true
			UI.close(v), true))
	h.add_child(UI.button("Ninguna", func():
		st.v = []
		st.done = true
		UI.close(v)))
	return await _wait(v, st)

func _amount(w: String, each := "", title := "¿Cuántas?") -> int:
	var n: int = int(w) if w.is_valid_int() else int(Watch.NUM.get(w, 0))
	if n == 0:
		n = await number(title)
	if each != "":
		var k := 0
		var z := Combat.rx("^([a-z ]+?) you control$").search(each)
		if z:
			k = Watch._count(z.get_string(1))
		n *= await number("¿Cuántas veces? %s" % each, k)
	return n

## Permanentes que encajan con "target ...".
func _table(noun: String) -> Array:
	var c := noun.replace("up to one ", "").replace("up to two ", "").replace("target ", "")
	var f: Dictionary = Watch._filter(c, c)
	f.sub = []
	var out: Array = []
	for p in Game.players():
		for k in Game.state(p).get("zones", {}).get("bf", []):
			if Watch._fits(f, k, p, src) and not (c.contains("nonland") and Watch._types(k).contains("Land")) and not (c.contains("noncreature") and Game.is_creature(k)):
				out.append([p, k])
	return out

func _one(noun: String, title: String, most := 1) -> Array:
	return await cards(title, _table(noun), most)

func _who(w: String) -> Array:
	w = w.strip_edges()
	match w:
		"", "you":
			return [Game.pid]
		"each opponent":
			return t._opponents().filter(func(p): return not Game.state(p).get("dead", false))
		"each player":
			return Game.players().filter(func(p): return not Game.state(p).get("dead", false))
	var p := await player("¿A quién?", w != "target player")
	return [p] if p != "" else []

## Pide algo a otro jugador: la IA lo cumple sola; a una persona le sale el aviso.
func _send(p: String, d: Dictionary) -> void:
	if p == Game.pid:
		Game.obey(d)
	elif Game.is_bot(p):
		Game.tell(p, d)
	else:
		Game.tell(p, d.merged({"src": {"s": src.get("s", ""), "n": src.get("n", "")}}), "ask")

func _me() -> Array:
	return [src.u] if not Game.find(src.get("u", "")).is_empty() else []

## Las mías a las que se refiere el texto: ~, each creature, target...
func _mine(w: String, title: String) -> Array:
	if w in ["~", "it"]:
		return _me()
	if w in ["equipped creature", "enchanted creature"]:
		return [src.a] if src.has("a") else []
	if w.begins_with("each ") or w.contains("creatures you control"):
		var l: Array = Game.me.zones.bf.filter(Game.is_creature)
		if w.contains("other"):
			l = l.filter(func(c): return c.u != src.get("u", ""))
		return l.map(func(c): return c.u)
	return []

# ---------------------------------------------------------------- hacer

## eff: texto del efecto. Devuelve falso si no se ha entendido nada.
func run(card: Dictionary, eff: String) -> bool:
	src = card
	if eff == "equip":
		var to := await cards("¿A quién se lo equipas?", _table("creature you control"))
		if to.size() > 0:
			Game.attach([card.u], to[0][1].u)
		return true
	if eff.begins_with("add "):
		var got := Purse.made(eff)
		if got.size() > 0:
			Game.mark()
			Purse.earn(got)
			Game._commit()
			return true
	# "elige una": se pregunta antes de nada
	if eff.contains("•"):
		var opts: Array = Array(eff.split("•")).slice(1).map(func(x): return x.strip_edges())
		var head := eff.get_slice("•", 0)
		var most := opts.size() if Combat.rx("one or both|one or more|any number|up to").search(head) else (3 if head.contains("choose three") else (2 if head.contains("choose two") else 1))
		var good := true
		for i in most:
			var o := await _pick_one("Elige una" if most == 1 else "Elige una (%d de %d)" % [i + 1, most], opts, i > 0)
			if o == "":
				break
			good = await run(card, o) and good
			opts.erase(o)
		return good
	var p := plan(eff)
	if p.steps.is_empty():
		return false
	# "esto o lo otro": se pregunta cuál
	var clean: String = p.eff
	cur = clean
	var skip := -1
	for i in p.steps.size():
		var s: Dictionary = p.steps[i]
		if i <= skip:
			continue
		var alt: Array = [s]
		while i + alt.size() < p.steps.size():
			var nx: Dictionary = p.steps[i + alt.size()]
			if not clean.substr(alt[-1].b, nx.a - alt[-1].b).strip_edges() in ["or", ", or", "or you"]:
				break
			alt.append(nx)
		if alt.size() > 1:
			skip = i + alt.size() - 1
			var words: Array = alt.map(func(x): return clean.substr(x.a, x.b - x.a).strip_edges())
			var w := await _pick_one("Elige una", words, false)
			s = alt[maxi(0, words.find(w))]
		await _do(s.k, s.m)
		await get_tree().create_timer(0.12).timeout
	if p.rest.size() > 0:
		t.show_toast("Falta esto, hazlo tú: %s" % ". ".join(p.rest))
	return true

## Botones con textos de la carta. "" si no quiere más.
func _pick_one(title: String, opts: Array, stop: bool, end := "Ya está") -> String:
	var v := UI.dialog(t, title, 620, false)
	var st := {"done": false, "v": ""}
	for o in opts:
		var b := UI.button(o, func():
			st.v = o
			st.done = true
			UI.close(v))
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		v.add_child(b)
	if stop:
		v.add_child(UI.button(end, func():
			st.done = true
			UI.close(v), true))
	return await _wait(v, st)

func _do(k: String, m: PackedStringArray) -> void:
	match k:
		"own":
			var l := _table(m[2].strip_edges().trim_suffix("s") + " you control")
			var got := await cards("¿Cuál vuelve a la mano?", l, 2 if m[1] == "two" else 1)
			if got.size() > 0:
				Game.move(got.map(func(x): return x[1].u), "hand")
		"connive":
			Game.draw_cards(1)
			await get_tree().create_timer(0.2).timeout
			var got := await cards("¿Qué descartas?", Game.me.zones.hand.map(func(c): return [Game.pid, c]))
			if got.size() > 0:
				var land: bool = str(Cards.db.get(got[0][1].s, {}).get("type", "")).contains("Land")
				Game.move([got[0][1].u], "gy")
				if not land and _me().size() > 0:
					Game.counter(_me(), "+1/+1", 1)
		"amass":
			var n: int = await _amount(m[1])
			var army := func() -> Array: return Game.me.zones.bf.filter(func(c): return Watch._types(c).contains("Army"))
			if army.call().is_empty():
				await Game.add_token("", "Ejército", 1, {"n": "Ejército", "type": "Token Creature — Army", "text": "", "p": "0", "t": "0"})
			if army.call().size() > 0 and n > 0:
				Game.counter([army.call()[0].u], "+1/+1", n)
		"discover":
			var n: int = int(m[1]) if m[1].is_valid_int() else await number("¿Cuánto vale X?")
			t.dig("Descubrir %d" % n, func(k): return not t._land(k) and int(k.get("cmc", 0)) <= n)
		"pumpall":
			var x := 0
			if (m[3] + m[4]).contains("x"):
				x = await number("¿Cuánto vale X?", Watch._count("creatures"))
			var val := func(w: String) -> int: return (x if w.begins_with("+") else -x) if w.contains("x") else int(w)
			var kw: Array = Aura.KW.map(func(q): return q[0]).filter(func(q): return (m[2] + (m[5] if m.size() > 5 else "")).contains(q))
			var u := _mine("other creatures you control" if m[1].begins_with("other") else "creatures you control", "")
			if u.size() > 0:
				Game.grant(u, val.call(m[3]), val.call(m[4]), kw, false)
			if m[1] == "each creature":
				for q in _table("creature you don't control"):
					if val.call(m[4]) < 0:
						_hit([q], -val.call(m[4]))
		"hand", "handex":
			var ty: Array = Watch.TYPES.filter(func(x): return m[1].contains(x) and not m[1].contains("non" + x))
			var l: Array = Game.me.zones.hand.filter(func(c): return ty.is_empty() or ty.any(func(x): return str(Cards.db.get(c.s, {}).get("type", "")).to_lower().contains(x)))
			var got := await cards("¿Cuál pones en la mesa?" if k == "hand" else "¿Cuál exilias?", l.map(func(c): return [Game.pid, c]))
			if got.size() > 0:
				Game.move([got[0][1].u], "bf" if k == "hand" else "ex", {"put": true} if k == "hand" else {})
		"look":
			t.browse(Game.pid, "lib", 1 if m[1] == "card" else await _amount(m[2]))
			while t.browser.has("root") and is_instance_valid(t.browser.root) and not t.browser.root.is_queued_for_deletion():
				Game.seek_at = Game.now()
				await get_tree().process_frame
			Game.seek = ""
		"damagex":
			var n := await number("¿Cuánto daño? %s" % m[1])
			if n > 0:
				await _do("damage", PackedStringArray([m[0], str(n), m[2]]))
		"gainx", "losex":
			var n := await number("¿Cuántas vidas? %s" % m[m.size() - 1])
			if n > 0:
				for q in ([Game.pid] if k == "gainx" else await _who(m[1])):
					_send(q, {"act": "life", "n": n if k == "gainx" else -n})
		"topyard":
			var got := await cards("¿Cuál va encima de la biblioteca?", Game.me.zones.gy.filter(func(c): return Watch.TYPES.filter(func(x): return m[1].contains(x)).all(func(x): return str(Cards.db.get(c.s, {}).get("type", "")).to_lower().contains(x))).map(func(c): return [Game.pid, c]))
			if got.size() > 0:
				Game.move([got[0][1].u], "lib")
		"cost":
			t.show_toast("Acuérdate de pagar %s" % m[1])
		"draw", "mill", "gain", "lose", "discard":
			var pre := m[1].strip_edges()
			var n: int = await _amount(m[2], m[3] if m.size() > 3 else "")
			if n <= 0:
				return
			for q in await _who(pre):
				if k == "draw":
					_send(q, {"act": "draw", "n": n})
				elif k == "mill":
					_send(q, {"act": "mill", "n": n})
				elif k == "gain":
					_send(q, {"act": "life", "n": n})
				elif k == "lose":
					_send(q, {"act": "life", "n": -n})
				elif q == Game.pid:
					var l := await cards("¿Qué descartas? (%d)" % n, Game.me.zones.hand.map(func(c): return [Game.pid, c]), n)
					if l.size() > 0:
						Game.move(l.map(func(x): return x[1].u), "gy")
				else:
					_send(q, {"act": "discard", "n": n})
		"drawx":
			var n := await number("¿Cuántas cartas robas? %s" % m[1], Watch._count(m[1].get_slice("number of ", 1).replace(" you control", "")) if m[1].contains("number of") else 1)
			if n > 0:
				Game.draw_cards(n)
		"damage":
			var n: int = await _amount(m[1], "", "¿Cuánto daño?")
			var w := m[2]
			if w.begins_with("each creature"):
				for x in _table("creature"):
					if Combat.pt(x[1]).y <= n:
						_send(x[0], {"act": "gy", "u": [x[1].u]})
			elif w == "any target" or w.begins_with("target ") and w.contains("creature") or w.contains("planeswalker"):
				var l: Array = _table("creature" if w == "any target" else w)
				var q := ""
				if w == "any target":
					q = await _any(l, n)
				else:
					_hit(await cards("¿A cuál? (%d de daño)" % n, l), n)
				if q != "":
					_send(q, {"act": "life", "n": -n})
			else:
				for q in await _who(w):
					_send(q, {"act": "life", "n": -n})
		"scry", "surveil":
			var n: int = await _amount(m[1])
			var had: Array = t.get_children()
			t.peek(n, k == "surveil")
			for c in t.get_children():
				if not had.has(c) and c is ColorRect:
					while is_instance_valid(c) and not c.is_queued_for_deletion():
						await get_tree().process_frame
		"prolif":
			var l: Array = Game.me.zones.bf.filter(func(c): return c.get("c", {}).keys().any(func(x): return x != "-1/-1"))
			if l.is_empty():
				t.show_toast("No tienes contadores que proliferar")
				return
			Game.edit(l.map(func(c): return c.u), func(c):
				for x in c.c.keys():
					if x != "-1/-1":
						c.c[x] = int(c.c[x]) + 1, "prolifera: %s.")
			Game.act("counter", l.size())
		"clue":
			await _token("clue", 1)
		"token":
			var n: int = await _amount(m[1], m[3] if m.size() > 3 else "")
			if n > 0:
				await _token(m[2], n)
		"copy":
			var n: int = maxi(1, int(Watch.NUM.get(m[1], 1)) if m[1] != "" else 1)
			if m[2] in ["~", "it"]:
				Game.copy_card(src, n)
			else:
				var l := await _one(m[2] if m[2].contains("target") else "permanent", "¿De cuál haces la copia?")
				if l.size() > 0:
					Game.copy_card(l[0][1], n)
		"count":
			var n: int = await _amount(m[1], m[4] if m.size() > 4 else "", "¿Cuántos contadores?")
			var kind: String = KINDS.get(m[2], m[2])
			var u := _mine(m[3], "")
			if u.is_empty() and not m[3] in ["~", "it"]:
				var l := await _one(m[3].trim_prefix("a "), "¿A cuál?", 1 + int(m[3].contains("two")) + 2 * int(m[3].contains("three")))
				for x in l:
					if x[0] == Game.pid:
						u.append(x[1].u)
					else:
						_send(x[0], {"act": "count", "u": [x[1].u], "kind": kind, "n": n})
			if u.size() > 0 and n > 0:
				Game.counter(u, kind, n)
		"pump", "give":
			var kw: Array = Aura.KW.map(func(x): return x[0]).filter(func(x): return (m[4] if k == "pump" and m.size() > 4 else (m[2] if k == "give" else "")).contains(x))
			if kw.has("double strike"):
				kw.erase("first strike")
			var p := 0
			var q := 0
			if k == "pump":
				var x := 0
				if m[2].contains("x") or m[3].contains("x"):
					x = await number("¿Cuánto vale X?")
				p = int(m[2]) if not m[2].contains("x") else (x if m[2].begins_with("+") else -x)
				q = int(m[3]) if not m[3].contains("x") else (x if m[3].begins_with("+") else -x)
			elif kw.is_empty():
				return
			var u := _mine(m[1], "")
			if u.is_empty() and not m[1] in ["~", "it"]:
				var l := await _one(m[1] if m[1].contains("target") else "creature you control", "¿A cuál?")
				if l.size() > 0:
					if l[0][0] == Game.pid:
						u = [l[0][1].u]
					elif q < 0:
						_hit(l, -q)
			if u.size() > 0:
				Game.grant(u, p, q, kw, false)
		"zap":
			await _zap(m)
		"back":
			if not Game.find(src.get("u", "")).is_empty():
				Game.move([src.u], "bf" if m[2] == "the battlefield" else "hand", {"put": true} if m[2] == "the battlefield" else {})
		"wipe":
			for q in Game.players():
				_send(q, {"act": "wipe", "to_ex": m[1] == "exile"})
		"untap":
			var u: Array = _me() if m[1] in ["~", "it"] else Game.me.zones.bf.filter(func(c): return Watch._types(c).contains("Land") if m[1].contains("land") else Game.is_creature(c)).map(func(c): return c.u)
			Game.edit(u, func(c): c.t = false, "endereza %s.")
			Game.act("tap", u.size())
		"tapme":
			Game.edit(_me(), func(c): c.t = true, "gira %s.")
			Game.act("tap")
		"search":
			Game.seek = cur
			Game.seek_at = Game.now()
			t.browse(Game.pid, "lib", 0, Combat.rx("\\b(land|forest|plains|island|swamp|mountain)").search(m[1]) != null)
			while t.browser.has("root") and is_instance_valid(t.browser.root) and not t.browser.root.is_queued_for_deletion():
				await get_tree().process_frame
		"sac":
			var pre := m[1].strip_edges()
			if m[2] in ["~", "it"]:
				Game.move(_me(), "gy", {"sac": true})
				return
			for q in await _who(pre):
				if q != Game.pid:
					_send(q, {"act": "sac", "n": 1})
					continue
				var l: Array = _table((m[3] if m.size() > 3 and m[3] != "" else "creature").strip_edges().trim_suffix("s") + " you control").filter(func(x): return m[2] != "another" or x[1].u != src.get("u", ""))
				var got := await cards("¿Qué sacrificas?", l, int(Watch.NUM.get(m[2], 1)))
				if got.size() > 0:
					Game.move(got.map(func(x): return x[1].u), "gy", {"sac": true})
		"top":
			Game.top_to(1 if m[1] == "card" else await _amount(m[2]), "ex")
		"monarch":
			Game.set_me({"monarch": true})
			Game.act("stat")
			Game.say("es el monarca.")
		"energy":
			for i in m[1].count("{e}"):
				Game.stat("energy", 1)
		"stop":
			var l: Array = Game.stack_all().filter(func(e): return e.u != src.get("u", "")).map(func(e): return [e.p, e])
			l.reverse()
			Game.set_hold(true)
			var got := await cards("¿Qué contrarrestas?", l)
			Game.set_hold(false)
			if got.size() > 0:
				Game.say("contrarresta %s." % Game.tag(got[0][1]))
				if got[0][0] == Game.pid:
					Game.obey({"act": "counter", "id": got[0][1].id})
				else:
					_send(got[0][0], {"act": "counter", "id": got[0][1].id, "n": 1})
		"flip":
			if _me().size() > 0:
				t._transform(_me())

func _hit(l: Array, n: int) -> void:
	for x in l:
		if Combat.pt(x[1]).y <= n and not Combat.has(x[1], "indestructible"):
			_send(x[0], {"act": "gy", "u": [x[1].u]})
		else:
			Game.say("hace %d de daño a %s." % [n, Game.tag(x[1])])

## "Any target": un jugador o una criatura.
func _any(l: Array, n: int) -> String:
	var v := UI.dialog(t, "¿A quién? (%d de daño)" % n, 420, false)
	var st := {"done": false, "v": ""}
	for p in Game.players().filter(func(x): return x != Game.pid and not Game.state(x).get("dead", false)):
		v.add_child(UI.button(Game.pname(p), func():
			st.v = p
			st.done = true
			UI.close(v)))
	v.add_child(UI.button("A una criatura...", func():
		st.v = "@"
		st.done = true
		UI.close(v)))
	v.add_child(UI.button("A nadie", func():
		st.done = true
		UI.close(v)))
	var r: String = await _wait(v, st)
	if r == "@":
		_hit(await cards("¿A cuál? (%d de daño)" % n, l), n)
		return ""
	return r

func _zap(m: PackedStringArray) -> void:
	var verb := m[1]
	var noun := m[2]
	var most := 2 if noun.contains("two") else 1
	var yard: bool = m[0].contains("from your graveyard") or noun.contains("graveyard")
	if yard:
		var bare := noun.replace("target ", "").replace(" card", "")
		var types: Array = Watch.TYPES.filter(func(x): return bare.contains(x) and not bare.contains("non" + x))
		var l: Array = Game.me.zones.gy.filter(func(c): return types.is_empty() or types.any(func(x): return str(Cards.db.get(c.s, {}).get("type", "")).to_lower().contains(x)))
		var got := await cards("¿Cuál vuelve del cementerio?" if verb == "return" else "¿Cuál?", l.map(func(c): return [Game.pid, c]), most)
		if got.size() > 0:
			var ids: Array = got.map(func(x): return x[1].u)
			if verb == "exile":
				Game.move(ids, "ex")
			elif m[0].contains("battlefield"):
				Game.move(ids, "bf", {"put": true})
			else:
				Game.move(ids, "hand")
		return
	var what: String = {"destroy": "¿Cuál destruyes?", "exile": "¿Cuál exilias?", "gain control of": "¿Cuál controlas?", "return": "¿Cuál vuelve a la mano?", "tap": "¿Cuál giras?", "untap": "¿Cuál enderezas?"}[verb]
	for x in await _one(noun, what, most):
		var act: String = {"destroy": "gy", "exile": "ex", "gain control of": "take", "return": "hand", "tap": "tap", "untap": "tap"}[verb]
		if act == "tap" and bool(x[1].t) == (verb == "tap"):
			continue
		if act == "take":
			if x[0] != Game.pid:
				_send(x[0], {"act": "take", "u": [x[1].u], "who": Game.pid})
		else:
			_send(x[0], {"act": act, "u": [x[1].u]})

func _token(what: String, n: int) -> void:
	var tapped := what.contains("tapped")
	var had: Array = Game.me.zones.bf.map(func(c): return c.u)
	var done := false
	for tk in Cards.db.get(src.get("s", ""), {}).get("tk", []):
		if what.contains(str(tk.n).to_lower()) or (what.contains("creature") and str(tk.type).contains("Creature") and Cards.db.get(src.s, {}).get("tk", []).size() == 1):
			await Game.add_token(tk.id, tk.n, n)
			done = true
			break
	if not done:
		var m := Combat.rx("(\\d+|x)/(\\d+|x)").search(what)
		var x := {"n": "Ficha", "type": "Token Artifact", "text": "", "p": "", "t": ""}
		for k in [["treasure", "Tesoro", "Treasure"], ["clue", "Pista", "Clue"], ["food", "Comida", "Food"], ["blood", "Sangre", "Blood"], ["map", "Mapa", "Map"], ["powerstone", "Piedra de poder", "Powerstone"]]:
			if what.contains(k[0]):
				x.n = k[1]
				x.type = "Token Artifact " + k[2]
		if m:
			var v := [m.get_string(1), m.get_string(2)]
			if v.has("x"):
				var q := str(await number("¿Cuánto vale X?"))
				v = v.map(func(y): return q if y == "x" else y)
			var nm: String = Combat.rx("(\\d+/\\d+|x/x|\\b(white|blue|black|red|green|colorless|and|artifact|creature|tapped|legendary|attacking)\\b)").sub(what, "", true).strip_edges().capitalize()
			x = {"n": nm if nm != "" else "Ficha", "type": "Token Creature " + nm, "text": "", "p": v[0], "t": v[1]}
		await Game.add_token("", x.n, n, x)
	if tapped:
		Game.edit(Game.me.zones.bf.filter(func(c): return not had.has(c.u)).map(func(c): return c.u), func(c): c.t = true)
