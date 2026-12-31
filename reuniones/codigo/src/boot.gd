extends Node
## Actualizaciones. Si hay una versión descargada más nueva y bien firmada, se
## arranca con ella. También la busca en internet o se la pide a otro jugador.

signal changed

const VERSION := "1.7.10.2"
const CODE := 129
## Dónde está versiones.json: la web y, si no responde, el mismo archivo en GitHub.
const WEB := ["https://jhanrvdc.github.io/juegos/versiones.json", "https://raw.githubusercontent.com/JhanRVDC/juegos/main/versiones.json"]
const DIR := "user://actualizacion/"
const CHUNK := 49152

var offer := {}           # {v, code, notes, from:"web"|pid, url, sha, sig}
var progress := -1.0
var error := ""
var _get := {}

func _enter_tree() -> void:
	if OS.has_feature("editor") and not OS.has_environment("MESA_BOOT"):
		return
	DirAccess.make_dir_recursive_absolute(DIR)
	if OS.get_cmdline_user_args().has("nueva"):
		get_tree().create_timer(6.0).timeout.connect(func(): DirAccess.remove_absolute(DIR + "intentos"))
		return
	var h := header()
	if h.is_empty() or int(h.code) <= CODE:
		return
	# si la versión nueva no llega a arrancar dos veces, se vuelve a la de siempre
	var n := int(FileAccess.get_file_as_string(DIR + "intentos")) if FileAccess.file_exists(DIR + "intentos") else 0
	if n >= 2 or not check(FileAccess.get_file_as_bytes(DIR + "juego.pck"), h):
		clear()
		return
	FileAccess.open(DIR + "intentos", FileAccess.WRITE).store_string(str(n + 1))
	restart()

func header() -> Dictionary:
	if FileAccess.file_exists(DIR + "firma.json"):
		var j = JSON.parse_string(FileAccess.get_file_as_string(DIR + "firma.json"))
		if j is Dictionary and j.has_all(["v", "code", "sha", "sig"]):
			return j
	return {}

func clear() -> void:
	for f in ["juego.pck", "firma.json", "intentos"]:
		DirAccess.remove_absolute(DIR + f)

func restart() -> void:
	OS.create_process(OS.get_executable_path(), ["--main-pack", ProjectSettings.globalize_path(DIR + "juego.pck"), "--", "nueva"])
	get_tree().quit()

static func check(data: PackedByteArray, h: Dictionary) -> bool:
	var c := HashingContext.new()
	c.start(HashingContext.HASH_SHA256)
	c.update(data)
	if c.finish().hex_encode() != h.sha:
		return false
	var k := CryptoKey.new()
	if k.load("res://actualizaciones.pub", true) != OK:
		return false
	return Crypto.new().verify(HashingContext.HASH_SHA256, signed_text(h).sha256_buffer(), Marshalls.base64_to_raw(h.sig), k)

static func signed_text(h: Dictionary) -> String:
	return "reuniones|%s|%d|%s" % [h.v, int(h.code), h.sha]

## Paquete de esta misma versión con su firma, para pasárselo a otro jugador.
func own_pack() -> Dictionary:
	if _own.is_empty():
		_own = {"none": true}
		var h := {}
		var data := PackedByteArray()
		if OS.get_cmdline_user_args().has("nueva"):
			h = header()
			data = FileAccess.get_file_as_bytes(DIR + "juego.pck")
		else:
			var p := OS.get_executable_path().get_base_dir().path_join("firma.json")
			if FileAccess.file_exists(p):
				var j = JSON.parse_string(FileAccess.get_file_as_string(p))
				h = j if j is Dictionary else {}
				# el paquete va pegado al final del .exe
				var f := FileAccess.open(OS.get_executable_path(), FileAccess.READ)
				if f and f.get_length() > 12:
					f.seek(f.get_length() - 12)
					var n := f.get_64()
					if f.get_buffer(4).get_string_from_ascii() == "GDPC" and n < f.get_length():
						f.seek(f.get_length() - 12 - n)
						data = f.get_buffer(n)
		if h.has("sha") and int(h.get("code", 0)) == CODE and check(data, h):
			_own = {"h": h, "d": data}
	return _own
var _own := {}

# ---------------------------------------------------------------- buscar

## Devuelve "nueva", "al dia" o "" si no hay conexión.
func look_web() -> String:
	var urls: Array = [OS.get_environment("MESA_WEB")] if OS.has_environment("MESA_WEB") else WEB
	if OS.has_environment("MESA_TEST"):
		return ""
	for url in urls:
		if url == "":
			continue
		var r := await Cards._web(url + ("?t=%d" % int(Time.get_unix_time_from_system()) if url.begins_with("http") else ""))
		var j = r.get("json")
		if j is Dictionary and j.has("reuniones"):
			j = j.reuniones
			if j is Dictionary and j.has_all(["v", "code", "sha", "sig", "pck"]):
				if int(j.code) > maxi(CODE, int(offer.get("code", 0))):
					offer = j
					offer["from"] = "web"
					offer["url"] = url.get_base_dir().path_join(j.pck)
					changed.emit()
				return "nueva" if int(offer.get("code", 0)) > CODE else "al dia"
	return ""

func seen(from: String, code: int, v: String) -> void:
	if code > maxi(CODE, int(offer.get("code", 0))):
		offer = {"v": v, "code": code, "from": from}
		changed.emit()

func start() -> void:
	if progress >= 0 or offer.is_empty():
		return
	progress = 0.0
	error = ""
	changed.emit()
	if offer.from == "web":
		var h := Cards._http()
		h.timeout = 300
		var data := PackedByteArray()
		if h.request(offer.url, [Cards.HEAD[0]]) == OK:
			var r: Array = await h.request_completed
			if r[0] == 0 and r[1] == 200:
				data = r[3]
		h.queue_free()
		_done(data, offer)
	else:
		_get = {"p": offer.from, "parts": {}, "n": 1, "t": 0.0, "try": 0}
		_pull()

func _pull() -> void:
	var want: Array = []
	for i in int(_get.n):
		if not _get.parts.has(i):
			want.append(i)
			if want.size() == 4:
				break
	_get.t = Game.now()
	Net.send({"k": "uq", "to": _get.p, "want": want})

func _process(_d: float) -> void:
	if not _get.is_empty() and Game.now() - _get.t > 5.0:
		_get.try += 1
		if _get.try > 8:
			_get = {}
			_fail("Se ha cortado la descarga. Vuelve a intentarlo.")
		else:
			_pull()

## Mensajes de la sala sobre actualizaciones.
func on_msg(from: String, m: Dictionary) -> void:
	if m.k == "uq":
		if m.to != Game.pid:
			return
		var o := own_pack()
		if o.has("none"):
			Net.send({"k": "ud", "to": from, "no": true})
			return
		var n := ceili(o.d.size() / float(CHUNK))
		for i in m.want.slice(0, 4):
			if int(i) >= 0 and int(i) < n:
				Net.send({"k": "ud", "to": from, "c": int(i), "n": n, "h": o.h, "b": Marshalls.raw_to_base64(o.d.slice(int(i) * CHUNK, (int(i) + 1) * CHUNK))})
	elif m.to == Game.pid and not _get.is_empty() and from == _get.p:
		if m.has("no"):
			_get = {}
			_fail("Tu amigo no tiene el archivo de la actualización. Pídele el zip.")
			return
		if int(m.n) > 1200:
			return
		_get.n = int(m.n)
		_get["h"] = m.h
		_get.parts[int(m.c)] = Marshalls.base64_to_raw(m.b)
		_get.try = 0
		_get.t = Game.now()
		progress = _get.parts.size() / float(_get.n)
		changed.emit()
		if _get.parts.size() == _get.n:
			var data := PackedByteArray()
			for i in int(_get.n):
				data.append_array(_get.parts[i])
			var h: Dictionary = _get.h
			_get = {}
			_done(data, h)
		elif range(_get.n).filter(func(i): return _get.parts.has(i)).size() % 4 == 0:
			_pull()

func _done(data: PackedByteArray, h: Dictionary) -> void:
	if data.is_empty():
		_fail("No se ha podido descargar. Vuelve a intentarlo más tarde.")
		return
	if not h.has_all(["v", "code", "sha", "sig"]) or int(h.code) <= CODE or not check(data, h):
		_fail("La actualización no tiene una firma válida y no se ha instalado.")
		return
	DirAccess.make_dir_recursive_absolute(DIR)
	DirAccess.remove_absolute(DIR + "intentos")
	FileAccess.open(DIR + "juego.pck", FileAccess.WRITE).store_buffer(data)
	FileAccess.open(DIR + "firma.json", FileAccess.WRITE).store_string(JSON.stringify({"v": h.v, "code": int(h.code), "sha": h.sha, "sig": h.sig}))
	progress = 1.0
	changed.emit()
	if Net.room != "":
		Game._write_save()
	await get_tree().create_timer(0.4).timeout
	restart()

func _fail(t: String) -> void:
	progress = -1.0
	error = t
	changed.emit()
