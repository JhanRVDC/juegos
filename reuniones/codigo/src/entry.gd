class_name Entry
extends RefCounted
## ¿Entra girada? Lee la carta y lo que hay en la mesa.

const NUM := {"a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8}

static func _type(c: Dictionary) -> String:
	return Watch._types(c).to_lower()

static func _mine(c: Dictionary) -> Array:
	return Game.me.zones.bf.filter(func(k): return k.u != c.u)

static func _is(c: Dictionary, noun: String) -> bool:
	var ty := _type(c)
	for w in noun.strip_edges().split(" ", false):
		if w in ["other", "a", "an"]:
			continue
		if not ty.contains(w) and not ty.contains(w.trim_suffix("s")):
			return false
	return true

## {} si no, {"tap": true}, {"pay": n} o {"ask": texto} si hay que preguntar.
static func read(c: Dictionary) -> Dictionary:
	if c.get("fd", false):
		return {}
	if _type(c).contains("land") and Extra.said().contains("lands you control enter untapped") or _type(c).contains("gate") and Extra.said().contains("gates you control enter untapped"):
		return {}
	for l in Resolver._lines(c):
		var m := Combat.rx("you may pay (\\d+) life\\. if you don't, (?:it|~) enters(?: the battlefield)? tapped").search(l)
		if m:
			return {"pay": int(m.get_string(1))}
		m = Combat.rx("you may ([^.]+)\\. if you don't, (?:it|~) enters(?: the battlefield)? tapped").search(l)
		if m:
			return {"ask": l}
		m = Combat.rx("^~ enters(?: the battlefield)? tapped(?: unless ([^.]+))?").search(l)
		if m:
			if m.get_string(1) == "":
				return {"tap": true}
			var ok = _unless(m.get_string(1), c)
			if ok == null:
				return {"ask": l}
			return {} if ok else {"tap": true}
	return {"tap": true} if _by_others(c) else {}

## Verdadero, falso, o null si no se entiende la condición.
static func _unless(t: String, c: Dictionary) -> Variant:
	var foes: Array = Game.players().filter(func(p): return p != Game.pid and not Game.state(p).get("dead", false))
	var m := Combat.rx("^you have (\\w+) or more opponents").search(t)
	if m:
		return foes.size() >= int(NUM.get(m.get_string(1), 2))
	m = Combat.rx("^you control (\\w+) or (more|fewer) ([a-z ]+)$").search(t)
	if m and NUM.has(m.get_string(1)):
		var n := _mine(c).filter(func(k): return _is(k, m.get_string(3))).size()
		return n >= NUM[m.get_string(1)] if m.get_string(2) == "more" else n <= NUM[m.get_string(1)]
	m = Combat.rx("^an opponent controls (\\w+) or more ([a-z ]+)$").search(t)
	if m and NUM.has(m.get_string(1)):
		return foes.any(func(p): return Game.state(p).zones.bf.filter(func(k): return _is(k, m.get_string(2))).size() >= NUM[m.get_string(1)])
	m = Combat.rx("^a player has (\\d+) or less life").search(t)
	if m:
		return Game.players().any(func(p): return int(Game.state(p).get("life", 40)) <= int(m.get_string(1)))
	m = Combat.rx("^it's your (first|second|third|fourth)[^.]* turn").search(t)
	if m:
		return int(Game.table.turn) <= (4 if t.contains("fourth") else (3 if t.contains("third") else (2 if t.contains("second") else 1)))
	m = Combat.rx("^you control (an? [a-z ]+)$").search(t)
	if m and not t.contains(" with "):
		for w in m.get_string(1).split(" or "):
			if _mine(c).any(func(k): return _is(k, w)):
				return true
		return false
	return null

## Cartas de otros que hacen entrar giradas las mías, o las de todos.
static func _by_others(c: Dictionary) -> bool:
	var ty := _type(c)
	for p in Game.players():
		for k in Game.state(p).get("zones", {}).get("bf", []):
			var tx := Combat.text(k)
			if not tx.contains("tapped"):
				continue
			for m in Combat.rx("(?:^|\\n|\\. )([a-z ,]+?)( your opponents control| played by your opponents)? enter(?: the battlefield)? tapped").search_all(tx):
				if m.get_string(2) != "" and p == Game.pid or k.u == c.u:
					continue
				var w := m.get_string(1)
				if w.contains("nonbasic") and ty.contains("basic"):
					continue
				if w.contains("permanents") or ["creature", "artifact", "land", "enchantment", "planeswalker"].any(func(q): return w.contains(q + "s") and ty.contains(q)):
					return true
	return false
