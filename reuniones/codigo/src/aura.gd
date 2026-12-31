class_name Aura
extends RefCounted
## Lo que una carta da a otras mientras está en la mesa: +1/+1, volar, prisa...
## Sale de su texto, o de lo que ponga el jugador en "fx". Se va con la carta.

## [como sale en las cartas, como se enseña]
const KW := [["flying", "Volar"], ["haste", "Prisa"], ["trample", "Arrollar"], ["vigilance", "Vigilancia"], ["lifelink", "Vínculo vital"],
	["deathtouch", "Toque mortal"], ["first strike", "Dañar primero"], ["double strike", "Dañar dos veces"], ["menace", "Amenaza"], ["reach", "Alcance"],
	["hexproof", "Antimaleficio"], ["indestructible", "Indestructible"], ["infect", "Infectar"], ["shroud", "Velo"], ["fear", "Miedo"], ["intimidate", "Intimidar"], ["skulk", "Escurrirse"], ["wither", "Marchitar"]]
const ODD := {"elves": "elf", "wolves": "wolf", "dwarves": "dwarf", "zombies": "zombie", "faeries": "faerie", "allies": "ally", "mercenaries": "mercenary", "myr": "myr", "merfolk": "merfolk", "eldrazi": "eldrazi", "samurai": "samurai", "pegasi": "pegasus", "fungi": "fungus", "octopuses": "octopus", "phoenixes": "phoenix", "sphinxes": "sphinx", "lammasu": "lammasu"}
const ODDER := ["tapped", "untapped", "attacking", "blocking", "blocked", "unblocked", "modified", "enchanted", "equipped", "multicolored", "monocolored", "colorless", "face-down", "historic", "commander", "commanders", "goaded", "of", "the", "chosen", "type", "color", "with", "that", "your", "team", "suspected", "saddled", "paired", "kicked", "basic", "snow", "outlaw", "outlaws", "each", "all", "other"]
const COL := {"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G"}

static var _text := {}
static var _list: Array = []
static var _frame := -1

static func label(k: String) -> String:
	for x in KW:
		if x[0] == k:
			return Lang.x(x[1])
	return k

## [{who, p, t, kw, other, need}] según el texto en inglés de la carta.
static func parse(t: String) -> Array:
	if _text.has(t):
		return _text[t]
	var out: Array = []
	var clean := Combat.rx("\\([^)]*\\)").sub(t, "", true)
	clean = Combat.rx(",? (?:and )?(?:has )?\"[^\"\\n]*\"").sub(clean, "", true)
	for line in clean.split("\n"):
		if line.contains(":") or line.contains("\"") or Combat.rx("^(when|at the|[+−-]?\\d)").search(line):
			continue
		for s in line.split("."):
			s = s.strip_edges()
			s = s.replace("you, planeswalkers you control, and other creatures you control", "other creatures you control").replace("creatures and planeswalkers you control", "creatures you control")
			if s.ends_with(" during your turn"):
				s = "during your turn, " + s.trim_suffix(" during your turn")
			var own_turn := s.begins_with("during your turn, ") or s.begins_with("as long as it's your turn, ")
			if own_turn:
				s = s.trim_prefix("during your turn, ").trim_prefix("as long as it's your turn, ")
			# "esqueletos tuyos y otros zombis tuyos": dos efectos
			s = s.replace(" and must be blocked if able", "")
			var two := Combat.rx("^([a-z]+s) you control and other ([a-z]+s) you control (.+)$").search(s)
			if two:
				out.append_array(parse(two.get_string(1) + " you control " + two.get_string(3)))
				s = "other " + two.get_string(2) + " you control " + two.get_string(3)
			s = s.replace("creatures you control also get", "creatures you control get")
			var ench := Combat.rx("^(other )?creatures you control that are (enchanted|equipped|enchanted or equipped|modified|tapped|untapped|legendary) (.+)$").search(s)
			if ench:
				s = ench.get_string(1) + {"enchanted or equipped": "modified"}.get(ench.get_string(2), ench.get_string(2)) + " creatures you control " + ench.get_string(3)
			# "esqueletos y zombis tuyos": dos efectos
			var pair := Combat.rx("^([a-z]+s) and ([a-z]+s) you control ((?:gets?|have|has) .+)$").search(s)
			if pair and not pair.get_string(1) in ["artifacts", "creatures", "lands", "enchantments", "planeswalkers"]:
				out.append_array(parse(pair.get_string(1) + " you control " + pair.get_string(3)))
				s = pair.get_string(2) + " you control " + pair.get_string(3)
			if s.begins_with("commander creatures you own"):
				s = s.replace("you own", "you control")
			var wd := Combat.rx("^[a-z0-9' ]+ — (as long as|~ |creatures|equipped|this )").search(s)
			if wd:
				s = s.substr(wd.get_start(1))
			var co := Combat.rx("(?:^as long as (" + Extra.COND + "), | as long as (" + Extra.COND + ")$)").search(s)
			if co:
				s = s.replace(co.get_string(0), "").strip_edges()
				var on_host := Combat.rx("^(equipped|enchanted) creature is").search(co.get_string(1))
				s = Combat.rx("^it (?=gets|has)").sub(s, on_host.get_string(1) + " creature " if on_host else "~ ")
			if s.contains("until") or s.contains("as long as") and not s.begins_with("as long as it's your turn") or s.contains("if ") or s.contains("attacking") and Combat.rx("^(other )?attacking [a-z]+s you control ").search(s) == null or s.contains("during") and not s.begins_with("during your turn, "):
				continue
			var e := {"p": 0, "t": 0, "kw": [], "other": false, "need": []}
			if own_turn:
				e["when"] = "mine"
			if co:
				e["if"] = co.get_string(1) + co.get_string(2)
			# cantidades que cambian: "por cada...", "donde X es..."
			var each := Combat.rx(" for each ([^.]+)$").search(s)
			if each:
				e["each"] = "the number of " + each.get_string(1)
				s = s.replace(each.get_string(0), "")
			each = Combat.rx(",? where x is ([^.]+)$").search(s)
			if each:
				e["each"] = each.get_string(1)
				s = s.replace(each.get_string(0), "").replace("+x/+x", "+1/+1").replace("+x/+0", "+1/+0").replace("+0/+x", "+0/+1").replace("-x/-x", "-1/-1").replace("-x/-0", "-1/-0")
			var alone := Combat.rx("^~ (gets? [+-]\\d+/[+-]\\d+.*|has [a-z].*)$").search(s)
			if alone and not e.has("each") and not e.has("when") and not co:
				continue
			var rest := ""
			for turn in ["during your turn, ", "as long as it's your turn, "]:
				if s.begins_with(turn):
					s = s.trim_prefix(turn)
					e["when"] = "mine"
			var z := Combat.rx("^(?:each |all )?(noncreature |nontoken )?(lands?|artifacts?|enchantments?|treasures?) you control (?:are|is|become|becomes) (?:an? )?(\\d+)/(\\d+) [a-z ]*creatures?").search(s)
			if z:
				e.merge({"who": "mine", "what": z.get_string(2).trim_suffix("s"), "as": "creature", "bp": int(z.get_string(3)), "bt": int(z.get_string(4)), "non": z.get_string(1) == "noncreature "}, true)
				if z.get_string(1) == "nontoken ":
					e.need.append("nontoken")
				for x in KW:
					if Combat.rx("with [a-z, ]*" + x[0]).search(s):
						e.kw.append(x[0])
				out.append(e)
				continue
			var tr := Combat.rx("^enchanted (?:creature|permanent) .*with base power and toughness (\\d+)/(\\d+)").search(s)
			if tr:
				e.merge({"who": "host", "as": "creature", "bp": int(tr.get_string(1)), "bt": int(tr.get_string(2)), "blank": s.contains("loses all")}, true)
				for x in KW:
					if Combat.rx("has [a-z, ]*" + x[0]).search(s):
						e.kw.append(x[0])
				out.append(e)
				continue
			var m := Combat.rx("^(?:equipped|enchanted) (?:creature|permanent) (gets? .*|has .*)$").search(s)
			if alone:
				e["who"] = "self"
				rest = alone.get_string(1)
			elif m:
				e["who"] = "host"
				rest = m.get_string(1)
			else:
				m = Combat.rx("^(other |all |each other |each )?([a-z, -]*?) ?(you control|your opponents control)? (gets? .*|have .*|has .*)$").search(s)
				if m == null:
					continue
				var pre := m.get_string(1)
				var noun := m.get_string(2)
				var side := m.get_string(3)
				var ctr := Combat.rx("^creatures? you control with (?:a |one or more )?\\+1/\\+1 counters? on (?:it|them)$").search(noun)
				if ctr:
					e.need.append("ctr")
					noun = "creatures"
					side = "you control"
				for zz in [["commander ", "cm"], ["modified ", "mod"], ["nonlegendary ", "!legendary"], ["non-human ", "!human"], ["equipped ", "eq"], ["enchanted ", "en"], ["tapped ", "tp"], ["untapped ", "up"], ["other tapped ", "tp"], ["other untapped ", "up"]]:
					if noun.begins_with(zz[0]):
						e.need.append(zz[1])
						noun = noun.trim_prefix(zz[0])
				var wk := Combat.rx("^creatures you control with (toxic|flying|trample|haste|menace|vigilance|defender|deathtouch|lifelink|reach|first strike)$").search(noun + (" " + side if side != "" else ""))
				if wk:
					e.need.append("kw:" + wk.get_string(1))
					noun = "creatures"
					side = "you control"
				if (noun + (" " + side if side != "" else "")).contains("creature you control with a mana ability") or noun.contains("creatures you control with a mana ability") or noun.contains("creature with a mana ability"):
					e.need.append("mana")
					noun = "creatures"
					side = "you control"
				if noun.begins_with("attacking "):
					e.need.append("atk")
					noun = noun.trim_prefix("attacking ")
				if noun.begins_with("creatures you control of the chosen type"):
					noun = "creatures"
				if side == "" and not pre.begins_with("all") and not pre.contains("other") and noun != "creatures" or noun == "":
					continue
				e.other = pre.contains("other")
				e["who"] = "mine" if side == "you control" else ("foes" if side != "" else "all")
				var good := true
				for w in noun.replace(",", "").split(" ", false):
					if w in ["creatures", "creature", "permanents", "and"]:
						continue
					if ODD.has(w):
						e.need.append(ODD[w])
					elif w in ["tokens", "token"]:
						e.need.append("token")
					elif w == "nontoken" or w in ["legendary", "artifact"] or COL.has(w):
						e.need.append(w)
					elif noun.contains("creature") and not w in ODDER and not w.begins_with("non") and w.length() > 2:
						# "other goblin creatures you control"
						e.need.append(More.one(w))
					elif w.ends_with("s") and w.length() > 3:
						e.need.append(w.left(-1))
					else:
						good = false
				if not good or noun.contains(" and ") or noun.contains(","):
					continue
				rest = m.get_string(4)
			m = Combat.rx("gets? ([+-]\\d+)/([+-]\\d+)").search(rest)
			if m:
				e.p = int(m.get_string(1))
				e.t = int(m.get_string(2))
			m = Combat.rx("(?:^|and )(?:have|has) (.*)$").search(rest)
			if m:
				for w in m.get_string(1).replace(", and ", ",").replace(" and ", ",").split(",", false):
					if KW.any(func(x): return x[0] == w.strip_edges()):
						e.kw.append(w.strip_edges())
			if e.p != 0 or e.t != 0 or e.kw.size() > 0:
				out.append(e)
	_text[t] = out
	return out

## Todos los efectos de la mesa ahora: [jugador, carta, efecto].
static func all() -> Array:
	var f := Engine.get_process_frames()
	if f == _frame:
		return _list
	_frame = f
	_list = []
	for p in Game.players():
		for c in Game.state(p).get("zones", {}).get("bf", []):
			if c.get("fd", false):
				continue
			for e in ([c.fx] if c.has("fx") else parse(_named(c))):
				if e.has("each"):
					var v := More.value(e.each, c, p)
					if v <= 0:
						continue
					e = e.duplicate()
					e.p = int(e.p) * v
					e.t = int(e.t) * v
				_list.append([p, c, e])
		for c in Game.state(p).get("zones", {}).get("gy", []):
			if Combat.text(c).contains("is in your graveyard and you control"):
				for e in parse(_named(c)):
					if str(e.get("if", "")).contains("is in your graveyard"):
						_list.append([p, c, e])
	return _list

## El texto con "~" donde se nombra a sí misma.
static func _named(c: Dictionary) -> String:
	var t := Combat.text(c)
	if not t.contains("gets +") and not t.contains("gets -") and not t.contains("as long as"):
		return t
	var n := str(c.get("n", "")).split(" // ")[0].to_lower()
	t = t.replace(n, "~")
	if n.contains(","):
		t = t.replace(n.split(",")[0], "~")
	return Combat.rx("\\bthis creature\\b").sub(t, "~", true)

static func _type(c: Dictionary) -> String:
	if c.has("x"):
		return str(c.x.get("type", "")).to_lower()
	return str(Cards.db.get(str(c.get("s", "")), {}).get("type", "")).to_lower()

const WHAT := {"land": "land", "artifact": "artifact", "enchantment": "enchantment", "treasure": "treasure", "creature": "creature", "token": "token"}

## ¿Le llega a c, que controla p, el efecto x de la lista?
static func _reach(x: Array, c: Dictionary, p: String) -> bool:
	var e: Dictionary = x[2]
	if e.get("when", "") == "mine" and Game.table.active != x[0]:
		return false
	if e.has("if") and not Extra.when(e["if"], x[1], x[0]):
		return false
	if e.who == "self":
		return x[1].u == c.u
	if e.who == "host":
		return x[1].get("a", "") == c.u
	if e.who == "mine" and x[0] != p or e.who == "foes" and x[0] == p:
		return false
	if e.get("other", false) and x[1].u == c.u:
		return false
	var w: String = e.get("what", "")
	if w == "token" and not c.get("k", false):
		return false
	if w == "treasure" and not (_type(c).contains("treasure") or c.n in ["Treasure", "Tesoro"]):
		return false
	if w in ["land", "artifact", "enchantment"] and not _type(c).contains(w):
		return false
	if e.get("non", false) and _type(c).contains("creature"):
		return false
	for n in e.get("need", []):
		if n == "mana":
			if Purse.options(c).is_empty():
				return false
		elif n.begins_with("kw:"):
			if not Combat.own(c, n.substr(3)) and not (n == "kw:toxic" and Combat.text(c).contains("toxic ")):
				return false
		elif n.begins_with("!"):
			if _type(c).contains(n.substr(1)):
				return false
		elif n in ["tp", "up"]:
			if bool(c.get("t", false)) != (n == "tp"):
				return false
		elif n == "cm":
			if not c.get("cm", false):
				return false
		elif n in ["mod", "eq", "en"]:
			var on_it: Array = Game.state(p).zones.bf.filter(func(q): return q.get("a", "") == c.u)
			if n == "mod" and c.get("c", {}).is_empty() and on_it.is_empty() or n == "eq" and not on_it.any(func(q): return _type(q).contains("equipment")) or n == "en" and not on_it.any(func(q): return _type(q).contains("aura")):
				return false
		elif n == "ctr":
			if int(c.get("c", {}).get("+1/+1", 0)) <= 0:
				return false
		elif n == "atk":
			if not c.has("atk"):
				return false
		elif n == "token":
			if not c.get("k", false):
				return false
		elif n == "nontoken":
			if c.get("k", false):
				return false
		elif COL.has(n):
			if not str(Cards.db.get(str(c.get("s", "")), {}).get("mana", "")).contains(COL[n]):
				return false
		elif Combat.rx("\\b" + n + "\\b").search(_type(c)) == null:
			return false
	return true

static func _owner(c: Dictionary, p: String) -> String:
	if p != "":
		return p
	var f := Game.find_any(c.u)
	return "" if f.is_empty() else f[0]

## Efectos que le llegan a esta carta. p: quién la controla.
static func on(c: Dictionary, p := "") -> Array:
	var o: Array = []
	var l := all()
	if l.is_empty() or not c.has("u"):
		return o
	p = _owner(c, p)
	if p == "":
		return o
	for x in l:
		if _reach(x, c, p):
			o.append(x[2])
	return o

## En qué la convierten otras cartas: {creature: true, p, t} o vacío.
static func becomes(c: Dictionary, p := "") -> Dictionary:
	var l := all().filter(func(x): return x[2].get("as", "") != "")
	if l.is_empty() or not c.has("u") or c.get("fd", false):
		return {}
	p = _owner(c, p)
	var o := {}
	if p == "":
		return o
	for x in l:
		if _reach(x, c, p):
			var e: Dictionary = x[2]
			o[e["as"]] = true
			if e["as"] == "creature":
				var mv := int(Cards.db.get(str(c.get("s", "")), {}).get("cmc", 0)) if e.get("mv", false) else 0
				o["p"] = mv if e.get("mv", false) else int(e.get("bp", 1))
				o["t"] = mv if e.get("mv", false) else int(e.get("bt", 1))
	return o

## ¿Un aura le ha quitado sus habilidades?
static func blank(c: Dictionary) -> bool:
	if not c.has("u"):
		return false
	return all().any(func(x): return x[2].get("blank", false) and x[1].get("a", "") == c.u)

## Condiciones de "mientras...", mirando la mesa de quien tiene la carta.
## Coat of Arms: +1/+1 por cada otra criatura de la mesa que comparta un tipo.
static func coat(c: Dictionary) -> Vector2i:
	Extra._now()
	if not Extra._memo.has("coat"):
		var k0 := 0
		for p in Game.players():
			for q in Game.state(p).get("zones", {}).get("bf", []):
				if q.n == "Coat of Arms":
					k0 += 1
		Extra._memo["coat"] = k0
	var n: int = Extra._memo.coat
	if n == 0 or not Game.is_creature(c):
		return Vector2i.ZERO
	var own: Array = Array(Watch._types(c).get_slice("—", 1).strip_edges().split(" ", false))
	var k := 0
	for p in Game.players():
		for q in Game.state(p).get("zones", {}).get("bf", []):
			if q.u != c.u and Game.is_creature(q):
				var ty := Array(Watch._types(q).get_slice("—", 1).strip_edges().split(" ", false))
				if own.any(func(w): return ty.has(w)):
					k += 1
	return Vector2i(k, k) * n

static func bonus(c: Dictionary, p := "") -> Vector2i:
	var v := coat(c)
	for e in on(c, p):
		v += Vector2i(int(e.p), int(e.t))
	return v

## Habilidades que tiene de prestado, sin las que ya lleva escritas.
static func gained(c: Dictionary, p := "") -> Array:
	var o: Array = []
	for k in c.get("tk", []) + c.get("pk", []):
		if not o.has(k):
			o.append(k)
	for e in on(c, p):
		for k in e.kw:
			if not o.has(k):
				o.append(k)
	return o.filter(func(k): return not Combat.own(c, k))
