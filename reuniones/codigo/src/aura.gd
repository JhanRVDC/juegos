class_name Aura
extends RefCounted
## Lo que una carta da a otras mientras está en la mesa: +1/+1, volar, prisa...
## Sale de su texto, o de lo que ponga el jugador en "fx". Se va con la carta.

## [como sale en las cartas, como se enseña]
const KW := [["flying", "Volar"], ["haste", "Prisa"], ["trample", "Arrollar"], ["vigilance", "Vigilancia"], ["lifelink", "Vínculo vital"],
	["deathtouch", "Toque mortal"], ["first strike", "Dañar primero"], ["double strike", "Dañar dos veces"], ["menace", "Amenaza"], ["reach", "Alcance"],
	["hexproof", "Antimaleficio"], ["indestructible", "Indestructible"], ["infect", "Infectar"], ["shroud", "Velo"]]
const ODD := {"elves": "elf", "wolves": "wolf", "dwarves": "dwarf", "zombies": "zombie", "faeries": "faerie", "allies": "ally", "mercenaries": "mercenary", "myr": "myr", "merfolk": "merfolk", "eldrazi": "eldrazi", "samurai": "samurai", "pegasi": "pegasus", "fungi": "fungus", "octopuses": "octopus", "phoenixes": "phoenix", "sphinxes": "sphinx", "lammasu": "lammasu"}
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
	for line in clean.split("\n"):
		if line.contains(":") or line.contains("\"") or Combat.rx("^(when|at the|[+−-]?\\d)").search(line):
			continue
		for s in line.split("."):
			s = s.strip_edges()
			if s.contains("until") or s.contains("as long as") or s.contains("for each") or s.contains("where x") or s.contains("if ") or s.contains("attacking") or s.contains("during"):
				continue
			var e := {"p": 0, "t": 0, "kw": [], "other": false, "need": []}
			var rest := ""
			var m := Combat.rx("^(?:equipped|enchanted) (?:creature|permanent) (gets? .*|has .*)$").search(s)
			if m:
				e["who"] = "host"
				rest = m.get_string(1)
			else:
				m = Combat.rx("^(other |all |each other |each )?([a-z, -]*?) ?(you control|your opponents control)? (gets? .*|have .*|has .*)$").search(s)
				if m == null:
					continue
				var pre := m.get_string(1)
				var noun := m.get_string(2)
				var side := m.get_string(3)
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
			for e in ([c.fx] if c.has("fx") else parse(Combat.text(c))):
				_list.append([p, c, e])
	return _list

static func _type(c: Dictionary) -> String:
	if c.has("x"):
		return str(c.x.get("type", "")).to_lower()
	return str(Cards.db.get(str(c.get("s", "")), {}).get("type", "")).to_lower()

## Efectos que le llegan a esta carta. p: quién la controla.
static func on(c: Dictionary, p := "") -> Array:
	var o: Array = []
	var l := all()
	if l.is_empty() or not c.has("u"):
		return o
	if p == "":
		var f := Game.find_any(c.u)
		if f.is_empty():
			return o
		p = f[0]
	for x in l:
		var e: Dictionary = x[2]
		if e.who == "host":
			if x[1].get("a", "") == c.u:
				o.append(e)
			continue
		if e.who == "mine" and x[0] != p or e.who == "foes" and x[0] == p:
			continue
		if e.get("other", false) and x[1].u == c.u:
			continue
		var ok := true
		for n in e.get("need", []):
			if n == "token":
				ok = ok and c.get("k", false)
			elif n == "nontoken":
				ok = ok and not c.get("k", false)
			elif COL.has(n):
				ok = ok and str(Cards.db.get(str(c.get("s", "")), {}).get("mana", "")).contains(COL[n])
			else:
				ok = ok and Combat.rx("\\b" + n + "\\b").search(_type(c)) != null
		if ok:
			o.append(e)
	return o

static func bonus(c: Dictionary, p := "") -> Vector2i:
	var v := Vector2i.ZERO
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
