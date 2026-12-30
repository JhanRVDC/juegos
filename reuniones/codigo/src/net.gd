extends Node
## Salas online sin servidor propio: los mensajes viajan cifrados por varios
## servidores MQTT públicos a la vez. Si uno falla, la partida sigue por los demás.

signal message(from: String, msg: Dictionary)
signal status_changed

const PUBLIC := [
	"wss://broker.emqx.io:8084/mqtt",
	"wss://broker.hivemq.com:8884/mqtt",
	"wss://test.mosquitto.org:8081/mqtt",
]
const ALPHABET := "ABCDEFGHJKMNPQRSTUVWXYZ23456789"

class Link:
	var url := ""
	var ws: WebSocketPeer
	var buf := PackedByteArray()
	var ready := false
	var sent_connect := false
	var retry_at := 0.0
	var fails := 0
	var last_out := 0.0
	var last_in := 0.0

var servers: Array = []
var links: Array[Link] = []
var room := ""
var topic := ""
var key := PackedByteArray()
var mac_key := PackedByteArray()
var pid := ""
var seen := {}
var seen_order: Array = []
var crypto := Crypto.new()
# mesa local: los rivales de la IA cuelgan de aquí y no sale nada a internet
var local := false
var peers := {}
var paused := false
var pace := 1.0
var _mail: Array = []

func start_local(my_pid: String) -> void:
	leave()
	local = true
	paused = false
	room = "IA"
	pid = my_pid
	status_changed.emit()

func add_peer(b: Node) -> void:
	peers[b.pid] = b
	add_child(b)

func from_peer(p: String, m: Dictionary) -> void:
	m["i"] = p
	var x := JSON.stringify(m)
	_mail.append(["", p, x])
	for k in peers:
		if k != p:
			_mail.append([k, p, x])
	# en una sala con amigos, los bots hablan por la conexión de quien los pone
	if not local:
		_out(m)

func _post() -> void:
	var l := _mail
	_mail = []
	for x in l:
		if room == "":
			return
		var m = JSON.parse_string(x[2])
		if x[0] == "":
			message.emit(x[1], m)
		elif peers.has(x[0]):
			peers[x[0]]._on_msg(x[1], m)

func _ready() -> void:
	servers = PUBLIC.duplicate()
	var env := OS.get_environment("MESA_BROKER")
	if env != "":
		servers = Array(env.split(","))
	elif FileAccess.file_exists("user://servidores.txt"):
		var own: Array = []
		for l in FileAccess.get_file_as_string("user://servidores.txt").split("\n"):
			if l.strip_edges().begins_with("ws"):
				own.append(l.strip_edges())
		if own.size() > 0:
			servers = own

func new_code() -> String:
	var b := crypto.generate_random_bytes(8)
	var s := ""
	for i in 8:
		s += ALPHABET[b[i] % ALPHABET.length()]
	return s

static func clean_code(t: String) -> String:
	var s := ""
	for c in t.to_upper():
		if ALPHABET.contains(c):
			s += c
	return s

static func pretty_code(c: String) -> String:
	return c.substr(0, 4) + "-" + c.substr(4)

func _derive(salt: String, code: String) -> PackedByteArray:
	var h := (salt + ":" + code).sha256_buffer()
	for i in 4000:
		var c := HashingContext.new()
		c.start(HashingContext.HASH_SHA256)
		c.update(h)
		h = c.finish()
	return h

func join(code: String, my_pid: String) -> void:
	leave()
	room = code
	pid = my_pid
	topic = "mesacomandante/v1/" + _derive("sala", code).hex_encode().substr(0, 32)
	key = _derive("clave", code)
	mac_key = _derive("firma", code)
	for u in servers:
		var l := Link.new()
		l.url = u
		links.append(l)
		_open(l)
	status_changed.emit()

func leave() -> void:
	for k in peers:
		peers[k].queue_free()
	peers.clear()
	_mail.clear()
	local = false
	paused = false
	for l in links:
		if l.ws:
			if l.ready:
				l.ws.put_packet(PackedByteArray([0xE0, 0]))
			l.ws.close()
	links.clear()
	room = ""
	seen.clear()
	seen_order.clear()

func online() -> int:
	if local:
		return 1
	var n := 0
	for l in links:
		if l.ready:
			n += 1
	return n

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0

func _open(l: Link) -> void:
	l.ws = WebSocketPeer.new()
	l.ws.supported_protocols = PackedStringArray(["mqtt"])
	l.ws.inbound_buffer_size = 1 << 20
	l.ws.outbound_buffer_size = 1 << 20
	l.ws.max_queued_packets = 8192
	l.buf = PackedByteArray()
	l.ready = false
	l.sent_connect = false
	l.last_in = _now()
	if l.ws.connect_to_url(l.url) != OK:
		_drop(l)

func _drop(l: Link) -> void:
	var was := l.ready
	l.ready = false
	l.ws = null
	l.fails += 1
	l.retry_at = _now() + min(20.0, 1.5 * l.fails)
	if was:
		status_changed.emit()

func _process(_d: float) -> void:
	_post()
	if local:
		return
	var now := _now()
	for l: Link in links.duplicate():
		if l.ws == null:
			if now >= l.retry_at:
				_open(l)
			continue
		l.ws.poll()
		var st := l.ws.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN:
			if not l.sent_connect:
				l.sent_connect = true
				l.last_in = now
				_mqtt_connect(l)
			while l.ws and l.ws.get_available_packet_count() > 0:
				l.buf.append_array(l.ws.get_packet())
				l.last_in = now
			_parse(l)
			if l.ready and now - l.last_out > 20.0:
				_raw(l, PackedByteArray([0xC0, 0]))
			if now - l.last_in > 50.0:
				l.ws.close()
				_drop(l)
		elif st == WebSocketPeer.STATE_CLOSED:
			_drop(l)
		elif st == WebSocketPeer.STATE_CONNECTING and now - l.last_in > 15.0:
			l.ws.close()
			_drop(l)

func _raw(l: Link, b: PackedByteArray) -> void:
	if l.ws == null or l.ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	l.last_out = _now()
	l.ws.send(b, WebSocketPeer.WRITE_MODE_BINARY)

func _str(s: String) -> PackedByteArray:
	var u := s.to_utf8_buffer()
	var o := PackedByteArray([u.size() >> 8, u.size() & 255])
	o.append_array(u)
	return o

func _packet(head: int, body: PackedByteArray) -> PackedByteArray:
	var o := PackedByteArray([head])
	var n := body.size()
	while true:
		var b := n % 128
		n = n / 128
		if n > 0:
			b |= 128
		o.append(b)
		if n == 0:
			break
	o.append_array(body)
	return o

func _mqtt_connect(l: Link) -> void:
	var b := _str("MQTT")
	b.append_array(PackedByteArray([4, 2, 0, 60]))
	b.append_array(_str("mc" + crypto.generate_random_bytes(9).hex_encode()))
	_raw(l, _packet(0x10, b))

func _parse(l: Link) -> void:
	while l.buf.size() >= 2:
		var n := 0
		var mult := 1
		var i := 1
		var done := false
		while i < l.buf.size() and i < 5:
			n += (l.buf[i] & 127) * mult
			mult *= 128
			i += 1
			if l.buf[i - 1] & 128 == 0:
				done = true
				break
		if not done or l.buf.size() < i + n:
			return
		var type := l.buf[0] >> 4
		var qos := (l.buf[0] >> 1) & 3
		var body := l.buf.slice(i, i + n)
		l.buf = l.buf.slice(i + n)
		match type:
			2:
				if body.size() >= 2 and body[1] == 0:
					var b := PackedByteArray([0, 1])
					b.append_array(_str(topic))
					b.append(0)
					_raw(l, _packet(0x82, b))
			9:
				l.ready = true
				l.fails = 0
				status_changed.emit()
			3:
				if body.size() < 2:
					continue
				var tl := (body[0] << 8) | body[1]
				_receive(body.slice(2 + tl + (2 if qos > 0 else 0)))

func send(msg: Dictionary) -> void:
	if room == "":
		return
	msg["i"] = pid
	if peers.size() > 0:
		var x := JSON.stringify(msg)
		for k in peers:
			_mail.append([k, pid, x])
	if not local:
		_out(msg)

func _out(msg: Dictionary) -> void:
	msg["m"] = crypto.generate_random_bytes(6).hex_encode()
	var raw := JSON.stringify(msg).to_utf8_buffer()
	var zip := raw.compress(FileAccess.COMPRESSION_DEFLATE)
	var plain := PackedByteArray()
	plain.resize(4)
	plain.encode_u32(0, raw.size())
	plain.append_array(zip)
	var pad := 16 - plain.size() % 16
	for i in pad:
		plain.append(pad)
	var iv := crypto.generate_random_bytes(16)
	var aes := AESContext.new()
	aes.start(AESContext.MODE_CBC_ENCRYPT, key, iv)
	var enc := iv.duplicate()
	enc.append_array(aes.update(plain))
	aes.finish()
	enc.append_array(crypto.hmac_digest(HashingContext.HASH_SHA256, mac_key, enc).slice(0, 16))
	var body := _str(topic)
	body.append_array(enc)
	var p := _packet(0x30, body)
	for l in links:
		if l.ready:
			_raw(l, p)

func _receive(d: PackedByteArray) -> void:
	if d.size() < 48 or d.size() % 16 != 0 or d.size() > 400000:
		return
	var enc := d.slice(0, d.size() - 16)
	var good := crypto.hmac_digest(HashingContext.HASH_SHA256, mac_key, enc).slice(0, 16)
	if not crypto.constant_time_compare(good, d.slice(d.size() - 16)):
		return
	var aes := AESContext.new()
	aes.start(AESContext.MODE_CBC_DECRYPT, key, enc.slice(0, 16))
	var plain := aes.update(enc.slice(16))
	aes.finish()
	plain = plain.slice(0, plain.size() - plain[plain.size() - 1])
	var size := plain.decode_u32(0)
	if size > 4000000:
		return
	var raw := plain.slice(4).decompress(size, FileAccess.COMPRESSION_DEFLATE)
	var msg = JSON.parse_string(raw.get_string_from_utf8())
	if not msg is Dictionary or not msg.has("m") or msg.get("i") == pid or peers.has(str(msg.get("i"))):
		return
	if seen.has(msg.m):
		return
	seen[msg.m] = true
	seen_order.append(msg.m)
	if seen_order.size() > 3000:
		seen.erase(seen_order.pop_front())
	message.emit(str(msg.i), msg)
	if peers.size() > 0:
		var x := JSON.stringify(msg)
		for k in peers:
			_mail.append([k, str(msg.i), x])
