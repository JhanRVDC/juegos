class_name Report
extends RefCounted
## Apunta en este ordenador las cartas que el juego no ha sabido hacer del todo.
## Solo nombres de cartas: ni jugadores ni chat, y no se envía a ningún sitio.

const FILE := "user://informe.json"
static var games: Array = []
static var ready := false
static var seen := {}
static var gid := ""

static func _load() -> void:
	if ready:
		return
	ready = true
	if FileAccess.file_exists(FILE):
		var j = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		if j is Array:
			games = j

static func _save() -> void:
	FileAccess.open(FILE, FileAccess.WRITE).store_string(JSON.stringify(games.slice(-40)))

static func _now() -> Dictionary:
	_load()
	if gid != Game.me.gid or games.is_empty():
		gid = Game.me.gid
		seen.clear()
		games.append({"day": Time.get_date_string_from_system(), "v": Boot.VERSION, "cmd": [], "hacer": {}, "mano": {}})
	return games[-1]

## Mira lo que hay en las mesas y las zonas de mando, cada carta una vez por partida.
static func look() -> void:
	if not Game.in_game():
		return
	var g := _now()
	var fresh := false
	for p in Game.players():
		var z: Dictionary = Game.state(p).get("zones", {})
		for k in ["cmd", "bf", "gy"]:
			for c in z.get(k, []):
				var s := str(c.get("s", ""))
				if s == "" or c.get("fd", false) or not Cards.db.has(s):
					continue
				var n := str(Cards.db[s].get("n", c.get("n", "")))
				if k == "cmd" and not g.cmd.has(n):
					g.cmd.append(n)
					fresh = true
				if seen.has(n):
					continue
				seen[n] = true
				for r in Explain.card({"s": s, "n": c.get("n", ""), "u": "", "k": true, "f": int(c.get("f", 0))}):
					if r[2] in ["no", "parte"]:
						if not g.hacer.has(n):
							g.hacer[n] = []
						g.hacer[n].append(str(r[0]).left(260))
						fresh = true
	if fresh:
		_save()

## Un trigger hecho a mano sin que hubiera saltado: quizá debía haber saltado solo.
static func by_hand(c: Dictionary, text: String) -> void:
	var g := _now()
	var k := str(c.get("n", "")) + " | " + text.left(200)
	g.mano[k] = int(g.mano.get(k, 0)) + 1
	_save()

static func text() -> String:
	_load()
	var o: Array = ["Informe de Reuniones Mágicas %s" % Boot.VERSION]
	for g in games.slice(-12):
		if g.hacer.is_empty() and g.mano.is_empty() and g.cmd.is_empty():
			continue
		o.append("\n== %s (%s) %s" % [g.day, g.v, " / ".join(g.cmd)])
		for n in g.hacer:
			for l in g.hacer[n]:
				o.append("- %s: %s" % [n, l.replace("\n", " ")])
		for k in g.mano:
			o.append("* a mano %d: %s" % [int(g.mano[k]), k])
	return "\n".join(o)

static func count() -> int:
	_load()
	return games.size()
