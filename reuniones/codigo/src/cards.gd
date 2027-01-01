extends Node
## Datos e imágenes de cartas (Scryfall), con caché en disco, y lectura de listas de mazo.

signal card_ready(id: String)
signal image_ready(key: String)
signal symbol_ready
signal cards_failed(ids: Array)

const API := "https://api.scryfall.com"
const HEAD := ["User-Agent: ReunionesMagicas/1.3", "Accept: application/json", "Content-Type: application/json"]

var db := {}
var tex := {}
var want := {}
var asked := {}
var img_queue: Array = []
var img_busy := 0
var img_fail := {}
var dirty := false
var proxy_host := ""
var proxy_port := 0

var moxfield := "https://api2.moxfield.com"

## Trae los mazos y ajustes de cuando el juego se llamaba de otra forma.
## Carpeta de la cuenta abierta. Las imágenes son comunes a todas.
var base := "user://"

func _migrate() -> void:
	var old := OS.get_data_dir().path_join("Godot/app_userdata/La Mesa del Comandante")
	if FileAccess.file_exists("user://perfil.json") or DirAccess.dir_exists_absolute("user://cuentas") or not DirAccess.dir_exists_absolute(old):
		return
	for d in ["", "mazos", "salas", "img"]:
		DirAccess.make_dir_recursive_absolute("user://" + d)
		for f in DirAccess.get_files_at(old.path_join(d)):
			if d != "" or f.ends_with(".json") or f.ends_with(".txt"):
				DirAccess.copy_absolute(old.path_join(d).path_join(f), ("user://" + d).path_join(f))

func _ready() -> void:
	_migrate()
	if OS.has_environment("MESA_MOX"):
		moxfield = OS.get_environment("MESA_MOX")
	DirAccess.make_dir_recursive_absolute("user://img")
	if FileAccess.file_exists("user://cartas.json"):
		var j = JSON.parse_string(FileAccess.get_file_as_string("user://cartas.json"))
		if j is Dictionary:
			db = j
	var p := OS.get_environment("MESA_PROXY")
	if p != "":
		proxy_host = p.split(":")[0]
		proxy_port = int(p.split(":")[1])
	var t := Timer.new()
	t.wait_time = 0.35
	t.autostart = true
	t.timeout.connect(_tick)
	add_child(t)

func _tick() -> void:
	if dirty:
		dirty = false
		var f := FileAccess.open("user://cartas.json", FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify(db))
	if want.size() > 0 and _flying == 0:
		var ids: Array = want.keys().slice(0, 75)
		for i in ids:
			want.erase(i)
		var l: Array = []
		for i in ids:
			l.append({"id": i})
		var r := await api("/cards/collection", {"identifiers": l})
		if r.has("data"):
			for c in r.data:
				add(c)
		else:
			cards_failed.emit(ids)
			await get_tree().create_timer(6.0).timeout
			for i in ids:
				if not db.has(i):
					asked.erase(i)

func _http() -> HTTPRequest:
	var h := HTTPRequest.new()
	h.timeout = 25
	if proxy_host != "":
		h.set_https_proxy(proxy_host, proxy_port)
	add_child(h)
	return h

## Hasta cuatro peticiones a la vez, con una décima entre una y otra, que es lo que pide Scryfall.
var _flying := 0
var _slot := 0
func api(path: String, body = null) -> Dictionary:
	while _flying >= 4:
		await get_tree().process_frame
	_flying += 1
	var turn := maxi(Time.get_ticks_msec(), _slot + 100)
	_slot = turn
	if turn > Time.get_ticks_msec():
		await get_tree().create_timer((turn - Time.get_ticks_msec()) / 1000.0).timeout
	var r := await _api(path, body)
	_flying -= 1
	return r

## Varias a la vez. Devuelve las respuestas en el mismo orden.
func api_all(l: Array) -> Array:
	var out: Array = []
	out.resize(l.size())
	var left := [l.size()]
	for i in l.size():
		var one := func():
			out[i] = await api(l[i][0], l[i][1] if l[i].size() > 1 else null)
			left[0] -= 1
		one.call()
	while left[0] > 0:
		await get_tree().process_frame
	return out

func _api(path: String, body = null) -> Dictionary:
	var out := {}
	for attempt in 3:
		var h := _http()
		var err := h.request(API + path, HEAD, HTTPClient.METHOD_GET if body == null else HTTPClient.METHOD_POST, "" if body == null else JSON.stringify(body))
		if err != OK:
			h.queue_free()
			out = {"object": "error", "net": true}
			break
		var r: Array = await h.request_completed
		h.queue_free()
		if r[0] == HTTPRequest.RESULT_SUCCESS and r[1] != 429 and r[1] < 500:
			var j = JSON.parse_string(r[3].get_string_from_utf8())
			out = j if j is Dictionary else {"object": "error"}
			break
		out = {"object": "error", "net": true}
		await get_tree().create_timer(1.0 + attempt).timeout
	return out

func add(c: Dictionary) -> Dictionary:
	var k := {
		"id": c.id, "n": c.get("name", "?"), "type": c.get("type_line", ""),
		"mana": c.get("mana_cost", ""), "cmc": c.get("cmc", 0), "ci": c.get("color_identity", []),
		"leg": c.get("legalities", {}).get("commander", ""), "faces": [], "tk": [], "lang": c.get("lang", "en"),
		"pn": c.get("printed_name", ""), "set": c.get("set", ""), "cn": c.get("collector_number", ""), "lay": c.get("layout", ""), "rk": int(c.get("edhrec_rank", 0) if c.get("edhrec_rank") != null else 0), "tok": c.get("layout", "") in ["token", "double_faced_token", "emblem"],
	}
	var two: bool = c.has("card_faces") and c.card_faces.size() > 1 and c.card_faces[0].has("image_uris")
	if two:
		for f in c.card_faces:
			k.faces.append(_face(f, f.get("image_uris", {})))
	else:
		var f := _face(c, c.get("image_uris", {}))
		if c.has("card_faces"):
			var tx: Array = []
			for q in c.card_faces:
				tx.append(q.get("name", "") + "  " + q.get("mana_cost", "") + "\n" + q.get("oracle_text", ""))
			f.text = "\n\n".join(tx)
			f["or"] = "\n".join(c.card_faces.map(func(q): return q.get("oracle_text", "")))
		k.faces.append(f)
	if k.pn == "" and two:
		k.pn = c.card_faces[0].get("printed_name", "")
	for p in c.get("all_parts", []):
		if p.get("component") == "token":
			k.tk.append({"id": p.id, "n": p.name, "type": p.get("type_line", "")})
	if str(k.mana) == "" and c.has("card_faces"):
		k.mana = c.card_faces[0].get("mana_cost", "")
	db[k.id] = k
	asked[k.id] = true
	dirty = true
	card_ready.emit(k.id)
	return k

func _face(f: Dictionary, u: Dictionary) -> Dictionary:
	return {
		"n": f.get("printed_name", f.get("name", "")), "type": f.get("printed_type_line", f.get("type_line", "")),
		"text": f.get("printed_text", f.get("oracle_text", "")), "p": f.get("power", ""), "t": f.get("toughness", ""),
		"l": f.get("loyalty", ""), "or": f.get("oracle_text", ""), "img": u.get("normal", ""), "art": u.get("art_crop", ""),
	}

func get_card(id: String) -> Dictionary:
	if db.has(id):
		if not db[id].faces[0].has("or") and not asked.has(id):
			asked[id] = true
			want[id] = true
		return db[id]
	if id != "" and not asked.has(id):
		asked[id] = true
		want[id] = true
	return {}

func face(id: String, i: int) -> Dictionary:
	var c := get_card(id)
	if c.is_empty():
		return {}
	return c.faces[clampi(i, 0, c.faces.size() - 1)]

func display_name(id: String, fallback := "") -> String:
	var c: Dictionary = db.get(id, {})
	if c.is_empty():
		return fallback
	return c.pn if c.pn != "" else c.n

func image(id: String, i := 0, kind := "img") -> Texture2D:
	var f := face(id, i)
	var url := str(f.get("img" if kind == "big" else kind, ""))
	if not url.begins_with("https://cards.scryfall.io/"):
		return null
	if kind == "big":
		url = url.replace("/normal/", "/large/")
	var key := "%s_%d_%s" % [id, mini(i, db[id].faces.size() - 1), kind]
	if tex.has(key):
		return tex[key]
	if img_fail.get(key, 0) > Time.get_ticks_msec():
		return null
	tex[key] = null
	img_queue.push_front([key, url])
	_pump()
	return null

## La ilustración de una carta solo por su número de Scryfall, aunque no se conozca aún la carta.
func art_of(sid: String) -> Texture2D:
	var key := sid + "_0_art"
	if tex.has(key):
		return tex[key]
	if sid.length() != 36 or img_fail.get(key, 0) > Time.get_ticks_msec():
		return null
	tex[key] = null
	img_queue.push_front([key, "https://cards.scryfall.io/art_crop/front/%s/%s/%s.jpg" % [sid[0], sid[1], sid]])
	_pump()
	return null

func _pump() -> void:
	while img_queue.size() > 0:
		# las que solo se guardan por adelantado dejan siempre huecos libres para las que se están mirando
		var early: bool = img_queue[0].size() > 2
		if img_busy >= 10 or early and img_early >= 5:
			return
		if early:
			img_early += 1
		_load(img_queue.pop_front())

var img_early := 0
var _idle: Array = []        # conexiones abiertas con Scryfall, para no saludar en cada imagen

## Baja una imagen por una conexión ya abierta. Vacío si falla.
func _grab(url: String) -> PackedByteArray:
	const HOST := "cards.scryfall.io"
	var out := PackedByteArray()
	var end := Time.get_ticks_msec() + 20000
	for turn in 2:
		var c: HTTPClient = null
		while _idle.size() > 0 and c == null:
			c = _idle.pop_back()
			c.poll()
			if c.get_status() != HTTPClient.STATUS_CONNECTED:
				c = null
		var old := c != null
		if c == null:
			c = HTTPClient.new()
			c.read_chunk_size = 1 << 18
			if proxy_host != "":
				c.set_https_proxy(proxy_host, proxy_port)
			if c.connect_to_host(HOST, 443, TLSOptions.client()) != OK:
				return out
			while c.get_status() in [HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING]:
				c.poll()
				await get_tree().process_frame
				if Time.get_ticks_msec() > end:
					return out
		if c.get_status() != HTTPClient.STATUS_CONNECTED or c.request(HTTPClient.METHOD_GET, url.trim_prefix("https://" + HOST), [HEAD[0], "Accept: image/*"]) != OK:
			if old:
				continue
			return out
		while c.get_status() == HTTPClient.STATUS_REQUESTING:
			c.poll()
			await get_tree().process_frame
			if Time.get_ticks_msec() > end:
				return out
		var fine := c.has_response() and c.get_response_code() == 200
		while c.get_status() == HTTPClient.STATUS_BODY:
			c.poll()
			var b := c.read_response_body_chunk()
			if b.size() > 0:
				out.append_array(b)
			else:
				await get_tree().process_frame
			if Time.get_ticks_msec() > end or out.size() > 8 << 20:
				return PackedByteArray()
		if c.get_status() == HTTPClient.STATUS_CONNECTED:
			_idle.append(c)
		if fine and out.size() > 0:
			return out
		out = PackedByteArray()
		# una conexión vieja puede haberse cerrado: se prueba una vez con otra nueva
		if not old:
			return out
	return out

func _load(j: Array) -> void:
	img_busy += 1
	var path: String = "user://img/" + j[0] + ".jpg"
	var data := PackedByteArray()
	if FileAccess.file_exists(path):
		data = FileAccess.get_file_as_bytes(path)
		await get_tree().process_frame
	var im := Image.new()
	if j.size() > 2 and not data.is_empty():
		img_busy -= 1
		img_early -= 1
		_pump()
		return
	if data.is_empty() or im.load_jpg_from_buffer(data) != OK:
		data = await _grab(j[1]) if j[1].begins_with("https://cards.scryfall.io/") else PackedByteArray()
		if data.is_empty():
			var h := _http()
			if h.request(j[1], [HEAD[0], "Accept: image/*"]) == OK:
				var r: Array = await h.request_completed
				if r[0] == HTTPRequest.RESULT_SUCCESS and r[1] == 200:
					data = r[3]
			h.queue_free()
		# las adelantadas se guardan sin abrirlas, para no dar tirones
		var good: bool = data.size() > 2000 and data[0] == 0xFF and data[1] == 0xD8 if j.size() > 2 else im.load_jpg_from_buffer(data) == OK
		if good:
			var f := FileAccess.open(path, FileAccess.WRITE)
			if f:
				f.store_buffer(data)
	img_busy -= 1
	if j.size() > 2:
		img_early -= 1
		_pump()
		return
	if im.is_empty():
		tex.erase(j[0])
		img_fail[j[0]] = Time.get_ticks_msec() + 8000
		get_tree().create_timer(8.5).timeout.connect(func(): image_ready.emit(j[0]))
	else:
		im.generate_mipmaps()
		tex[j[0]] = ImageTexture.create_from_image(im)
		image_ready.emit(j[0])
	_pump()

# ---------------------------------------------------------------- mazos

static func parse(text: String) -> Array:
	var out: Array = []
	var section := "main"
	var rx := RegEx.create_from_string("^(?:(\\d+)\\s*[xX]?\\s+)?(.+?)$")
	var rs := RegEx.create_from_string("\\s+[\\(\\[]([A-Za-z0-9]{2,6})[\\)\\]](?:\\s+([A-Za-z0-9★†\\-]+))?")
	var tag := RegEx.create_from_string("\\[([^\\]]*)\\]")
	for raw in text.split("\n"):
		var l := raw.strip_edges()
		if l == "" or l.begins_with("//"):
			continue
		var low := l.to_lower().trim_prefix("#").strip_edges().trim_suffix(":")
		var hr := RegEx.create_from_string("\\s*\\(\\d+\\)$")
		low = hr.sub(low, "")
		if low in ["commander", "commanders", "comandante", "comandantes"]:
			section = "cmd"
			continue
		if low in ["sideboard", "banquillo", "maybeboard", "considering", "tokens", "fichas", "attractions", "stickers", "about"]:
			section = "skip"
			continue
		if low in ["deck", "mainboard", "main", "mazo", "companion", "creatures", "lands", "artifacts", "enchantments", "instants", "sorceries", "planeswalkers", "battles", "criaturas", "tierras", "artefactos", "encantamientos", "instantáneos", "conjuros"]:
			section = "main"
			continue
		if l.begins_with("#") or low.begins_with("name "):
			continue
		var side := section == "skip"
		if l.to_upper().begins_with("SB:"):
			side = true
			l = l.substr(3).strip_edges()
		var cmd := section == "cmd"
		if l.contains("*CMDR*"):
			cmd = true
		var m := rx.search(l)
		if m == null:
			continue
		var q := int(m.get_string(1)) if m.get_string(1) != "" else 1
		var n := m.get_string(2)
		var cut := n.find("^")
		if cut > 0:
			n = n.substr(0, cut)
		var st := ""
		var num := ""
		var s := rs.search(n)
		var tail := n
		if s:
			st = s.get_string(1).to_lower()
			num = s.get_string(2)
			tail = n.substr(s.get_start())
			n = n.substr(0, s.get_start())
		for t in tag.search_all(tail):
			var tt := t.get_string(1).to_lower()
			if tt.begins_with("commander"):
				cmd = true
			elif tt.contains("maybeboard") or tt.contains("sideboard") or tt.contains("noDeck".to_lower()):
				side = true
		cut = n.find("[")
		if cut > 0:
			n = n.substr(0, cut)
		cut = n.find("*")
		if cut > 0:
			n = n.substr(0, cut)
		n = n.strip_edges()
		if n == "" or q <= 0:
			continue
		out.append({"q": mini(q, 99), "n": n, "set": st, "num": num, "cmd": cmd, "side": side})
	return out

func _collect(idents: Array) -> Dictionary:
	var found := {}
	var parts: Array = []
	var ask: Array = []
	for x in idents:
		if x.has("id") and db.has(x.id) and db[x.id].get("faces", []).size() > 0 and str(db[x.id].faces[0].get("or", "")) + str(db[x.id].get("type", "")) != "":
			found[_ident_key(x)] = db[x.id]
		else:
			ask.append(x)
	for i in range(0, ask.size(), 75):
		parts.append(ask.slice(i, i + 75))
	var got: Array = await api_all(parts.map(func(p): return ["/cards/collection", {"identifiers": p}]))
	for i in parts.size():
		var part: Array = parts[i]
		var r: Dictionary = got[i]
		if not r.has("data"):
			return {"error": true}
		var nf := {}
		for x in r.get("not_found", []):
			nf[_ident_key(x)] = true
		var d := 0
		for p in part:
			if nf.has(_ident_key(p)):
				continue
			if d < r.data.size():
				found[_ident_key(p)] = add(r.data[d])
				d += 1
	return found

static func _ident_key(x: Dictionary) -> String:
	return (str(x.get("id", "")) + "|" + str(x.get("name", "")) + "|" + str(x.get("set", "")) + "|" + str(x.get("collector_number", ""))).to_lower()

static func _front(n: String) -> String:
	var p := n.replace("//", "/").split("/")
	return p[0].strip_edges()

# ---- imágenes por enlace (tapetes y reversos)

signal web_ready(key: String)
var web_tex := {}

## what: "mat" o "back". Devuelve null mientras se descarga.
func web_image(url: String, what: String) -> Texture2D:
	if not url.begins_with("https://"):
		return null
	var key := what + url
	if web_tex.has(key):
		return web_tex[key]
	web_tex[key] = null
	load_web(url, what)
	return null

func load_web(url: String, what: String) -> String:
	var key := what + url
	var path := "user://img/w4_%s.jpg" % key.sha256_text().left(24)
	# el guardado por versiones anteriores, más pequeño: vale mientras llega el bueno
	var old := "user://img/w_%s.jpg" % key.sha256_text().left(24)
	var im := Image.new()
	if FileAccess.file_exists(path):
		im = await _off(func(): return _ready_jpg(path))
	else:
		im = null
	if im == null:
		if FileAccess.file_exists(old) and web_tex.get(key) == null:
			var o: Image = await _off(func(): return _ready_jpg(old))
			if o:
				web_tex[key] = ImageTexture.create_from_image(o)
				web_ready.emit(key)
		var u := url
		im = null
		for step in 2:
			var h := _http()
			h.body_size_limit = 60000000
			h.timeout = 120
			if h.request(u, [HEAD[0], "Accept: image/*,text/html"]) != OK:
				h.queue_free()
				return "Ese enlace no es válido. Tiene que empezar por https://"
			var r: Array = await h.request_completed
			h.queue_free()
			if r[0] == HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:
				return "La imagen pesa demasiado. El máximo son 60 MB."
			if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200:
				return "No he podido descargar la imagen (%s)." % ("error %d" % r[1] if r[0] == 0 else "sin respuesta")
			var raw: PackedByteArray = r[3]
			im = await _off(func(): return _fit_web(decode(raw), what, path))
			if im:
				break
			# es una página: se busca su imagen principal
			var m := RegEx.create_from_string("<meta[^>]+(?:property|name)=[\"'](?:og:image|twitter:image)[\"'][^>]+content=[\"'](https://[^\"']+)").search(r[3].get_string_from_utf8().left(400000))
			if m == null:
				break
			u = m.get_string(1).replace("&amp;", "&")
		if im == null:
			return "Ahí no hay ninguna imagen JPG, PNG o WebP. Copia la dirección de la imagen, no la de la página."
	web_tex[key] = ImageTexture.create_from_image(im)
	web_ready.emit(key)
	return ""

## Hace un trabajo pesado en otro hilo y espera el resultado.
func _off(job: Callable) -> Variant:
	var box := [null]
	var id := WorkerThreadPool.add_task(func(): box[0] = job.call())
	while not WorkerThreadPool.is_task_completed(id):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(id)
	return box[0]

static func _ready_jpg(path: String) -> Image:
	var im := Image.new()
	if im.load(path) != OK:
		return null
	im.generate_mipmaps()
	return im

## Recorta el reverso a la forma de una carta y deja la imagen, como mucho, en 4K.
static func _fit_web(im: Image, what: String, path: String) -> Image:
	if im == null:
		return null
	im.decompress()
	if im.detect_alpha() != Image.ALPHA_NONE:
		# lo transparente queda sobre un fondo oscuro
		im.convert(Image.FORMAT_RGBA8)
		var under := Image.create(im.get_width(), im.get_height(), false, Image.FORMAT_RGBA8)
		under.fill(Color("2a2521"))
		under.blend_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i.ZERO)
		im = under
	im.convert(Image.FORMAT_RGB8)
	if what in ["back", "card"]:
		var w := mini(im.get_width(), int(im.get_height() / CardView.RATIO))
		var hh := mini(im.get_height(), int(w * CardView.RATIO))
		im = im.get_region(Rect2i((im.get_width() - w) / 2, (im.get_height() - hh) / 2, w, hh))
	var k: float = ({"mat": 3840.0, "back": 2160.0}.get(what, 1500.0)) / maxf(im.get_width(), im.get_height())
	if k < 1.0:
		im.resize(maxi(1, int(im.get_width() * k)), maxi(1, int(im.get_height() * k)), Image.INTERPOLATE_LANCZOS)
	im.save_jpg(path, 0.95)
	im.generate_mipmaps()
	return im

static func decode(b: PackedByteArray) -> Image:
	if b.size() < 16:
		return null
	var im := Image.new()
	var e := ERR_INVALID_DATA
	if b[0] == 0xFF and b[1] == 0xD8:
		e = im.load_jpg_from_buffer(b)
	elif b[0] == 0x89 and b[1] == 0x50:
		e = im.load_png_from_buffer(b)
	elif b.slice(8, 12).get_string_from_ascii() == "WEBP":
		e = im.load_webp_from_buffer(b)
	if e != OK or im.is_empty() or im.get_width() > 12000 or im.get_height() > 12000:
		return null
	return im

## Imagen propia de una ficha. "card" es la carta entera; "tok", solo la ilustración.
func own_art(d: Dictionary) -> Texture2D:
	var u := str(d.get("im", ""))
	return web_image(u, "card" if d.get("imf", false) else "tok") if u != "" else null

## Reverso de las cartas de un jugador.
func back_of(p: String) -> Texture2D:
	var t := web_image(str(Game.state(p).get("back", "")), "back")
	return t if t else UI.back()

# ---- enlaces

## Qué hay en el texto pegado: ["moxfield"|"perfil"|"archidekt"|"", id]
static func link_kind(t: String) -> Array:
	t = t.strip_edges()
	if t.contains("\n") or t.contains(" "):
		return ["", ""]
	for p in [["moxfield", "moxfield\\.com/decks/([A-Za-z0-9_\\-]{10,})"], ["perfil", "moxfield\\.com/users/([^/?#]+)"], ["archidekt", "archidekt\\.com/(?:api/)?decks/(\\d+)"]]:
		var m := RegEx.create_from_string(p[1]).search(t)
		if m:
			return [p[0], m.get_string(1)]
	return ["", ""]

const NO_WEB := "%s no responde. Si hay fútbol puede estar bloqueado: usa un mazo guardado o que te lo pase un amigo en la sala."

func _web(url: String) -> Dictionary:
	var h := _http()
	if h.request(url, [HEAD[0], HEAD[1]]) != OK:
		h.queue_free()
		return {"code": 0}
	var r: Array = await h.request_completed
	h.queue_free()
	if r[0] != HTTPRequest.RESULT_SUCCESS:
		return {"code": 0}
	var js := JSON.new()
	var good: bool = r[1] == 200 and js.parse(r[3].get_string_from_utf8()) == OK
	return {"code": r[1], "json": js.data if good else null}

func _web_error(r: Dictionary, site: String) -> String:
	match int(r.code):
		0:
			return NO_WEB % site
		404:
			return "Ese enlace no existe o el mazo es privado."
		200:
			return "No entiendo lo que ha respondido %s. Pega la lista de cartas." % site
	return "%s no ha dejado leer el mazo (error %d). Ábrelo en el navegador, copia la lista con More, Download / Export, y pégala aquí." % [site, int(r.code)]

## Lee un mazo por su enlace: {name, by, src, rows} o {error}
func read_link(kind: String, id: String) -> Dictionary:
	if kind == "pack":
		return Pack.deck(id)
	if kind == "moxfield":
		var r := await _web(moxfield + "/v3/decks/all/" + id)
		if not r.get("json") is Dictionary:
			return {"error": _web_error(r, "Moxfield")}
		return from_moxfield(r.json, id)
	var a := await _web("https://archidekt.com/api/decks/%s/" % id)
	if not a.get("json") is Dictionary:
		return {"error": _web_error(a, "Archidekt")}
	return from_archidekt(a.json, id)

static func from_moxfield(j: Dictionary, id: String) -> Dictionary:
	var rows: Array = []
	var boards: Dictionary = j.get("boards", j)
	for b in ["commanders", "partners", "companions", "mainboard"]:
		var x = boards.get(b)
		if not x is Dictionary:
			continue
		var l: Dictionary = x.get("cards", x) if x.get("cards") is Dictionary else x
		for k in l:
			if not l[k] is Dictionary or not l[k].get("card") is Dictionary:
				continue
			var c: Dictionary = l[k].card
			if b == "companions":
				continue
			rows.append({"q": int(l[k].get("quantity", 1)), "n": str(c.get("name", "")), "sid": str(c.get("scryfall_id", "")), "set": "", "num": "", "cmd": b != "mainboard", "side": false})
	if rows.is_empty():
		return {"error": "Ese mazo está vacío o ha cambiado el formato de Moxfield. Pega la lista de cartas."}
	var by = j.get("createdByUser")
	return {"name": str(j.get("name", "Mazo")), "by": str(by.get("userName", "")) if by is Dictionary else "", "src": "https://moxfield.com/decks/" + id, "rows": rows}

static func from_archidekt(j: Dictionary, id: String) -> Dictionary:
	var out := {}
	var top := {"Commander": true}
	for c in j.get("categories", []):
		if not c.get("includedInDeck", true):
			out[c.name] = true
	var rows: Array = []
	for x in j.get("cards", []):
		var cats: Array = x.get("categories", []) if x.get("categories") is Array else []
		if x.get("deletedAt") != null or cats.any(func(k): return out.has(k)):
			continue
		rows.append({"q": int(x.quantity), "n": x.card.oracleCard.name, "sid": x.card.uid, "set": "", "num": "", "cmd": cats.any(func(k): return top.has(k)), "side": false})
	if rows.is_empty():
		return {"error": "Ese mazo está vacío."}
	var o = j.get("owner")
	return {"name": str(j.get("name", "Mazo")), "by": str(o.get("username", "")) if o is Dictionary else "", "src": "https://archidekt.com/decks/" + id, "rows": rows}

## Mazos públicos de un perfil: {decks:[{id,name}]} o {error}
func read_profile(user: String) -> Dictionary:
	var decks: Array = []
	for pg in range(1, 6):
		var r := await _web(moxfield + "/v2/decks/search?pageNumber=%d&pageSize=100&sortType=updated&sortDirection=descending&authorUserNames=%s" % [pg, user.uri_encode()])
		if not r.get("json") is Dictionary or not r.json.get("data") is Array:
			return {"error": _web_error(r, "Moxfield")}
		for d in r.json.data:
			if str(d.get("format", "commander")).to_lower().contains("commander"):
				decks.append({"id": str(d.publicId), "name": str(d.name)})
		if pg >= int(r.json.get("totalPages", 1)):
			break
	if decks.is_empty():
		return {"error": "Ese perfil no tiene mazos públicos de Commander."}
	return {"decks": decks}

## Descarga ya las imágenes para poder jugar aunque luego fallen las webs.
func preload_deck(cards: Array) -> void:
	for c in cards:
		var k: Dictionary = db.get(c.id, {})
		for i in k.get("faces", []).size():
			if not FileAccess.file_exists("user://img/%s_%d_img.jpg" % [c.id, i]):
				_save_only("%s_%d_img" % [c.id, i], k.faces[i].img)
		if c.cmd:
			image(c.id, 0, "art")

func _save_only(key: String, url: String) -> void:
	if url.begins_with("https://cards.scryfall.io/") and not tex.has(key):
		img_queue.append([key, url, true])
		_pump()

## La versión grande, para tenerla ya en el disco cuando se pase el ratón.
func early_big(id: String, i := 0) -> void:
	var f := face(id, i)
	var url := str(f.get("img", ""))
	var key := "%s_%d_big" % [id, i]
	if url == "" or _seen_big.has(key):
		return
	_seen_big[key] = true
	if not FileAccess.file_exists("user://img/%s.jpg" % key) and not tex.has(key):
		img_queue.append([key, url.replace("/normal/", "/large/"), true])
		_pump()
var _seen_big := {}

func pending_images() -> int:
	return img_queue.size() + img_busy

## Devuelve {cards:[{id,n,q,cmd}], missing:[...]} o {error:"..."}
func resolve(text: String, lang: String, progress: Callable) -> Dictionary:
	var rows := parse(text)
	var main := rows.filter(func(r): return not r.side or r.cmd)
	# MTGO pone el comandante en el banquillo: si faltan cartas, se aprovecha.
	var total := 0
	for r in main:
		total += r.q
	var side := rows.filter(func(r): return r.side and not r.cmd)
	var side_n := 0
	for r in side:
		side_n += r.q
	if total + side_n == 100 and side_n in [1, 2]:
		for r in side:
			r.cmd = true
			main.append(r)
	if main.is_empty():
		return {"error": "Eso no es un enlace de Moxfield o Archidekt ni una lista de cartas."}
	return await resolve_rows(main, lang, progress)

func resolve_rows(main: Array, lang: String, progress: Callable) -> Dictionary:
	progress.call("Buscando %d cartas..." % main.size())
	var first: Array = []
	var used := {}
	for r in main:
		var id := {"id": r.sid} if r.get("sid", "") != "" else {"collector_number": r.num, "set": r.set} if r.set != "" and r.num != "" else {"name": _front(r.n)}
		r["key"] = _ident_key(id)
		if not used.has(r.key):
			used[r.key] = true
			first.append(id)
	var got := await _collect(first)
	if got.has("error"):
		return {"error": "No se pudo conectar con Scryfall. Revisa internet y vuelve a intentarlo."}
	var second: Array = []
	used = {}
	for r in main:
		# un número de colección equivocado no debe colar otra carta
		if got.has(r.key):
			var cn: String = got[r.key].n.to_lower()
			if r.get("sid", "") != "" or r.set == "" or r.num == "" or cn.begins_with(_front(r.n).to_lower()) or got[r.key].pn.to_lower() == r.n.to_lower():
				r["card"] = got[r.key]
				continue
		r["key"] = _ident_key({"name": _front(r.n)})
		if not used.has(r.key):
			used[r.key] = true
			second.append({"name": _front(r.n)})
	if second.size() > 0:
		got = await _collect(second)
		if got.has("error"):
			return {"error": "Se cortó la conexión con Scryfall. Vuelve a intentarlo."}
		for r in main:
			if not r.has("card") and got.has(r.key):
				r["card"] = got[r.key]
	var missing: Array = []
	var tries := 0
	for r in main:
		if r.has("card"):
			continue
		tries += 1
		if tries <= 40:
			progress.call("Buscando \"%s\"..." % r.n)
			var s := await api("/cards/search?q=" + ("!\"%s\" lang:%s" % [_front(r.n), lang if lang != "en" else "es"]).uri_encode())
			if s.has("data") and s.data.size() > 0:
				r["card"] = add(s.data[0])
				continue
			var f := await api("/cards/named?fuzzy=" + _front(r.n).uri_encode())
			if f.get("object") == "card":
				r["card"] = add(f)
				continue
		missing.append(r.n)
	if lang != "en":
		progress.call("Buscando las cartas en tu idioma...")
		await to_language(main, lang)
	var by := {}
	var cards: Array = []
	for r in main:
		if not r.has("card"):
			continue
		var k: String = r.card.id + str(r.cmd)
		if by.has(k):
			by[k].q += r.q
		else:
			by[k] = {"id": r.card.id, "n": r.card.n, "q": r.q, "cmd": r.cmd}
			cards.append(by[k])
	return {"cards": cards, "missing": missing}

## Cambia cada carta por su edición impresa en ese idioma, si existe.
func to_language(rows: Array, lang: String) -> void:
	var names: Array = []
	# las que ya están en ese idioma no se vuelven a pedir, ni las que se sabe que no existen
	var have := {}
	for k in db.values():
		if k.get("lang", "") == lang and not k.get("tok", false):
			have[k.n] = k
	var none: Dictionary = _untranslated(lang)
	for r in rows:
		if not r.has("card") or r.card.get("lang", "") == lang or none.has(r.card.n):
			continue
		if have.has(r.card.n):
			var tk0: Array = r.card.tk
			r["card"] = have[r.card.n]
			if r.card.tk.is_empty():
				r.card.tk = tk0
		elif not names.has(r.card.n):
			names.append(r.card.n)
	if names.is_empty():
		return
	# paquetes que quepan en una búsqueda, todos a la vez: primero ediciones
	# normales, fáciles de leer; luego, lo que haya
	var got := {}
	var sure := {}
	for extra in ["-is:universesbeyond -border:borderless -is:showcase -is:fullart ", ""]:
		var packs: Array = [[]]
		var long := 0
		for n in names:
			if got.has(n):
				continue
			if long + n.length() + 7 > 700 or packs[-1].size() >= 20:
				packs.append([])
				long = 0
			packs[-1].append(n)
			long += n.length() + 7
		if packs[0].is_empty():
			break
		var ans: Array = await api_all(packs.map(func(p): return ["/cards/search?unique=cards&order=released&q=" + ("lang:%s %s(%s)" % [lang, extra, " or ".join(p.map(func(n): return "!\"%s\"" % n))]).uri_encode()]))
		for i in packs.size():
			if extra == "" and not ans[i].get("net", false):
				for n in packs[i]:
					sure[n] = true
			for c in ans[i].get("data", []):
				if c.get("lang") == lang and c.get("image_status", "") in ["highres_scan", "lowres"]:
					got[c.name] = [0, c]
	for r in rows:
		if r.has("card") and got.has(r.card.n):
			var tk: Array = r.card.tk
			r["card"] = add(got[r.card.n][1])
			if r.card.tk.is_empty():
				r.card.tk = tk
	for n in sure:
		if not got.has(n):
			none[n] = true
	var f := FileAccess.open("user://sin_%s.json" % lang, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"day": int(Time.get_unix_time_from_system() / 86400), "n": none.keys()}))

## Cartas que no existen en ese idioma. Se vuelve a mirar cada mes, por si salen.
var _none := {}
func _untranslated(lang: String) -> Dictionary:
	if not _none.has(lang):
		_none[lang] = {}
		var j = JSON.parse_string(FileAccess.get_file_as_string("user://sin_%s.json" % lang)) if FileAccess.file_exists("user://sin_%s.json" % lang) else null
		if j is Dictionary and int(Time.get_unix_time_from_system() / 86400) - int(j.get("day", 0)) < 30:
			for n in j.n:
				_none[lang][n] = true
	return _none[lang]

func to_english(rows: Array) -> void:
	var ids: Array = []
	for r in rows:
		if r.card.get("lang", "es") != "en":
			ids.append({"name": str(r.card.n).split(" // ")[0]})
	var got := await _collect(ids) if ids.size() > 0 else {}
	if got.has("error"):
		return
	var by := {}
	for q in got.values():
		by[q.n] = q
	for r in rows:
		if by.has(r.card.n):
			r["card"] = by[r.card.n]

static func is_type(id: String, t: String) -> bool:
	return Cards.db.get(id, {}).get("type", "").contains(t)

static func can_command(id: String) -> bool:
	var c: Dictionary = Cards.db.get(id, {})
	if c.is_empty():
		return false
	var front: String = c.type.split("//")[0]
	return (front.contains("Legendary") and (front.contains("Creature") or front.contains("Vehicle") or front.contains("Spacecraft") or front.contains("Background"))) or c.faces[0].text.contains("can be your commander") or c.faces[0].text.contains("puede ser tu comandante")

## Avisos (no bloquean): tamaño, repetidas, identidad de color y prohibidas.
func check(cards: Array) -> Array:
	var w: Array = []
	var total := 0
	var ci := {}
	var cmds := 0
	for c in cards:
		total += c.q
		if c.cmd:
			cmds += c.q
			for x in db[c.id].ci:
				ci[x] = true
	if cmds == 0:
		w.append("Falta elegir comandante.")
	if total != 100:
		w.append("Tiene %d cartas; Commander pide 100." % total)
	var rep: Array = []
	var off: Array = []
	var ban: Array = []
	for c in cards:
		var k: Dictionary = db[c.id]
		if c.q > 1 and not k.type.contains("Basic") and not k.faces[0].text.contains("any number of cards named") and not k.faces[0].text.contains("up to"):
			rep.append(display_name(c.id, c.n))
		if k.leg == "banned":
			ban.append(display_name(c.id, c.n))
		if cmds > 0:
			for x in k.ci:
				if not ci.has(x):
					off.append(display_name(c.id, c.n))
					break
	if rep.size() > 0:
		w.append("Repetidas: " + ", ".join(rep.slice(0, 5)) + ("..." if rep.size() > 5 else ""))
	if off.size() > 0:
		w.append("Fuera de los colores del comandante: " + ", ".join(off.slice(0, 5)) + ("..." if off.size() > 5 else ""))
	if ban.size() > 0:
		w.append("Prohibidas en Commander: " + ", ".join(ban))
	return w

func deck_path(n: String) -> String:
	return base + "mazos/" + n.validate_filename() + ".json"

func save_deck(d: Dictionary) -> void:
	var f := FileAccess.open(deck_path(d.name), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))

func list_decks() -> Array:
	var o: Array = []
	for f in DirAccess.get_files_at(base + "mazos"):
		if f.ends_with(".json"):
			var j = JSON.parse_string(FileAccess.get_file_as_string(base + "mazos/" + f))
			if j is Dictionary and j.has("cards"):
				for c in j.cards:
					c.q = int(c.q)
				o.append(j)
	return o

## Ficha de una carta recibida de otro jugador (cuando Scryfall no responde).
func add_raw(c: Dictionary) -> void:
	if db.has(c.get("id", "")) or not c.get("faces") is Array or c.faces.is_empty():
		return
	for k in ["id", "n", "type", "mana", "leg", "pn"]:
		if not c.get(k) is String:
			return
	for f in c.faces:
		if not f is Dictionary:
			return
		for k in ["n", "type", "text", "p", "t", "l", "or", "img", "art"]:
			f[k] = str(f.get(k, ""))
	for k in ["ci", "tk"]:
		if not c.get(k) is Array:
			c[k] = []
	db[c.id] = c
	dirty = true
	card_ready.emit(c.id)

func search_decks(q: String) -> Array:
	q = q.strip_edges().to_lower()
	var o: Array = []
	for d in list_decks():
		if q == "":
			o.append([d, ""])
			continue
		if (d.name + " " + d.get("by", "")).to_lower().contains(q):
			o.append([d, ""])
			continue
		for c in d.cards:
			if (c.n + " " + display_name(c.id, c.n)).to_lower().contains(q):
				o.append([d, ("Comandante: " if c.cmd else "Lleva ") + display_name(c.id, c.n)])
				break
	return o

# ---------------------------------------------------------------- ilustraciones en grande

var _sym := {}

## Símbolo de maná ("W", "2", "G/U"...), dibujado grande para que salga limpio.
func symbol(s: String) -> Texture2D:
	var k := s.replace("/", "").to_upper()
	if k == "" or _sym.has(k):
		return _sym.get(k)
	_sym[k] = null
	_get_symbol(k)
	return null

func _get_symbol(k: String) -> void:
	var path := "user://img/s_%s.svg" % k.validate_filename()
	var im := Image.new()
	if not FileAccess.file_exists(path) or im.load_svg_from_buffer(FileAccess.get_file_as_bytes(path), 1.28) != OK:
		var h := _http()
		var good := false
		if h.request("https://svgs.scryfall.io/card-symbols/%s.svg" % k.uri_encode(), [HEAD[0], "Accept: image/svg+xml"]) == OK:
			var r: Array = await h.request_completed
			good = r[0] == HTTPRequest.RESULT_SUCCESS and r[1] == 200 and im.load_svg_from_buffer(r[3], 1.28) == OK
			if good:
				var f := FileAccess.open(path, FileAccess.WRITE)
				if f:
					f.store_buffer(r[3])
		h.queue_free()
		if not good:
			await get_tree().create_timer(30).timeout
			_sym.erase(k)
			symbol_ready.emit()
			return
	im.generate_mipmaps()
	_sym[k] = ImageTexture.create_from_image(im)
	symbol_ready.emit()

var _big := {}

## La ilustración reescalada para verla grande: las de Scryfall miden 626 píxeles.
func big_art(id: String) -> Texture2D:
	if id == "":
		return null
	if _big.has(id) and _big[id]:
		return _big[id]
	var t: Texture2D = image(id, 0, "art")
	if t == null or _big.has(id):
		return t
	if _big.size() > 7:
		for k in _big.keys():
			if _big[k]:
				_big.erase(k)
				break
	_big[id] = null
	WorkerThreadPool.add_task(_enlarge.bind(id, t.get_image()))
	return t

func _enlarge(id: String, im: Image) -> void:
	im.clear_mipmaps()
	var k := 1880.0 / im.get_width()
	if k > 1.1:
		im.resize(int(im.get_width() * k), int(im.get_height() * k), Image.INTERPOLATE_LANCZOS)
	im.generate_mipmaps()
	_enlarged.call_deferred(id, im)

func _enlarged(id: String, im: Image) -> void:
	_big[id] = ImageTexture.create_from_image(im)
	image_ready.emit(id + "_0_art")

# ---------------------------------------------------------------- mazos para la IA

const RIVALS := "user://rivales/"

## Un mazo público de ese bracket, de Archidekt, guardado para la próxima vez.
## near: nivel al que interesa que se parezca, de 1 a 10. 0: cualquiera.
func rival_deck(b: int, say: Callable, skip: Array, near := 0.0) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(RIVALS + str(b))
	var have: Array = Array(DirAccess.get_files_at(RIVALS + str(b))).filter(func(f): return f.ends_with(".json") and not skip.has(f))
	if have.size() >= 8 or (have.size() > 3 and randf() < 0.5):
		return _nearest(b, have, near)
	# de los guardados si hay; si no, se busca en la web
	var near_by: Array = Pack.find("", 4 if b == 5 and randf() < 0.3 else b)
	var j = null
	if near_by.size() > 0:
		j = {"results": near_by.map(func(d): return {"id": int(d.id), "name": d.n, "size": 100, "private": false})}
	else:
		var r := await _web("https://archidekt.com/api/decks/v3/?deckFormat=3&edhBracket=%d&orderBy=-viewCount&page=%d" % [4 if b == 5 and randf() < 0.3 else b, randi_range(1, 4)])
		j = r.get("json")
	if j is Dictionary and j.get("results") is Array:
		var l: Array = j.results.filter(func(x): return int(x.size) == 100 and not x.private and not have.has("%d.json" % int(x.id)) and not skip.has("%d.json" % int(x.id)))
		l.shuffle()
		for x in l.slice(0, 4):
			say.call("Trayendo «%s»..." % str(x.name).left(40))
			var meta := await read_link("pack" if near_by.size() > 0 else "archidekt", str(int(x.id)))
			if meta.has("error"):
				continue
			var res := await resolve_rows(meta.rows, Game.profile.cards, func(_t): pass)
			if res.has("error"):
				continue
			var cm: int = res.cards.filter(func(c): return c.cmd).size()
			if cm < 1 or cm > 2 or res.cards.any(func(c): return c.cmd and not can_command(c.id) and not is_type(c.id, "Background")) or res.cards.reduce(func(a, c): return a + c.q, 0) != 100:
				continue
			var d := {"name": meta.name, "by": meta.by, "src": meta.src, "cards": res.cards}
			if Level.measure(d).b > b:
				continue
			var f := "%d.json" % int(x.id)
			FileAccess.open(RIVALS + str(b) + "/" + f, FileAccess.WRITE).store_string(JSON.stringify(d))
			d["file"] = f
			return d
	return _nearest(b, have, near) if have.size() > 0 else {}

## De unos cuantos al azar, el de nivel más parecido.
func _nearest(b: int, have: Array, near: float) -> Dictionary:
	if near <= 0:
		return _rival(b, have.pick_random())
	have.shuffle()
	var best := {}
	for f in have.slice(0, 5):
		var d := _rival(b, f)
		if not d.is_empty() and (best.is_empty() or absf(Level.fine(d).lv - near) < absf(Level.fine(best).lv - near)):
			best = d
	return best

func _rival(b: int, f: String) -> Dictionary:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RIVALS + str(b) + "/" + f))
	for c in d.cards:
		c.q = int(c.q)
	d["file"] = f
	return d
