class_name Cable
extends Node
## Lleva la conversación con el motor por la sala de siempre: en orden, sin huecos y repitiendo lo que se pierda.

signal got(text: String)
signal gone

const EVERY := 0.12
var to := ""
var id := ""                 # sesión: si alguien vuelve a entrar, estrena una
var out: Array = []          # sin enviar
var sent := {}               # enviados sin confirmar: número -> [mensaje, cuándo, veces]
var n := 0
var expect := 1
var early := {}              # llegados antes de tiempo
var _t := 0.0
var _owe := false            # hay que confirmar algo
var heard := 0
var seen := false

func _init(who := "", session := "") -> void:
	to = who
	id = session
	heard = Time.get_ticks_msec()

func put(s: String) -> void:
	out.append(s)

func _process(d: float) -> void:
	_t += d
	if _t < EVERY:
		return
	_t = 0.0
	var now := Time.get_ticks_msec()
	if out.size() > 0 and sent.size() < 24:
		# unas cuantas juntas, sin pasarse de tamaño
		var pack: Array = []
		var len := 0
		while out.size() > 0 and (len == 0 or len + str(out[0]).length() < 400000):
			len += str(out[0]).length()
			pack.append(out.pop_front())
		var raw := JSON.stringify(pack).to_utf8_buffer()
		n += 1
		var m := {"k": "mt", "to": to, "s": id, "n": n, "z": raw.size(), "b": Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_ZSTD))}
		sent[n] = [m, now, 1]
		_send(m)
	for k in sent:
		if now - sent[k][1] > mini(12000, 2200 * int(sent[k][2])):
			sent[k][1] = now
			sent[k][2] += 1
			_send(sent[k][0])
	if _owe:
		_owe = false
		Net.send({"k": "mt", "to": to, "s": id, "a": expect - 1})
	if now - heard > 90000:
		heard = now
		gone.emit()

func _send(m: Dictionary) -> void:
	m["a"] = expect - 1
	_owe = false
	Net.send(m.duplicate())

func take(m: Dictionary) -> void:
	heard = Time.get_ticks_msec()
	seen = true
	for k in sent.keys():
		if k <= int(m.get("a", 0)):
			sent.erase(k)
	if not m.has("n"):
		return
	_owe = true
	var k := int(m.n)
	if k < expect or early.has(k):
		return
	early[k] = m
	while early.has(expect):
		var q: Dictionary = early[expect]
		early.erase(expect)
		expect += 1
		var size := clampi(int(q.z), 0, 24000000)
		var l = JSON.parse_string(Marshalls.base64_to_raw(q.b).decompress(size, FileAccess.COMPRESSION_ZSTD).get_string_from_utf8())
		if l is Array:
			for x in l:
				got.emit(str(x))
