class_name LevelView
extends VBoxContainer
## El nivel del mazo: la nota, cuatro barras y qué lo sube o lo frena.

var m := {}
var small := false

func _init(s := false) -> void:
	small = s
	add_theme_constant_override("separation", 4)
	mouse_filter = MOUSE_FILTER_IGNORE

func show_level(x: Dictionary) -> void:
	m = x
	for c in get_children():
		c.queue_free()
	add_child(UI.label("Nivel %s de 10" % Level.num(m.lv), 20 if small else 24, UI.LIGHT, UI.display))
	var g := GridContainer.new()
	g.columns = 2 if small else 4
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 3)
	add_child(g)
	for a in Level.AXES:
		var l := UI.label(a[1], 15 if small else 17)
		g.add_child(l)
		var b := Control.new()
		b.custom_minimum_size = Vector2(110 if small else 330, 18)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.size_flags_vertical = SIZE_SHRINK_CENTER
		b.draw.connect(_bar.bind(b, float(m.axes[a[0]])))
		g.add_child(b)
	if m.get("tema", "") != "":
		add_child(UI.label("Tema principal: %s." % (Lang.x(m.tema).to_lower() + (" (%s)" % m.tribu if m.tribu != "" else "")), 15 if small else 17, UI.SOFT))
	for i in 2:
		if m.tips[i].size() > 0:
			var t := UI.label(("A favor: %s." if i == 0 else "Para subirlo: %s.") % ", ".join(m.tips[i].map(func(q): return Lang.x(q).to_lower())), 15 if small else 17, UI.SOFT)
			t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			t.custom_minimum_size.x = 220 if small else 980
			add_child(t)

func _bar(b: Control, v: float) -> void:
	var w := (b.size.x - 34) / 10.0
	for i in 10:
		b.draw_rect(Rect2(i * w, 5, w - 2, 8), Color(UI.DEEP, 0.9))
		var f := clampf(v - i, 0, 1)
		if f > 0.02:
			b.draw_rect(Rect2(i * w, 5, (w - 2) * f, 8), UI.LIGHT)
	b.draw_string(UI.bold, Vector2(b.size.x - 26, 15), str(roundi(v)), HORIZONTAL_ALIGNMENT_RIGHT, 22, 15, UI.TEXT)
