class_name Replay
extends Node
## Graba cada partida mientras se juega: solo lo que cambia, con su hora.
## Una línea por cambio: {t, p, s} estado de un jugador; {t, b} la mesa; {t, l} una línea del registro.

const DIR := "repeticiones/"
const KEEP := 40            # partidas guardadas
static var viewing := false
var lines: Array = []
var last := {}
var dirty := {}
var gid := ""
var file := ""
var from := 0
var saved := 0.0

static func folder() -> String:
	return Cards.base + DIR

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(folder())
	Game.changed.connect(func(p): dirty[p] = true)
	Game.table_changed.connect(func(): dirty["mesa"] = true)
	Game.logged.connect(func(l): _add({"l": l}))
	var tm := Timer.new()
	tm.wait_time = 0.2
	tm.autostart = true
	tm.timeout.connect(_tick)
	add_child(tm)

func _notification(w: int) -> void:
	if w == NOTIFICATION_WM_CLOSE_REQUEST or w == NOTIFICATION_PREDELETE:
		save()

## La mesa con motor cambia entera cada vez.
func all_dirty() -> void:
	for p in Game.players():
		dirty[p] = true
	dirty["mesa"] = true

func line(t: String) -> void:
	_add({"l": t})

func _add(d: Dictionary) -> void:
	if gid == "":
		return
	d["t"] = Time.get_ticks_msec() - from
	lines.append(JSON.stringify(d))

func _tick() -> void:
	if not Motor.busy and (Net.room == "" or not Game.in_game()) or Motor.busy and not str(Game.table.get("gid", "")).begins_with("motor "):
		if gid != "":
			save()
			gid = ""
		return
	if str(Game.table.gid) != gid:
		save()
		gid = str(Game.table.gid)
		file = Time.get_datetime_string_from_system().replace(":", "-").replace("T", " ") + ".rep"
		from = Time.get_ticks_msec()
		lines = []
		last = {}
		lines.append(JSON.stringify({"v": 1, "t": 0, "ver": Boot.VERSION, "gid": gid, "pid": Game.pid, "day": Time.get_datetime_string_from_system(false, true)}))
		for p in Game.players():
			dirty[p] = true
		dirty["mesa"] = true
	for p in dirty.keys():
		if p == "mesa":
			var b := JSON.stringify(Game.table)
			if last.get("mesa", "") != b:
				last["mesa"] = b
				_add({"b": Game.table})
			continue
		var s := Game.state(p)
		if s.is_empty():
			continue
		var now := {}
		for k in s:
			if k != "zones":
				now[k] = s[k]
		for z in s.get("zones", {}):
			now["z/" + z] = s.zones[z] if z != "lib" else []
		if p == Game.pid and not Motor.busy:
			now["n_lib"] = s.zones.lib.size()
			now["n_hand"] = s.zones.hand.size()
		var was: Dictionary = last.get(p, {})
		var diff := {}
		var seen := {}
		for k in now:
			var j := JSON.stringify(now[k])
			seen[k] = j
			if was.get(k, "") != j:
				diff[k] = now[k]
		var gone: Array = was.keys().filter(func(k): return not now.has(k))
		last[p] = seen
		if diff.size() > 0 or gone.size() > 0:
			_add({"p": p, "s": diff, "x": gone} if gone.size() > 0 else {"p": p, "s": diff})
	dirty.clear()
	if Time.get_ticks_msec() / 1000.0 - saved > 45:
		save()

func save() -> void:
	saved = Time.get_ticks_msec() / 1000.0
	if gid == "" or lines.size() < 12:
		return
	var f := FileAccess.open_compressed(folder() + file, FileAccess.WRITE, FileAccess.COMPRESSION_GZIP)
	if f:
		f.store_string("\n".join(lines))
		f.close()
	var l := list()
	for i in range(KEEP, l.size()):
		DirAccess.remove_absolute(folder() + l[i])

static func list() -> Array:
	var l: Array = Array(DirAccess.get_files_at(folder())).filter(func(f): return f.ends_with(".rep"))
	l.sort()
	l.reverse()
	return l

static func read(path: String) -> Array:
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_GZIP)
	if f == null:
		return []
	var o: Array = []
	for l in f.get_as_text().split("\n", false):
		var j = JSON.parse_string(l)
		if j is Dictionary:
			o.append(j)
	return o if o.size() > 0 and int(o[0].get("v", 0)) == 1 else []

## Aplica un cambio a {jugadores, mesa}.
static func apply(st: Dictionary, e: Dictionary) -> void:
	if e.has("b"):
		st.table = e.b
	elif e.has("p"):
		if not st.people.has(e.p):
			st.people[e.p] = {"zones": {"lib": [], "hand": [], "bf": [], "gy": [], "ex": [], "cmd": []}}
		var s: Dictionary = st.people[e.p]
		for k in e.s:
			if k.begins_with("z/"):
				s.zones[k.substr(2)] = e.s[k]
			else:
				s[k] = e.s[k]
		for k in e.get("x", []):
			s.erase(k)
