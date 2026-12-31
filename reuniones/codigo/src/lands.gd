class_name Lands
extends RefCounted
## Lo que unas cartas les hacen a las tierras (y a otras cosas): tipos básicos
## añadidos o cambiados, y habilidades de dar maná prestadas.

const BASIC := {"plains": "W", "island": "U", "swamp": "B", "mountain": "R", "forest": "G"}
const NAMES := {"plains": "Plains", "island": "Island", "swamp": "Swamp", "mountain": "Mountain", "forest": "Forest"}

static var _list: Array = []
static var _at := -1

static func _raw(c: Dictionary) -> String:
	if c.has("x"):
		return str(c.x.get("type", ""))
	var t := str(Cards.db.get(str(c.get("s", "")), {}).get("type", "")).split("//")
	return t[mini(int(c.get("f", 0)), t.size() - 1)]

## [{p, q, k: "moon"|"add"|"give"|"only", noun, v}]
static func all() -> Array:
	Extra._now()
	if Extra._memo.has("lands"):
		return _list
	Extra._memo["lands"] = true
	_at = Engine.get_process_frames()
	var o: Array = []
	var moon := false
	for p in Game.players():
		for q in Game.state(p).get("zones", {}).get("bf", []):
			if q.get("fd", false):
				continue
			var t := Combat.text(q)
			if not (t.contains("land") or t.contains("\"{t}: add")):
				continue
			for l in t.split("\n"):
				var m := Combat.rx("^nonbasic lands are (plains|island|swamp|mountain|forest)s?").search(l)
				if m:
					o.append({"p": p, "q": q, "k": "moon", "v": m.get_string(1)})
					moon = true
					continue
				m = Combat.rx("^(each land|all lands|lands you control|enchanted land) (?:is|are) (?:an? )?(every basic land type|plains|island|swamp|mountain|forest)s?(?:[ .]|$)").search(l)
				if m:
					o.append({"p": p, "q": q, "k": "add", "noun": m.get_string(1), "v": m.get_string(2)})
				if l.contains("if a land is tapped for mana, it produces {b} instead"):
					o.append({"p": p, "q": q, "k": "only", "v": "B"})
				for g in Combat.rx("([a-z' ,+/0-9-]+?) (?:have|has) \"\\{t\\}: add ([^\"]*)").search_all(l):
					var six := Combat.rx("as long as you control (\\w+) or more lands").search(l)
					if six and Game.state(p).zones.bf.filter(func(c): return _raw(c).contains("Land")).size() < int(Watch.NUM.get(six.get_string(1), 6)):
						continue
					o.append({"p": p, "q": q, "k": "give", "noun": g.get_string(1).get_slice(", ", g.get_string(1).count(", ")).strip_edges(), "v": g.get_string(2)})
	# con Blood Moon, las tierras no básicas pierden lo que hacían
	if moon:
		o = o.filter(func(e): return e.k == "moon" or not _raw(e.q).contains("Land") or _raw(e.q).contains("Basic"))
	_list = o
	return o

static func _whose(c: Dictionary) -> String:
	var f := Game.find_any(str(c.get("u", "")))
	return "" if f.is_empty() else str(f[0])

## Si algo la ha convertido en una básica cualquiera, cuál.
static func moon(c: Dictionary) -> String:
	if not _raw(c).contains("Land") or _raw(c).contains("Basic"):
		return ""
	for e in all():
		if e.k == "moon":
			return e.v
	return ""

## La línea de tipo tal como cuenta ahora mismo en la mesa.
static func typed(c: Dictionary, t: String) -> String:
	if not t.contains("Land") or all().is_empty():
		return t
	var mn := moon(c)
	if mn != "":
		t = t.split("—")[0].strip_edges() + " — " + NAMES[mn]
	var who := ""
	for e in _list:
		if e.k != "add":
			continue
		if e.noun == "enchanted land" and e.q.get("a", "") != c.get("u", "-"):
			continue
		if e.noun == "lands you control":
			if who == "":
				who = _whose(c)
			if who != e.p:
				continue
		for b in (BASIC.keys() if e.v == "every basic land type" else [e.v]):
			if not t.contains(NAMES[b]):
				t += (" " if t.contains("—") else " — ") + NAMES[b]
	return t

## Texto con el que da maná: el suyo, más lo que le prestan y los tipos básicos.
static func text(c: Dictionary) -> String:
	var ty := Watch._types(c)
	var t := "" if moon(c) != "" else Combat.rx("\"[^\"]*\"").sub(Combat.text(c), "", true)
	var who := ""
	for e in all():
		if e.k != "give":
			continue
		var n: String = e.noun
		if n.begins_with("enchanted") or n.begins_with("equipped"):
			if e.q.get("a", "") != c.get("u", "-"):
				continue
		elif n.contains("chosen name"):
			continue
		else:
			if who == "":
				who = _whose(c)
			if n.contains("you control") and who != e.p or n.begins_with("other") and e.q.u == c.get("u", ""):
				continue
			if n.contains("counter on it") and c.get("c", {}).is_empty():
				continue
			n = Combat.rx(" with .*$").sub(n, "").replace("you control", "").replace("each ", "").replace("all ", "").strip_edges()
			if not Array(n.split(" and ")).any(func(w): return More._board(c, w)):
				continue
		t += "\n{t}: add " + str(e.v).get_slice(".", 0) + "."
	if str(c.get("n", "")) == "Urza's Saga" and moon(c) == "":
		t += "\n{t}: add {c}."
	if ty.contains("Land"):
		for b in NAMES:
			if ty.contains(NAMES[b]):
				t += "\n{t}: add {%s}." % BASIC[b].to_lower()
	return t
