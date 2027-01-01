class_name Hub
extends Node
## En el ordenador de quien crea la sala: enchufa a cada amigo con el motor que corre aquí.

var ends := {}               # pid del amigo -> {"cable", "ws", "q"}
var guests: Array = []       # a quién se deja pasar
var call := {}               # la invitación que se repite hasta que entren
var _t := 0.0
var sitters := {}           # pid -> quien le guarda el sitio

func _ready() -> void:
	Net.message.connect(_msg)

func _msg(from: String, m: Dictionary) -> void:
	if str(m.get("k", "")) != "mt" or str(m.get("to", "")) != Net.pid or not guests.has(from):
		return
	var s := str(m.get("s", ""))
	if not ends.has(from) or ends[from].cable.id != s:
		# solo se estrena con el primer mensaje de una sesión nueva
		if int(m.get("n", 0)) != 1:
			return
		drop(from)
		var c := Cable.new(from, s)
		add_child(c)
		var ws := WebSocketPeer.new()
		ws.inbound_buffer_size = 8 << 20
		ws.outbound_buffer_size = 1 << 20
		ws.max_queued_packets = 8192
		ws.connect_to_url("ws://127.0.0.1:%d" % Motor.PORT)
		var e := {"cable": c, "ws": ws, "q": []}
		c.got.connect(func(x: String): e.q.append(x))
		ends[from] = e
		if sitters.has(from):
			# ya ha llegado: el motor le devuelve su sitio en cuanto diga su nombre
			sitters[from].ws.close()
			sitters[from].queue_free()
			sitters.erase(from)
	ends[from].cable.take(m)

func drop(p: String) -> void:
	if ends.has(p):
		ends[p].ws.close()
		ends[p].cable.queue_free()
		ends.erase(p)

const BEAT := 777777777
const PATIENCE := 600000     # diez minutos guardando el sitio a quien se ha caído
var _b := 0.0

func _process(d: float) -> void:
	_b += d
	if _b > 15.0:
		_b = 0.0
		for p in ends:
			if ends[p].ws.get_ready_state() == WebSocketPeer.STATE_OPEN and Time.get_ticks_msec() - ends[p].cable.heard < PATIENCE:
				ends[p].ws.send_text(JSON.stringify({"jsonrpc": "2.0", "id": BEAT, "method": "ping", "params": ["", "vivo"]}))
	for p in ends:
		var e: Dictionary = ends[p]
		e.ws.poll()
		if e.ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			for x in e.q:
				e.ws.send_text(x)
			e.q.clear()
			while e.ws.get_available_packet_count() > 0:
				var s: String = e.ws.get_packet().get_string_from_utf8()
				if not s.left(60).contains(str(BEAT)) and not s.right(40).contains(str(BEAT)):
					e.cable.put(s)
	_t += d
	if _t > 2.0 and call.size() > 0:
		_t = 0.0
		for g in guests:
			# a quien no está dentro, o lleva rato callado, se le vuelve a llamar
			if not ends.has(g) or Time.get_ticks_msec() - ends[g].cable.heard > 8000:
				Net.send({"k": "me", "a": "ven", "to": g}.merged(call))

func _exit_tree() -> void:
	for p in sitters:
		if is_instance_valid(sitters[p]):
			sitters[p].queue_free()
	for p in ends:
		ends[p].ws.close()
