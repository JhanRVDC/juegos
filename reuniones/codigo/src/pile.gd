class_name Pile
extends Control
## Montón: biblioteca, cementerio, exilio o zona de mando.

const NAMES := {"lib": "Biblioteca", "gy": "Cementerio", "ex": "Exilio", "cmd": "Mando"}
var pid := ""
var zone := ""
var table: Node
var view: CardView
var count := 0
var slot := -1    # con dos comandantes, cuál de los dos enseña
var over := Control.new()

func _init(p := "", z := "", t: Node = null) -> void:
	pid = p
	zone = z
	table = t
	view = CardView.new()
	view.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(view)
	over.set_anchors_preset(PRESET_FULL_RECT)
	over.mouse_filter = MOUSE_FILTER_IGNORE
	over.draw.connect(_paint)
	add_child(over)
	mouse_entered.connect(func(): if view.visible and zone != "lib": table.preview(view.data))

## Las del montón. En la zona de mando con dos comandantes, solo la suya.
func held() -> Array:
	var a: Array = Game.state(pid).get("zones", {}).get(zone, [])
	if slot < 0:
		return a
	var both: Array = Game.state(pid).get("cmds", [])
	var own: String = both[slot].u if slot < both.size() else ""
	var other: String = both[1 - slot].u if both.size() > 1 else ""
	return a.filter(func(c): return c.u == own or slot == 0 and c.u != other)

func top() -> Dictionary:
	var a: Array = held()
	if a.is_empty():
		return {}
	return a[0] if zone == "cmd" or zone == "lib" else a[-1]

func sync() -> void:
	var s := Game.state(pid)
	if zone == "lib":
		count = s.zones.lib.size() if pid == Game.pid and not Replay.viewing else int(s.get("n_lib", 0))
	else:
		count = held().size()
	view.visible = count > 0
	view.hide_face = zone == "lib" and not (pid == Game.pid and count > 0 and Extra.sees())
	if count > 0:
		var d := top()
		view.setup(d if not d.is_empty() else {"o": pid}, pid, zone)
	view.place(Vector2.ZERO, size, 0, false)
	tooltip_text = "%s: %d" % [NAMES[zone], count]
	over.queue_redraw()

func _paint() -> void:
	if count == 0:
		over.draw_style_box(UI.box(Color(0, 0, 0, 0.25), 5, 0, 1, Color(1, 1, 1, 0.18)), Rect2(Vector2.ZERO, size))
	if pid == Game.pid and zone in ["gy", "ex"] and Game.me.zones[zone].any(func(c): return Watch.missed(c.u).size() > 0):
		CardView.sign_at(over, Vector2(size.x * 0.84, size.x * 0.16), maxf(9.0, size.x * 0.17))
	var f := clampi(int(size.x * 0.19), 11, 16)
	var h := f * 1.35
	var lb := UI.box(Color(UI.DEEP, 0.86), 4)
	lb.corner_radius_top_left = 0
	lb.corner_radius_top_right = 0
	over.draw_style_box(lb, Rect2(0, size.y - h, size.x, h))
	var short: String = {"lib": "Bibl.", "gy": "Cem.", "ex": "Exilio", "cmd": "Mando"}[zone]
	var txt := "%s %d" % [short, count]
	if zone == "cmd":
		txt = short
		var tx := 0
		for c in held():
			tx = maxi(tx, int(Game.state(pid).tax.get(c.u, 0)) * 2)
		if tx > 0:
			txt = "Mando +%d" % tx
	over.draw_string(UI.bold, Vector2(0, size.y - h * 0.26), Lang.x(txt), HORIZONTAL_ALIGNMENT_CENTER, size.x, f, UI.TEXT)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_LEFT and e.double_click and zone == "lib" and pid == Game.pid:
			if table.has_method("pin"):
				table.pile_menu(self)
			else:
				Game.draw_cards(1)
		elif e.button_index == MOUSE_BUTTON_MIDDLE and zone != "lib" and count > 0 and not table.has_method("pin"):
			Game.highlight(top().u)
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			table.pile_menu(self)
		accept_event()
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and zone != "lib":
		if Rect2(Vector2.ZERO, size).has_point(e.position):
			table.browse(pid, zone, maxi(0, slot) if table.has_method("pin") else 0)

func _get_drag_data(_p: Vector2):
	if pid != Game.pid or count == 0:
		return null
	return table.start_drag(view)

func _can_drop_data(_p: Vector2, d) -> bool:
	return pid == Game.pid and d is Dictionary and d.has("uids")

func _drop_data(_p: Vector2, d) -> void:
	if table.has_method("pin"):
		table.drop_on_pile(zone, d)
		return
	Game.move([d.from] if d.get("heap", false) else d.uids, zone)
