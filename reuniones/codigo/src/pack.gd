class_name Pack
extends RefCounted
## Mazos públicos guardados en el ordenador, para buscar aunque Moxfield y Archidekt no respondan.
## Se renuevan una vez por semana desde la web del juego.

const FILE := "user://mazos.gz"
const FROM := ["https://jhanrvdc.github.io/juegos/reuniones/mazos.gz", "https://raw.githubusercontent.com/JhanRVDC/juegos/main/reuniones/mazos.gz"]
static var data := {}

static func _read(raw: PackedByteArray) -> Dictionary:
	if raw.size() < 100 or raw.size() > 12000000:
		return {}
	var t := raw.decompress_dynamic(80000000, FileAccess.COMPRESSION_GZIP)
	var j = JSON.parse_string(t.get_string_from_utf8())
	return j if j is Dictionary and j.get("decks") is Array and j.get("cards") is Array and int(j.get("v", 0)) == 1 else {}

static func load_all() -> Dictionary:
	if not data.is_empty():
		return data
	for f in [FILE, "res://mazos.gz"]:
		if FileAccess.file_exists(f):
			var j := _read(FileAccess.get_file_as_bytes(f))
			if not j.is_empty() and str(j.get("day", "")) > str(data.get("day", "")):
				data = j
	return data

static func day() -> String:
	var p := str(load_all().get("day", "")).split("-")
	return "%d/%d/%s" % [int(p[2]), int(p[1]), p[0]] if p.size() == 3 else ""

## Una vez al día mira si la copia tiene ya más de seis días y trae la nueva.
static func refresh(host: Node) -> void:
	var now := Time.get_unix_time_from_system()
	var have := str(load_all().get("day", "2020-01-01"))
	if now - Time.get_unix_time_from_datetime_string(have) < 6 * 86400 or now - float(Game.profile.get("packt", 0)) < 72000:
		return
	Game.profile["packt"] = now
	Game.save_profile()
	for u in FROM:
		var h := HTTPRequest.new()
		h.timeout = 60
		host.add_child(h)
		if h.request(u) == OK:
			var r: Array = await h.request_completed
			if r[0] == HTTPRequest.RESULT_SUCCESS and r[1] == 200:
				var j := _read(r[3])
				if not j.is_empty() and str(j.day) > have:
					FileAccess.open(FILE, FileAccess.WRITE).store_buffer(r[3])
					data = j
				h.queue_free()
				return
		h.queue_free()

## {k, id, n, by, v, ci, b, art, cmd} de los que encajan, los más vistos primero.
static func find(text: String, bracket := 0) -> Array:
	var j := load_all()
	var o: Array = []
	var words := text.to_lower().split(" ", false)
	for d in j.get("decks", []):
		if bracket > 0 and int(d.b) != bracket:
			continue
		var cmd := " // ".join(d.k.map(func(i): return str(j.cards[int(i)][0])))
		var hay := (str(d.n) + " " + cmd + " " + str(d.by)).to_lower()
		if Array(words).any(func(w): return not hay.contains(w)):
			continue
		o.append({"k": "pack", "id": str(int(d.id)), "n": str(d.n), "by": str(d.by), "v": int(d.v), "ci": Array(str(d.ci).split("", false)), "b": int(d.b), "art": str(j.cards[int(d.k[0])][1]), "cmd": cmd})
	o.sort_custom(func(a, b): return a.v > b.v)
	return o

## Como Cards.read_link, pero sin salir a internet.
static func deck(id: String) -> Dictionary:
	var j := load_all()
	for d in j.get("decks", []):
		if str(int(d.id)) != id:
			continue
		var rows: Array = []
		var put := func(i, q, cmd): rows.append({"q": int(q), "n": str(j.cards[int(i)][0]), "sid": str(j.cards[int(i)][1]), "set": "", "num": "", "cmd": cmd, "side": false})
		for i in d.k:
			put.call(i, 1, true)
		for i in d.l:
			put.call(i, 1, false)
		for x in d.m:
			put.call(x[0], x[1], false)
		return {"name": str(d.n), "by": str(d.by), "src": "https://archidekt.com/decks/" + id, "rows": rows}
	return {"error": "Ese mazo ya no está entre los guardados."}
