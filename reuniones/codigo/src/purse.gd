class_name Purse
extends RefCounted
## Maná flotante y lo que queda por pagar.
## Girar una fuente suma maná; lanzar algo lo gasta. Si falta, se queda apuntado
## y lo que se gire después va a pagarlo. Si nadie lo paga, se avisa a la mesa.

const ORDER := "WUBRGC"
const ANY := "WUBRG"
const GRACE := 25.0
const NUM := {"a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "ten": 10}
# formas de lanzar algo sin pagar justo su coste
const OTHER := "without paying|rather than pay|less to cast|convoke|delve|improvise|affinity for|undaunted|assist|evoke|dash|blitz|bargain|spectacle|surge|prowl|madness|suspend|foretell|plot |emerge|bestow|mutate|sneak|ninjutsu|warp|impending|disguise|morph|offering|waterbend|miracle|overload"

static var since := {}       # lo que se debe -> desde cuándo
static var seen := ""        # turno y fase de la última vez
static var cast_text := ""   # lo lanzado este turno, por si deja enderezar o jugar más tierras
static var cast_turn := ""
static var hand_n := 0       # maná apuntado a mano, para decirlo una vez
static var hand_at := 0.0

static func pool() -> Dictionary:
	if not Game.me.has("pool"):
		Game.me["pool"] = {}
	return Game.me.pool

static func owed() -> Array:
	if not Game.me.has("owe"):
		Game.me["owe"] = []
	return Game.me.owe

static func total(p: Dictionary) -> int:
	var n := 0
	for k in p:
		n += int(p[k])
	return n

static func keys() -> Array:
	var o: Array = []
	var p := pool()
	for k in p:
		for i in int(p[k]):
			o.append(k)
	return o

static func _put(l: Array) -> void:
	var p := {}
	for k in l:
		p[k] = int(p.get(k, 0)) + 1
	Game.me["pool"] = p

static func _key(cols: Dictionary) -> String:
	var o := ""
	for c in ORDER:
		if cols.has(c):
			o += c
	return o

# ---------------------------------------------------------------- de dónde sale

## Lo que da un texto como "add {g}{g}" o "add one mana of any color": ["G", "G"]
static func made(a: String) -> Array:
	if a.contains("devotion to that color"):
		var top := []
		for w in Watch.COLORS:
			var v := More.value("your devotion to " + w, {})
			if v > top.size():
				top = range(v).map(func(_i): return Watch.COLORS[w])
		return top
	var many := Combat.rx("(?:an amount of|x|that much) (?:\\{[wubrgc]\\}|mana)[^.]*?(?:equal to|where x is) ([^.]+)").search(a)
	if many:
		var one := Combat.rx("(?:an amount of|x) \\{([wubrgc])\\}").search(a)
		var o: Array = []
		for i in maxi(0, More.value(many.get_string(1), {})):
			o.append(one.get_string(1).to_upper() if one else ANY)
		return o
	if a.begins_with("for each color among"):
		var has := {}
		for c in Game.me.zones.bf:
			for k in Watch._colors(c):
				has[k] = true
		return has.keys()
	var n := 1
	var each := Combat.rx("for each ([^.,]+)").search(a)
	if each:
		n = Watch._count(each.get_string(1).replace(" you control", ""))
	if a.contains("commander's color identity") or a.contains("any color") or a.contains("any one color") or a.contains("any type") or a.contains("chosen color") or a.contains("any combination") or a.contains("that color") or a.contains("could produce"):
		var key := ANY
		if a.contains("commander's color identity"):
			var ci := {}
			for c in Game.me.get("ci", []):
				ci[c] = true
			key = _key(ci) if ci.size() > 0 else "C"
		var o: Array = []
		var w := Combat.rx("(?:add )?(an?|one|two|three|four|five|six|seven|ten) (?:additional )?mana").search(a)
		for i in n * int(NUM.get(w.get_string(1), 1) if w else 1):
			o.append(key)
		return o
	var sy: Array = Combat.rx("\\{([wubrgcs])\\}").search_all(a).map(func(m): return m.get_string(1).to_upper().replace("S", "C"))
	if sy.is_empty():
		return []
	if a.contains(" or "):
		var cols := {}
		for s in sy:
			cols[s] = true
		return [_key(cols)]
	var o: Array = []
	for i in n:
		o.append_array(sy)
	return o

## Qué maná da girar esta carta: {get, cost, gone} o vacío.
static func source(c: Dictionary) -> Dictionary:
	var l := options(c)
	if l.is_empty():
		return {}
	if force >= 0 and force < l.size():
		return l[force]
	# la que más deja, de las que se pueden pagar ahora
	var best: Dictionary = {}
	var top := -999
	for o in l:
		var d := parse(o.cost)
		var v: int = (o.get.size() - d.gen - d.pips.size()) * 10 - int(o.get("life", 0)) - (100 if o.gone else 0)
		if o.cost != "" and int(solve(d, keys()).miss) > 0:
			v -= 200
		if v > top:
			top = v
			best = o
	return best

static var force := -1   # la opción elegida en el menú de la carta

## Todas las formas de sacar maná girando esta carta: [{get, cost, life, gone, pain}]
static func options(c: Dictionary) -> Array:
	if c.get("fd", false):
		return []
	var ty := Watch._types(c)
	if ty.contains("Treasure") or str(c.n) in ["Treasure", "Tesoro"]:
		return [{"get": [ANY], "cost": "", "gone": true}]
	var t := Lands.text(c)
	var o: Array = []
	var cols := {}
	var sore := {}   # colores que solo salen perdiendo vida
	for m in Combat.rx("(?:^|\\n)([^\\n:]*?)\\{t\\}([^\\n:]*): (?:choose a color\\. )?(?:add )?((?<=add )[^.\\n]*|for each color among[^.\\n]*)([^\\n]*)").search_all(t):
		var before := m.get_string(1) + m.get_string(2)
		var pay := ""
		for s in Combat.rx("\\{[^}t]+\\}").search_all(before):
			pay += s.get_string(0).to_upper()
		var got := made(m.get_string(3))
		# las de Urza dan más si están las tres
		var urza := Combat.rx("if you control an urza's ([a-z-]+) and an urza's ([a-z-]+), add ((?:\\{c\\})+) instead").search(m.get_string(4))
		if urza and [1, 2].all(func(k): return Game.me.zones.bf.any(func(q): return Watch._types(q).to_lower().contains(urza.get_string(k)))):
			got = made(urza.get_string(3))
		if got.is_empty():
			continue
		var life := 0
		var lm := Combat.rx("pay (\\d+) life").search(before)
		if lm == null:
			lm = Combat.rx("deals (\\d+) damage to you").search(m.get_string(4))
		if lm:
			life = int(lm.get_string(1))
		var gone: bool = before.contains("sacrifice")
		if pay == "" and got.size() == 1 and not gone:
			for k in got[0]:
				if life > 0:
					sore[k] = life
				else:
					cols[k] = true
			continue
		o.append({"life": life, "get": got, "cost": pay, "gone": gone})
	if cols.size() > 0:
		# con salida gratis y otra que duele: la "p" marca que usar el color cuesta vida
		var hurts: bool = sore.keys().any(func(k): return not cols.has(k))
		o.push_front({"get": [_key(cols.merged(sore)) + ("p" if hurts else "")], "cost": "", "gone": false, "free": _key(cols)})
	elif sore.size() > 0:
		o.push_front({"get": [_key(sore)], "cost": "", "gone": false, "life": sore.values()[0]})
	var tapd := Combat.rx("becomes tapped, (?:it|this land) deals (\\d+) damage to you").search(t)
	for e in Lands.all():
		if e.k == "only" and ty.contains("Land"):
			o = [{"get": [e.v], "cost": "", "gone": false}]
	if tapd:
		for x in o:
			x["life"] = int(tapd.get_string(1))
	return o

## Maná que entra: primero paga lo que se debe.
static func earn(l: Array) -> void:
	var left: Array = []
	for k in l:
		var rest: Array = [k]
		for d in owed():
			if rest.is_empty():
				break
			var s := solve(d, d.got + rest)
			if int(s.miss) < int(d.miss):
				d.got = s.used
				d.miss = s.miss
				_hurt(int(s.sting) - int(d.get("sting", 0)))
				d["sting"] = s.sting
				rest = s.rest
		left.append_array(rest)
	Game.me["owe"] = owed().filter(func(d): return int(d.miss) > 0)
	_put(keys() + left)

## Lo que añaden cartas como Crypt Ghast o Mirari's Wake al girar otra para maná.
static func _extra(c: Dictionary, got: Array) -> Array:
	var o: Array = []
	var ty := Watch._types(c).to_lower()
	for p in Game.players():
		for q in Game.state(p).get("zones", {}).get("bf", []):
			var tx := Combat.text(q)
			if not tx.contains("for mana") and not tx.contains("for {c}"):
				continue
			for m in Combat.rx("whenever (you|a player) taps? an? ([a-z ]+?) for (?:mana|\\{c\\})[^,]*, (?:that player )?adds? ([^.]*)").search_all(tx):
				if m.get_string(1) == "you" and p != Game.pid:
					continue
				var w := m.get_string(2)
				if w.begins_with("nonland") and ty.contains("land") or w == "permanent" and not got.has("C"):
					continue
				if not w.contains("permanent") and not ty.contains(w):
					continue
				o.append_array([got[0]] if m.get_string(3).contains("any type") else made("add " + m.get_string(3)))
	return o

static func tapped(c: Dictionary) -> void:
	var s := source(c)
	force = -1
	if s.is_empty():
		return
	if s.gone and Game.me.mode != "manual" and not Watch._types(c).contains("Treasure"):
		eaten.append(c.u)
	var got: Array = s.get
	for q in Game.me.zones.bf:
		if q.get("a", "") == c.u:
			var m := Combat.rx("tapped for mana, its controller adds an additional ([^.]*)").search(Combat.text(q))
			if m:
				got = got + made(m.get_string(1))
	got = got + _extra(c, got)
	c["mp"] = [got, Game._turn_key(), int(s.get("life", 0))]
	Watch._fire("tapmana", Game.pid, {"c": c})
	_hurt(int(s.get("life", 0)))
	if s.cost != "":
		owe(s.cost, 0, c, true)
	earn(got)

## Se endereza a mano: si su maná seguía sin gastar, se retira. Devuelve si ya se había gastado.
static func untapped(c: Dictionary) -> bool:
	if not c.has("mp"):
		return false
	var mp: Array = c.mp
	c.erase("mp")
	if mp[1] != Game._turn_key():
		return false
	var have := keys()
	var spent := false
	for k in mp[0]:
		if have.has(k):
			have.erase(k)
			continue
		var back := false
		for d in owed():
			if d.got.has(k):
				d.got.erase(k)
				var s := solve(d, d.got)
				d.got = s.used
				d.miss = s.miss
				back = true
				break
		if not back:
			spent = true
	_put(have)
	if not spent and mp.size() > 2:
		_hurt(-int(mp[2]))
	return spent

# ---------------------------------------------------------------- pagar

static func parse(cost: String) -> Dictionary:
	var o := {"pips": [], "gen": 0, "x": 0}
	for m in Combat.rx("\\{([^}]+)\\}").search_all(cost.to_upper().split(" // ")[0]):
		var s := m.get_string(1)
		if s.is_valid_int():
			o.gen += int(s)
		elif s == "X":
			o.x += 1
		elif s.contains("P"):
			pass   # se puede pagar con vida
		elif s.begins_with("2/"):
			o.pips.append(ORDER)
		elif s.contains("/"):
			o.pips.append(s.replace("/", ""))
		elif s.length() == 1 and ORDER.contains(s):
			o.pips.append(s)
		elif s == "S":
			o.gen += 1
	return o

## Reparte ese maná para pagar: {used, rest, miss}
static func solve(d: Dictionary, have: Array) -> Dictionary:
	var l := have.duplicate()
	l.sort_custom(func(a, b):
		if a.ends_with("p") != b.ends_with("p"):
			return b.ends_with("p")
		return a.length() < b.length() if a.length() != b.length() else a == "C" and b != "C")
	var who := {}   # maná -> símbolo que paga
	for i in d.pips.size():
		_match(i, d.pips, l, who, {})
	var used: Array = []
	var rest: Array = []
	var gen := int(d.gen)
	for i in l.size():
		if who.has(i):
			used.append(l[i])
		elif gen > 0:
			gen -= 1
			used.append(l[i])
		else:
			rest.append(l[i])
	# las tierras que duelen solo quitan vida si se usa su color
	var sting := 0
	for i in who:
		if l[i].ends_with("p") and d.pips[who[i]] != "C":
			sting += 1
	return {"used": used, "rest": rest, "miss": d.pips.size() - who.size() + gen, "sting": sting}

static func _match(i: int, pips: Array, l: Array, who: Dictionary, tried: Dictionary) -> bool:
	for k in l.size():
		if tried.has(k) or not _fits(l[k], pips[i]):
			continue
		tried[k] = true
		if not who.has(k) or _match(who[k], pips, l, who, tried):
			who[k] = i
			return true
	return false

static func _fits(mana: String, pip: String) -> bool:
	if pip != "C" and Extra.any_mana():
		return true
	for c in mana:
		if pip.contains(c):
			return true
	return false

## Cobra un coste. Lo que falte queda apuntado, salvo que se pueda pagar de otra forma.
static func owe(cost: String, more: int, c: Dictionary, sure: bool) -> void:
	var d := parse(cost)
	d.gen = maxi(0, d.gen + more)
	if auto():
		_tap_for(d, c)
	var s := solve(d, keys())
	var rest: Array = s.rest
	if d.x > 0:
		rest = []   # la X se lleva todo lo que se haya girado
	_put(rest)
	_hurt(int(s.sting))
	if int(s.miss) > 0 and sure:
		owed().append({"id": Game._uid(), "n": c.n, "s": c.get("s", ""), "pips": d.pips, "gen": d.gen, "got": s.used, "miss": s.miss, "sting": s.sting})

static func auto() -> bool:
	return Game.me.get("mode", "") == "auto"

static var chosen = null    # con qué ha dicho el jugador que paga: [uids], o null
static var eaten: Array = []   # tesoros gastados al pagar
static var alt = null      # otro coste en vez del suyo: "{1}{U}", "" gratis, o null
static var plus := ""      # lo que se paga de más (estímulo...)
static var other := false     # esta vez se paga de otra forma

## Lo que se podría girar: [[carta, maná], ...]. "all" añade criaturas y tesoros.
static func sources(what: Dictionary, all: bool) -> Array:
	var l: Array = []
	for c in Game.me.zones.bf:
		if c.t or c.u == what.get("u", ""):
			continue
		var s := source(c)
		if not s.is_empty() and s.cost == "" and (all or not s.gone and not Game.is_creature(c)) and (not s.gone or Watch._types(c).contains("Treasure")):
			l.append([c, s.get])
	return l

static func _sum(l: Array) -> Array:
	var o := keys()
	for x in l:
		o.append_array(x[1])
	return o

## Quita las que sobran: primero tesoros y criaturas, luego las que valen para más colores.
static func _trim(d: Dictionary, from: Array, big: bool) -> Array:
	var l := from.duplicate()
	l.sort_custom(func(a, b):
		var x := 2 if Watch._types(a[0]).contains("Treasure") else (1 if Game.is_creature(a[0]) else 0)
		var y := 2 if Watch._types(b[0]).contains("Treasure") else (1 if Game.is_creature(b[0]) else 0)
		if x != y:
			return x > y
		if big and a[1].size() != b[1].size():
			return a[1].size() > b[1].size()
		if a[1][0].length() != b[1][0].length():
			return a[1][0].length() > b[1][0].length()
		return a[1].size() < b[1].size())
	for x in l.duplicate():
		var less: Array = l.filter(func(q): return q != x)
		if int(solve(d, _sum(less)).miss) == 0:
			l = less
	return l

## Lo justo para pagar esto, o vacío si no llega.
static func suggest(d: Dictionary, what: Dictionary) -> Array:
	for all in [false, true]:
		var l := sources(what, all)
		if int(solve(d, _sum(l)).miss) > 0:
			continue
		# se prueban dos órdenes y gana el que menos maná desperdicia
		var best: Array = []
		var least := 999
		for big in [false, true]:
			var q := _trim(d, l, big)
			var waste: int = solve(d, _sum(q)).rest.size() * 100 + q.size()
			if waste < least:
				least = waste
				best = q
		l = best
		return l
	return []

## Lo que se abarata sola: "cuesta {X} menos, donde X es...", afinidad... -1 si no se sabe.
static func _own_off(c: Dictionary) -> int:
	var t := Combat.text(c)
	var n := 0
	var m := Combat.rx("costs? \\{x\\} less to cast, where x is ([^.\\n]+)").search(t)
	if m:
		return More.value(m.get_string(1), c)
	for q in Combat.rx("(?:this spell|~) costs? \\{(\\d+)\\} less to cast for each ([^.\\n]+)").search_all(t):
		var v := More.value("the number of " + q.get_string(2), c)
		if v < 0:
			return -1
		n += v * int(q.get_string(1))
	for q in Combat.rx("affinity for ([a-z ]+)").search_all(t):
		n += maxi(0, More.value("the number of " + q.get_string(1).strip_edges() + " you control", c))
	for q in Combat.rx("(?:this spell|~) costs? \\{(\\d+)\\} less to cast if ([^.\\n]+)").search_all(t):
		var h = Watch.known(q.get_string(2))
		if h == null:
			return -1
		n += int(q.get_string(1)) if h else 0
	return n

## Lo que cuesta lanzar esta carta ahora, con impuesto y rebajas.
static func price(c: Dictionary, from: String) -> Dictionary:
	var k: Dictionary = Cards.db.get(c.get("s", ""), {})
	var cost := str(k.get("mana", ""))
	if cost == "" and float(k.get("cmc", 0)) > 0:
		cost = "{%d}" % int(k.cmc)
	if alt != null:
		cost = str(alt)
	var d := parse(cost + plus)
	var tax := maxi(int(Game.me.tax.get(c.u, 0)), int(Game.me.get("cc", {}).get(c.u, 0))) * 2 if from == "cmd" else 0
	d.gen = maxi(0, d.gen + _more_for(c, from) + tax - _off(c) - maxi(0, _own_off(c)))
	return d

static func _tap_for(d: Dictionary, what: Dictionary) -> void:
	var l: Array = []
	if chosen != null:
		l = Game.me.zones.bf.filter(func(c): return chosen.has(c.u) and not c.t)
		chosen = null
	elif int(solve(d, keys()).miss) > 0:
		l = suggest(d, what).filter(func(x): return not Watch._types(x[0]).contains("Treasure") and not Game.is_creature(x[0])).map(func(x): return x[0])
	for c in l:
		tapped(c)
		c.t = true
		if Watch._types(c).contains("Treasure") and not eaten.has(c.u):
			eaten.append(c.u)

static func _mine() -> String:
	return "\n".join(Game.me.zones.bf.map(func(c): return Combat.text(c)))

## Lo que encarecen los permanentes de la mesa a esta carta (Thalia, Defense Grid, Aura of Silence...).
static func _more_for(c: Dictionary, from: String) -> int:
	var ty := Watch._types(c).to_lower()
	var n := 0
	for p in Game.players():
		for q in Game.state(p).get("zones", {}).get("bf", []):
			var tx := Combat.text(q)
			if not tx.contains("more to cast"):
				continue
			for m in Combat.rx("(?m)(?:^|\\. )(?:[a-z ]+ — )?(?:each )?([^.\\n]*?)spells?( your opponents cast| you cast| your opponents control)?( from graveyards or from exile| from anywhere other than their hands| during your turn)? costs? \\{(\\d+)\\} more to cast( except during its controller's turn)?(?=[.\\n]|$)").search_all(tx):
				if m.get_string(2).contains("opponents") and p == Game.pid or m.get_string(2) == " you cast" and p != Game.pid or m.get_string(1).contains("that target") or m.get_string(1).contains("first "):
					continue
				if m.get_string(3).contains("graveyards") and not from in ["gy", "ex"] or m.get_string(3).contains("anywhere") and from == "hand" or m.get_string(3).contains("during your") and Game.table.active != p:
					continue
				if m.get_string(5) != "" and Game.table.active == Game.pid:
					continue
				if m.get_string(1).strip_edges() == "" or _covers(m.get_string(1), c, ty, q):
					n += int(m.get_string(4))
	return n

## Lo que rebajan mis permanentes a esta carta.
static func _off(c: Dictionary) -> int:
	var ty := Watch._types(c).to_lower()
	var n := 0
	for q in Game.me.zones.bf + Game.me.zones.cmd.filter(func(x): return Combat.text(x).contains("command zone")):
		if q.u == c.get("u", ""):
			continue
		var tx := Combat.text(q)
		if ty.contains("instant") or ty.contains("sorcery"):
			for m in Combat.rx("instant and sorcery spells you cast have affinity for ([a-z]+)").search_all(tx):
				n += maxi(0, More.value("the number of " + m.get_string(1) + " you control", q))
		for m in Combat.rx("([^.\\n]*?)spells?( you cast)?([^.\\n]*?) costs? ((?:\\{[^}]+\\})+) less to cast(?: for each ([^.\\n]+))?").search_all(tx):
			if not _covers(m.get_string(1).get_slice(", ", m.get_string(1).count(", ")) + m.get_string(3), c, ty, q):
				continue
			var d := parse(m.get_string(4))
			var by := 1
			if m.get_string(5) != "":
				by = maxi(0, More.value("the number of " + m.get_string(5), q))
			n += (int(d.gen) + d.pips.size()) * by
	return n

## ¿Es esta carta de las que abarata "other dragon ", "colorless ", "creature "...?
static func _covers(noun: String, c: Dictionary, ty: String, q: Dictionary) -> bool:
	if noun.contains("opponent") or noun.contains("graveyard") or noun.contains("from exile") or noun.contains("first ") or noun.contains("this ") or noun.contains("that target"):
		return false
	var k: Dictionary = Cards.db.get(str(c.get("s", "")), {})
	var m := Combat.rx("with mana value (\\d+) or (greater|less)").search(noun)
	if m and (float(k.get("cmc", 0)) < int(m.get_string(1)) if m.get_string(2) == "greater" else float(k.get("cmc", 0)) > int(m.get_string(1))):
		return false
	noun = noun.get_slice(" with ", 0).get_slice("—", noun.get_slice(" with ", 0).count("—"))
	var cols := Watch._colors(c)
	for part in Combat.rx(" and/or | and | or ").sub(noun, "|", true).split("|"):
		var good := true
		for w in part.split(" ", false):
			if w in ["other", "each", "all", "you", "cast", "your", "the", "a", "an", "spells", "spell"]:
				continue
			elif w == "colorless":
				good = good and cols.is_empty()
			elif w == "multicolored":
				good = good and cols.size() > 1
			elif Watch.COLORS.has(w):
				good = good and Watch.COLORS[w] in cols
			elif w == "noncreature":
				good = good and not ty.contains("creature")
			elif w == "historic":
				good = good and (ty.contains("artifact") or ty.contains("legendary") or ty.contains("saga"))
			else:
				good = good and (ty.contains(w) or ty.contains(More.one(w)))
		if good:
			return true
	return false

static func _heard(t: String) -> void:
	if cast_turn != Game._turn_key():
		cast_turn = Game._turn_key()
		cast_text = ""
	cast_text += "\n" + t

static func _said() -> String:
	return _mine() + (cast_text if cast_turn == Game._turn_key() else "")

## Se lanza una carta desde la mano o la zona de mando.
static func cast(c: Dictionary, from: String) -> void:
	var k: Dictionary = Cards.db.get(c.get("s", ""), {})
	if k.is_empty() or not Game.table.on:
		return
	var t := Combat.text(c)
	var cost := str(k.get("mana", ""))
	var back: bool = int(c.get("f", 0)) > 0
	if cost == "" and float(k.get("cmc", 0)) > 0:
		cost = "{%d}" % int(k.cmc)
	if alt != null:
		cost = str(alt)
	cost += plus
	var tax := 0
	if from == "cmd":
		# el impuesto lo apunta el jugador; aquí se cuentan las veces por si se olvida
		var n: Dictionary = Game.me.get("cc", {})
		tax = maxi(int(Game.me.tax.get(c.u, 0)), int(n.get(c.u, 0))) * 2
		n[c.u] = int(n.get(c.u, 0)) + 1
		if auto():
			Game.me.tax[c.u] = int(tax / 2.0) + 1
		Game.me["cc"] = n
	var sure: bool = not back and Combat.rx(OTHER).search(t) == null and Combat.rx("without paying|rather than pay").search(_said()) == null and not cost.contains("//") and not str(k.get("n", "")).contains(" // ")
	var cut := _own_off(c)
	if cut >= 0 and t.contains("less to cast") and Combat.rx(OTHER).search(Combat.rx("[^.\\n]*less to cast[^.\\n]*|affinity for [a-z]+").sub(t, "", true)) == null and not back:
		sure = true
	if alt != null or plus != "":
		sure = not cost.contains("X")
	owe(cost, tax - _off(c) - maxi(0, cut), c, sure and not other)
	var ty := str(k.get("type", ""))
	if not my_turn() and not ty.contains("Instant") and not t.contains("flash") and not _said().contains("flash") and not _said().contains("any time you could cast an instant"):
		Game.warn("lanza %s fuera de su turno, y no es de velocidad de instantáneo." % Game.tag(c))
	_heard(t)

static func land(c: Dictionary) -> void:
	if not Game.table.on:
		return
	var key := Game._turn_key()
	var ld: Array = Game.me.get("ld", ["", 0])
	var n: int = int(ld[1]) + 1 if ld[0] == key else 1
	Game.me["ld"] = [key, n]
	var t := _said()
	if t.contains("onto the battlefield") and t.contains("land") and t.contains("from your hand") or t.contains("any number of lands"):
		return
	var most := 1
	for m in Combat.rx("(an|one|two|three|up to two|up to three) additional lands?").search_all(t):
		most += int(NUM.get(m.get_string(1).replace("up to ", ""), 1))
	if not my_turn():
		Game.warn("juega %s fuera de su turno." % Game.tag(c))
	elif n > most:
		Game.warn("juega %s y ya van %d tierras este turno." % [Game.tag(c), n])

static func my_turn() -> bool:
	return Game.table.active == Game.pid

static func can_untap() -> bool:
	return Combat.rx("\\buntaps?\\b(?! step)").search(_said().replace("doesn't untap", "").replace("don't untap", "").replace("during your untap", "")) != null

## Se endereza todo: vale una vez en el turno propio.
static func fresh(any: bool) -> void:
	for c in Game.me.zones.bf:
		c.erase("mp")
	if not Game.table.on or not any:
		return
	var key := Game._turn_key()
	if my_turn() and Game.me.get("unt", "") != key:
		Game.me["unt"] = key
	elif not can_untap():
		Game.warn("endereza todo por segunda vez este turno." if my_turn() else "endereza todo fuera de su turno.")

# ---------------------------------------------------------------- a mano y con el tiempo

static func add(k: String, d: int) -> void:
	Game.mark()
	var l := keys()
	if d > 0:
		earn([k])
		hand_n += 1
		hand_at = Game.now()
	else:
		for q in l:
			if q == k or k == ANY and q.length() > 1:
				l.erase(q)
				_put(l)
				hand_n = maxi(0, hand_n - 1)
				break
	Game._commit()

static func empty() -> void:
	if total(pool()) > 0:
		Game.mark()
		_put([])
		Game._commit()

## Ya está pagado de una forma que el programa no ve.
static func settle(id: String) -> void:
	for d in owed():
		if d.id == id:
			Game.me["owe"] = owed().filter(func(q): return q.id != id)
			Game._commit()
			Game.say("dice que ha pagado %s de otra forma." % Game.tag(d))
			return

static func _report(which: Array) -> void:
	if which.is_empty():
		return
	var ids := which.map(func(d): return d.id)
	Game.me["owe"] = owed().filter(func(d): return not ids.has(d.id))
	Game._commit()
	for d in which:
		since.erase(d.id)
		Game.warn("ha usado %s sin pagar %d de maná." % [Game.tag(d), int(d.miss)])

static var lost := 0     # vida perdida por las tierras, para contarla de una vez
static var lost_at := 0.0

static func _hurt(n: int) -> void:
	if n == 0 or Game.me.mode == "manual":
		return
	Game.me.life = int(Game.me.life) - n
	lost += n
	lost_at = Game.now()

static func tick() -> void:
	var t := Game.now()
	if lost != 0 and t - lost_at > 0.6:
		var n := lost
		lost = 0
		Game.say("%s %d vidas por su maná (tiene %d)." % ["pierde" if n > 0 else "recupera", absi(n), int(Game.me.life)])
		Game.sig({"e": "life", "n": -n})
	for d in owed():
		if not since.has(d.id):
			since[d.id] = t
	_report(owed().filter(func(d): return t - float(since[d.id]) > GRACE))
	if hand_n > 0 and t - hand_at > 2.0:
		Game.say("se apunta %d de maná a mano." % hand_n)
		hand_n = 0

## Al cambiar de fase el maná se vacía; al cambiar de turno se cierran las cuentas.
static func moved() -> void:
	var key := Game._turn_key()
	var now := "%s/%s/%s" % [key, Game.table.phase, Game.table.get("x", 0)]
	if now == seen or Game.me.is_empty():
		return
	var turn: bool = not seen.begins_with(key + "/")
	seen = now
	if turn:
		_report(owed().duplicate())
	# maná de un color que no se pierde (Omnath, Electro, Ashling...)
	var hold: Array = Combat.rx("don't lose unspent (white|blue|black|red|green) mana").search_all(Extra.said()).map(func(m): return Aura.COL[m.get_string(1)])
	if total(pool()) > 0 and hold.size() > 0:
		var l := keys().filter(func(k): return hold.has(k))
		if l.size() < keys().size():
			_put(l)
			Game._commit()
		return
	if total(pool()) > 0 and Combat.rx("don't lose (this|unspent)|doesn't empty|don't empty|unspent [a-z]* ?mana").search(_mine().replace("losing unspent mana", "").replace("would lose unspent mana", "")) == null:
		var all := ""
		for p in Game.players():
			if Extra.said(p).contains("a player losing unspent mana causes that player to lose that much life"):
				all = p
		var had := total(pool())
		var turns := Combat.rx("if you would lose unspent mana, that mana becomes (white|blue|black|red|green) instead").search(Extra.said())
		if turns:
			_put(keys().map(func(_k): return Aura.COL[turns.get_string(1)]))
			Game._commit()
			return
		_put([])
		Game._commit()
		if all != "" and had > 0 and Game.me.mode != "manual":
			Game.set_life(int(Game.me.life) - had)
			Game.say("pierde %d vidas por el maná sin gastar." % had)
