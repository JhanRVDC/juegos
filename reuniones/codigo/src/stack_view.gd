class_name StackView
extends Control
## La pila: lo que se ha lanzado y aún no se ha resuelto. Lo último va encima.

const W := 132.0
var table: Node
var box := Control.new()
var hold := Button.new()
var go := Button.new()
var views := {}
var tick := 0.0

func _init(t: Node) -> void:
	table = t
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = 6

func _ready() -> void:
	box.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(box)
	hold = UI.button("Esperad, respondo", func(): Game.set_hold(not Game.me.get("hold", false)), true)
	go = UI.button("Resolver ya", func():
		var l := Game.stack_all()
		if l.is_empty():
			return
		if l[-1].p == Game.pid:
			Game.unstack(l[-1].id)
		else:
			Game.set_pass(l[-1].id))
	for b in [hold, go]:
		b.focus_mode = FOCUS_NONE
		b.add_theme_font_size_override("font_size", 15)
		add_child(b)

func sync() -> void:
	var l: Array = Game.stack_all()
	visible = l.size() > 0
	if not visible:
		for k in views:
			views[k].queue_free()
		views.clear()
		return
	var h := W * CardView.RATIO
	var step := minf(46.0, (size.y - h - 110) / maxf(1, l.size() - 1))
	var used := {}
	for i in l.size():
		var e: Dictionary = l[i]
		used[e.id] = true
		var fresh := not views.has(e.id)
		if fresh:
			var n := CardView.new()
			n.mouse_filter = MOUSE_FILTER_PASS
			n.mouse_entered.connect(func(): table.preview(n.data))
			views[e.id] = n
			box.add_child(n)
		var v: CardView = views[e.id]
		v.setup(e, e.p, "stack")
		v.selected = i == l.size() - 1
		box.move_child(v, i)
		var to := Vector2(size.x - W - 14, 34 + i * step)
		if fresh:
			v.place(to + Vector2(-60, 0), Vector2(W, h), 0, false)
		v.place(to, Vector2(W, h), 0, true)
	for k in views.keys():
		if not used.has(k):
			views[k].queue_free()
			views.erase(k)
	var y := 34 + (l.size() - 1) * step + h + 10
	var wait := Game.holding()
	hold.text = "Ya está, seguid" if Game.me.get("hold", false) else "Esperad, respondo"
	go.text = "Resolver ya" if l[-1].p == Game.pid else "Vale, sigue"
	go.visible = wait.is_empty() and Game.me.get("pass", "") != l[-1].id
	for b in [hold, go]:
		b.reset_size()
	hold.position = Vector2(size.x - 14 - hold.size.x, y + 20)
	go.position = Vector2(size.x - 14 - go.size.x, y + 26 + hold.size.y)
	queue_redraw()

func _process(d: float) -> void:
	tick += d
	if visible and tick > 0.1:
		tick = 0.0
		queue_redraw()

func _draw() -> void:
	var l: Array = Game.stack_all()
	if l.is_empty():
		return
	var h := W * CardView.RATIO
	var step := minf(46.0, (size.y - h - 110) / maxf(1, l.size() - 1))
	var y := 34 + (l.size() - 1) * step + h
	var x := size.x - W - 26
	draw_style_box(UI.box(Color(UI.DEEP, 0.88), 6, 0, 1, UI.LINE), Rect2(x - 96, 4, W + 34 + 86, y + 34))
	draw_string(UI.bold, Vector2(x - 86, 24), Lang.x("Pila (%d)" % l.size()), HORIZONTAL_ALIGNMENT_LEFT, W + 100, 16, UI.LIGHT)
	for i in l.size():
		var c: Color = UI.ci_colors(Game.state(l[i].p).get("ci", []))[0].lightened(0.25)
		var at := Vector2(x - 86, 34 + i * step + 18)
		draw_string(UI.bold, at, Game.pname(l[i].p), HORIZONTAL_ALIGNMENT_LEFT, 90, 15, c)
		if l[i].get("kind", "") != "":
			draw_string(UI.body, at + Vector2(0, 16), Lang.x({"abil": "habilidad", "trig": "trigger"}.get(l[i].kind, "")), HORIZONTAL_ALIGNMENT_LEFT, 90, 13, UI.SOFT)
	var wait := Game.holding()
	if wait.size() > 0:
		draw_string(UI.bold, Vector2(x - 86, y + 22), Lang.x("Responde %s" % ", ".join(wait.map(func(p): return Game.pname(p)))), HORIZONTAL_ALIGNMENT_LEFT, W + 100, 15, CardView.ALERT)
	else:
		# lo que queda para que se resuelva la de encima
		var f := clampf(1.0 - (Game.now() - Game.stack_at) / Game.stack_wait(), 0, 1)
		draw_rect(Rect2(x - 86, y + 14, W + 96, 5), UI.LINE)
		draw_rect(Rect2(x - 86, y + 14, (W + 96) * f, 5), UI.LIGHT)
