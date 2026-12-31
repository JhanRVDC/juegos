class_name Motor
extends Node
## Conexión con el motor de reglas (XMage, a través del puente de Playmat). Los dos tienen licencia MIT.
## Aquí solo hay preguntas y respuestas; cómo se ve la partida está en xtable.gd.

signal event(method: String, data: Variant)
signal lost

const PORT := 17172
var ws := WebSocketPeer.new()
var up := false
var n := 0
var waits := {}
var room := ""
var table_id := ""
var game := ""

# ---------------------------------------------------------------- el programa

static var pid := -1

## Dónde está el motor en este ordenador, o "" si aún no se ha descargado.
static func home() -> String:
	for d in [OS.get_environment("MESA_MOTOR"), OS.get_user_data_dir().path_join("motor")]:
		if d != "" and DirAccess.dir_exists_absolute(d.path_join("server/lib")):
			return d
	return ""

## Las tres partes del motor, con su huella: si no coincide, no se instala.
const PARTS := [["motor-reglas.zip", 39939850, "bf2a9c4cf17574a0d26f98d8d79a955564e86ae95fc15a330e0ceb52635a3ac6"],
	["motor-cartas.zip", 58738703, "83eec311eaca70699c58cb5bf2adedee59411657fb22126f60187c59e4b8c599"],
	["motor-java.zip", 43516251, "8b7be222868534b128ce45ea6ad06dae997fa11dc759570e84cbfb969a2972f6"]]
const FROM := ["https://jhanrvdc.github.io/juegos/motor/", "https://raw.githubusercontent.com/JhanRVDC/juegos/main/motor/"]
static var loading := false

static func dir() -> String:
	return OS.get_user_data_dir().path_join("motor")

static func installed() -> bool:
	return home() != "" and (FileAccess.file_exists(dir().path_join("listo.txt")) or OS.has_environment("MESA_MOTOR"))

## Descarga e instala. say(texto, 0..1). Devuelve "" si ha ido bien, o qué ha fallado.
static func install(say: Callable) -> String:
	if loading:
		return "Ya se está descargando"
	loading = true
	var e := await _install(say)
	loading = false
	return e

static func _install(say: Callable) -> String:
	var tmp := OS.get_user_data_dir().path_join("motor_descarga")
	DirAccess.make_dir_recursive_absolute(tmp)
	DirAccess.make_dir_recursive_absolute(dir())
	var all := 0.0
	for p in PARTS:
		all += p[1]
	var got := 0.0
	var base: Array = [OS.get_environment("MESA_MOTOR_WEB")] if OS.has_environment("MESA_MOTOR_WEB") else FROM
	for p in PARTS:
		var to := tmp.path_join(p[0])
		if _sum(to) != p[2]:
			for u in base:
				var h := Cards._http()
				h.timeout = 0
				h.use_threads = true
				h.download_file = to
				if h.request(u + p[0], [Cards.HEAD[0]]) != OK:
					h.queue_free()
					continue
				var st := {"r": null}
				h.request_completed.connect(func(a, b, _c, _d): st.r = [a, b])
				var last := 0
				var still := Time.get_ticks_msec()
				while st.r == null:
					await Cards.get_tree().create_timer(.2).timeout
					var n := h.get_downloaded_bytes()
					if n > last:
						last = n
						still = Time.get_ticks_msec()
					elif Time.get_ticks_msec() - still > 40000:
						h.cancel_request()
						break
					say.call(Lang.x("Descargando el motor: %d de %d MB") % [int((got + n) / 1048576), int(all / 1048576)], (got + n) / all * 0.92)
				h.queue_free()
				await Cards.get_tree().process_frame
				if _sum(to) == p[2]:
					break
			if _sum(to) != p[2]:
				return Lang.x("No se ha podido descargar %s. Prueba otra vez: sigue por donde iba.") % p[0]
		got += p[1]
	for p in PARTS:
		say.call(Lang.x("Instalando %s...") % p[0], 0.94)
		await Cards.get_tree().create_timer(.1).timeout
		var z := ZIPReader.new()
		if z.open(tmp.path_join(p[0])) != OK:
			return Lang.x("No se puede abrir %s") % p[0]
		var i := 0
		for f in z.get_files():
			if f.ends_with("/") or f.contains("..") or f.begins_with("/") or f.contains(":"):
				continue
			var at := dir().path_join(f)
			DirAccess.make_dir_recursive_absolute(at.get_base_dir())
			var w := FileAccess.open(at, FileAccess.WRITE)
			if w == null:
				return Lang.x("No se puede escribir en %s") % at.get_base_dir()
			w.store_buffer(z.read_file(f))
			w.close()
			i += 1
			if i % 25 == 0:
				await Cards.get_tree().process_frame
		z.close()
	for p in PARTS:
		DirAccess.remove_absolute(tmp.path_join(p[0]))
	FileAccess.open(dir().path_join("listo.txt"), FileAccess.WRITE).store_string("1")
	say.call("Listo", 1.0)
	return ""

static func _sum(f: String) -> String:
	return FileAccess.get_sha256(f) if FileAccess.file_exists(f) else ""

## Apunta un fallo en la carpeta de informes, con lo último que ha dicho el motor.
static func note(t: String) -> void:
	var at := OS.get_user_data_dir().path_join("informes")
	DirAccess.make_dir_recursive_absolute(at)
	var f := FileAccess.open(at.path_join("%s.txt" % Time.get_datetime_string_from_system().replace(":", "-")), FileAccess.WRITE)
	if f:
		f.store_string("Reuniones Mágicas %s\n%s\n\n%s\n" % [Boot.VERSION, t, diary()])

## Lo último que ha escrito el motor, para saber qué ha pasado si falla.
static func diary() -> String:
	var f := home().path_join("server/motor.log")
	if home() == "" or not FileAccess.file_exists(f):
		return "El motor no ha escrito nada."
	var l := FileAccess.get_file_as_string(f).split("\n")
	return "\n".join(l.slice(maxi(0, l.size() - 160)))

## Lo arranca por adelantado, para que al empezar la partida ya esté listo.
static func warm() -> void:
	if installed() and home() != "" and not OS.has_environment("MESA_MOTOR_URL"):
		launch()

## Nuestra parte del motor va dentro del juego: así las cartas nuevas llegan con cada versión.
static func _patch(to: String) -> void:
	var b := FileAccess.get_file_as_bytes("res://motor/reuniones.jar")
	if b.size() < 1000 or FileAccess.file_exists(to) and FileAccess.get_file_as_bytes(to) == b:
		return
	var f := FileAccess.open(to, FileAccess.WRITE)
	if f:
		f.store_buffer(b)

static func launch() -> bool:
	var h := home()
	if h == "":
		return false
	if pid > 0 and OS.is_process_running(pid):
		return true
	_patch(h.path_join("server/reuniones.jar"))
	var java := h.path_join("runtime/bin/" + ("javaw.exe" if OS.get_name() == "Windows" else "java"))
	if not FileAccess.file_exists(java):
		return false
	pid = OS.create_process(java, ["-cp", h.path_join("server/reuniones.jar"), "reuniones.Arranque", h.path_join("server"), str(OS.get_process_id())])
	return pid > 0

static func stop() -> void:
	if pid > 0 and OS.is_process_running(pid):
		OS.kill(pid)
	pid = -1

# ---------------------------------------------------------------- la conexión

func open(url := "ws://127.0.0.1:%d" % PORT, wait := 90.0) -> bool:
	var until := Time.get_ticks_msec() + int(wait * 1000)
	while Time.get_ticks_msec() < until and is_inside_tree():
		ws = WebSocketPeer.new()
		ws.inbound_buffer_size = 8 << 20
		ws.outbound_buffer_size = 1 << 20
		ws.max_queued_packets = 8192
		if ws.connect_to_url(url) == OK:
			while ws.get_ready_state() == WebSocketPeer.STATE_CONNECTING and Time.get_ticks_msec() < until:
				ws.poll()
				await get_tree().process_frame
			if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
				up = true
				return true
		await get_tree().create_timer(.7).timeout
	return false

## Por la sala, con el motor en el ordenador de otro.
var cable: Cable
static var busy := false     # hay una partida con motor en marcha: la mesa antigua se aparta

func open_far(host: String) -> bool:
	cable = Cable.new(host, Crypto.new().generate_random_bytes(5).hex_encode())
	add_child(cable)
	Net.message.connect(_far)
	cable.got.connect(_got)
	cable.gone.connect(func(): lost.emit())
	up = true
	# los estados viajan como diferencias: mucho menos que mandar
	return await ask("setCapabilities", [["stateDiffs"]], 40) != null or error != "sin respuesta"

func _far(from: String, m: Dictionary) -> void:
	if str(m.get("k", "")) == "mt" and from == cable.to and str(m.get("to", "")) == Net.pid and str(m.get("s", "")) == cable.id:
		cable.take(m)

func _send(s: String) -> void:
	if cable:
		cable.put(s)
	else:
		ws.send_text(s)

func _got(s: String) -> void:
	var j = JSON.parse_string(s)
	if not j is Dictionary:
		return
	if j.has("id") and waits.has(int(j.id)):
		waits[int(j.id)] = j
	elif j.has("method"):
		if j.method == "WATCHGAME":
			if not j.get("data") is Dictionary:
				j["data"] = {}
			j.data["gameId"] = j.get("objectId", "")
		if j.has("state") and not _whole(j):
			return
		event.emit(str(j.method), j.get("data"))

var _last := {}
var _seq := -1
## Rehace el estado completo a partir del anterior y lo que ha cambiado.
func _whole(j: Dictionary) -> bool:
	var bare_view: bool = str(j.method) in ["GAME_INIT", "GAME_UPDATE", "REPLAY_INIT", "REPLAY_UPDATE"]
	var st: Dictionary = j.state
	var v = null
	if st.has("patch"):
		if int(st.get("base", -2)) != _seq:
			tell("gameStateResync", [game, ""])
			return false
		v = apply(_last, st.patch)
		if not v is Dictionary:
			tell("gameStateResync", [game, ""])
			return false
		if bare_view:
			j["data"] = v
		else:
			if not j.get("data") is Dictionary:
				j["data"] = {}
			j.data["gameView"] = v
	else:
		v = j.get("data") if bare_view else (j.data.get("gameView") if j.get("data") is Dictionary else null)
	if v is Dictionary:
		_last = v
	_seq = int(st.get("seq", _seq))
	return true

## Un cambio: [valor] pone, [] quita, {clave: cambio}, [largo, {posición: cambio}] o ["o", {clave: cambio o 0}].
static func apply(old, p) -> Variant:
	if p is Dictionary:
		var o: Dictionary = old.duplicate() if old is Dictionary else {}
		for k in p:
			if p[k] is Array and p[k].is_empty():
				o.erase(k)
			else:
				o[k] = apply(o.get(k), p[k])
		return o
	if p is Array:
		if p.size() == 1:
			return p[0]
		if p.size() == 2 and p[0] is String:
			var o := {}
			var was: Dictionary = old if old is Dictionary else {}
			for k in p[1]:
				var q = p[1][k]
				o[k] = was.get(k) if (q is float or q is int) else apply(was.get(k), q)
			return o
		if p.size() == 2 and p[1] is Dictionary:
			var a: Array = old.duplicate() if old is Array else []
			for i in p[1]:
				var at := int(i)
				while a.size() <= at:
					a.append(null)
				a[at] = apply(a[at], p[1][i])
			a.resize(int(p[0]))
			return a
	return p

func _exit_tree() -> void:
	if cable and Net.message.is_connected(_far):
		Net.message.disconnect(_far)

var _beat := 0
## Señal de vida: sin ella, a los tres minutos el motor da por perdido a quien está pensando.
func _alive() -> void:
	if up and Time.get_ticks_msec() - _beat > 12000:
		_beat = Time.get_ticks_msec()
		tell("ping", ["", "vivo"])

func _process(_d: float) -> void:
	_alive()
	if not up or cable:
		return
	ws.poll()
	while ws.get_available_packet_count() > 0:
		_got(ws.get_packet().get_string_from_utf8())
	if ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		up = false
		lost.emit()

## Pregunta y espera. Devuelve null si falla; lo que haya pasado queda en `error`.
var error := ""
func ask(m: String, p: Array = [], wait := 60.0) -> Variant:
	n += 1
	var id := n
	waits[id] = null
	_send(JSON.stringify({"jsonrpc": "2.0", "id": id, "method": m, "params": p}))
	var until := Time.get_ticks_msec() + int(wait * 1000)
	while waits[id] == null and up and Time.get_ticks_msec() < until and is_inside_tree():
		await get_tree().process_frame
	var r = waits[id]
	waits.erase(id)
	if r == null:
		error = "sin respuesta"
		return null
	if r.has("error"):
		error = str(r.error.get("message", ""))
		push_warning("%s: %s" % [m, error])
		return null
	return r.get("result")

func tell(m: String, p: Array) -> void:
	n += 1
	_send(JSON.stringify({"jsonrpc": "2.0", "id": n, "method": m, "params": p}))

# respuestas a lo que pregunta la partida
func uuid(id = null) -> void: tell("sendPlayerUUID", [game, "", id])
func yes(v: bool) -> void: tell("sendPlayerBoolean", [game, "", v])
func number(v: int) -> void: tell("sendPlayerInteger", [game, "", v])
func text(v: String) -> void: tell("sendPlayerString", [game, "", v])
func mana(p: String, k: String) -> void: tell("sendPlayerManaType", [game, p, "", k])
func act(a: String, d = null) -> void: tell("sendPlayerAction", [a, game, "", d])

func login(who: String) -> bool:
	if await ask("connectUser", [who, "", "x"]) != true:
		return false
	room = str(await ask("serverGetMainRoomId"))
	return room.length() == 36

## Nombre que el motor admite: letras sin tilde, números y guion bajo, de 3 a 14.
static func plain_name(s: String) -> String:
	var o := Combat.rx("[^A-Za-z0-9_]").sub(bare(s), "", true).left(14)
	return o if o.length() >= 3 else (o + "_jugador").left(14)

const FLAT := {"á": "a", "é": "e", "í": "i", "ó": "o", "ú": "u", "à": "a", "è": "e", "ì": "i", "ò": "o", "ù": "u", "ä": "a", "ë": "e", "ï": "i", "ö": "o", "ü": "u", "â": "a", "ê": "e", "î": "i", "ô": "o", "û": "u", "ã": "a", "õ": "o", "ñ": "n", "ç": "c", "ý": "y", "å": "a",
	"Á": "A", "É": "E", "Í": "I", "Ó": "O", "Ú": "U", "Ä": "A", "Ë": "E", "Ï": "I", "Ö": "O", "Ü": "U", "Ñ": "N", "Ç": "C", "Â": "A", "Ê": "E", "Î": "I", "Ô": "O", "Û": "U", "æ": "ae", "Æ": "Ae", "ø": "o", "Ø": "O"}

static func bare(s: String) -> String:
	for k in FLAT:
		s = s.replace(k, FLAT[k])
	return s

## El motor busca las cartas por edición y número: se piden las que se guardaron sin ellos.
static func fill(d: Dictionary) -> void:
	var l: Array = []
	for c in d.cards:
		if str(Cards.db.get(c.id, {}).get("set", "")) == "" and not l.has({"id": c.id}):
			l.append({"id": c.id})
	var parts: Array = []
	for i in range(0, l.size(), 75):
		parts.append(["/cards/collection", {"identifiers": l.slice(i, i + 75)}])
	for q in await Cards.api_all(parts):
		for c in q.get("data", []):
			Cards.add(c)

## Nuestro mazo tal como lo quiere el motor. El comandante va en el banquillo.
static func deck(d: Dictionary) -> Dictionary:
	var o := {"name": str(d.get("name", "Mazo")), "cards": [], "sideboard": []}
	for c in d.cards:
		var k: Dictionary = Cards.db.get(c.id, {})
		var nm: String = str(k.get("n", c.n))
		# las de dos caras y las aventuras se llaman por su primera cara; las divididas, enteras
		if nm.contains(" // ") and not str(k.get("lay", "")) in ["split", "aftermath"]:
			nm = nm.get_slice(" // ", 0)
		o["sideboard" if c.get("cmd", false) else "cards"].append({"cardName": bare(nm), "setCode": str(k.get("set", "")).to_upper(), "cardNumber": str(k.get("cn", "")), "amount": int(c.q)})
	return o

## Si el motor no tiene esa edición usa otra. Devuelve el mazo listo y apunta en `lack` las que no conoce.
var lack: Array = []
func ready_deck(d: Dictionary) -> Dictionary:
	var o := deck(d)
	lack = []
	for z in ["cards", "sideboard"]:
		var l: Array = o[z]
		if l.is_empty():
			continue
		var r = await ask("lookupCards", [l])
		if not r is Array:
			continue
		var good: Array = []
		for i in l.size():
			if i < r.size() and r[i] is Dictionary and str(r[i].get("name", "")) != "":
				l[i].setCode = str(r[i].get("expansionSetCode", l[i].setCode))
				l[i].cardNumber = str(r[i].get("cardNumber", l[i].cardNumber))
				l[i].cardName = str(r[i].name)
				good.append(l[i])
			else:
				lack.append(l[i].cardName)
		o[z] = good
	await _pad(o, d)
	return o

## Si faltan cartas, el motor rechaza el mazo: el hueco se llena con tierras básicas de sus colores.
func _pad(o: Dictionary, d: Dictionary) -> void:
	var n := 0
	for z in ["cards", "sideboard"]:
		for c in o[z]:
			n += int(c.amount)
	var gap := 100 - n
	if gap <= 0 or gap > 40 or o.sideboard.is_empty():
		return
	var ci: Array = []
	for c in d.cards:
		if c.get("cmd", false):
			for x in Cards.db.get(c.id, {}).get("ci", []):
				if not ci.has(x):
					ci.append(x)
	var lands: Array = ci.map(func(x): return {"W": "Plains", "U": "Island", "B": "Swamp", "R": "Mountain", "G": "Forest"}[x])
	if lands.is_empty():
		lands = ["Wastes"]
	var add: Array = []
	for i in gap:
		var w: String = lands[i % lands.size()]
		var at: Array = add.filter(func(c): return c.cardName == w)
		if at.size() > 0:
			at[0].amount += 1
		else:
			add.append({"cardName": w, "setCode": "", "cardNumber": "", "amount": 1})
	var r = await ask("lookupCards", [add])
	for i in add.size():
		if r is Array and i < r.size() and r[i] is Dictionary:
			o.cards.append({"cardName": str(r[i].name), "setCode": str(r[i].expansionSetCode), "cardNumber": str(r[i].cardNumber), "amount": add[i].amount})

## Crea la mesa con sus asientos. seats: [{"name", "ai", "deck"}], el primero soy yo.
func make_table(title: String, seats: Array) -> bool:
	var t = await ask("roomCreateTable", ["", room, {"name": title, "gameType": "Commander Free For All" if seats.size() > 2 else "Commander Two Player Duel", "deckType": "Variant Magic - Freeform Commander",
		"winsNeeded": 1, "freeMulligans": 1, "matchTimeLimit": "NONE", "matchBufferTime": "NONE", "attackOption": "MULTIPLE", "range": "ALL",
		"rollbackTurnsAllowed": true, "spectatorsAllowed": true, "customStartLifeEnabled": true, "customStartLife": 40, "customStartHandSizeEnabled": false, "playerTypes": seats.map(func(s): return "COMPUTER_MAD" if s.ai else "HUMAN")}])
	if not t is Dictionary:
		return false
	table_id = str(t.tableId)
	return true

func sit(who: String, ai: bool, d: Dictionary, skill := 2) -> bool:
	return await ask("roomJoinTable", ["", room, table_id, who, "COMPUTER_MAD" if ai else "HUMAN", skill, d, ""], 90) == true

func start() -> bool:
	return await ask("matchStart", ["", room, table_id], 90) == true
