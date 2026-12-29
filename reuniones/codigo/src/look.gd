class_name Look
extends RefCounted
## Ventana para elegir tapete y reverso, con los que ya has usado.

static func open(parent: Control) -> void:
	var v := UI.dialog(parent, "Tapete y reverso", 1000)
	for what in ["mat", "back"]:
		_section(v, what)

static func _section(v: VBoxContainer, what: String) -> void:
	v.add_child(UI.label("Tu tapete" if what == "mat" else "El reverso de tus cartas", 22, UI.TEXT, UI.display))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var e := LineEdit.new()
	e.placeholder_text = "Pega el enlace de una imagen"
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(e)
	var b := UI.button("Añadir", func(): pass, true)
	row.add_child(b)
	var msg := UI.label("", 16, UI.SOFT)
	v.add_child(msg)
	var sz := Vector2(210, 118) if what == "mat" else Vector2(112, 112 * CardView.RATIO)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(1000, sz.y + 18)
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var g := HBoxContainer.new()
	g.add_theme_constant_override("separation", 12)
	sc.add_child(g)
	var fill := func():
		for c in g.get_children():
			c.queue_free()
		for url in [""] + Game.profile.get(what + "s", []):
			g.add_child(_tile(what, url, sz, v))
	v.set_meta("fill_" + what, fill)
	fill.call()
	var ready := func(k: String):
		if k.begins_with(what):
			fill.call()
	Cards.web_ready.connect(ready)
	v.tree_exiting.connect(func(): Cards.web_ready.disconnect(ready))
	var go := func(_x = null):
		var url := e.text.strip_edges()
		if url == "" or b.disabled:
			return
		if url.begins_with("http://"):
			url = "https://" + url.substr(7)
		elif not url.begins_with("https://"):
			url = "https://" + url
		b.disabled = true
		msg.text = "Descargando la imagen..."
		msg.add_theme_color_override("font_color", UI.SOFT)
		var err := await Cards.load_web(url, what)
		if not is_instance_valid(b):
			return
		b.disabled = false
		if err != "":
			msg.text = err
			msg.add_theme_color_override("font_color", UI.DANGER)
			return
		msg.text = "Guardado. Ya lo ven los demás." if Net.room != "" else "Guardado en tu perfil."
		e.clear()
		Game.set_look(what, url)
		fill.call()
	b.pressed.connect(go)
	e.text_submitted.connect(go)

static func _tile(what: String, url: String, sz: Vector2, v: VBoxContainer) -> Button:
	var on: bool = Game.profile.get(what, "") == url
	var t := Button.new()
	t.custom_minimum_size = sz
	t.clip_contents = true
	for k in ["normal", "hover", "pressed"]:
		t.add_theme_stylebox_override(k, UI.box(UI.TABLE.darkened(0.2), 6, 0))
	var im := TextureRect.new()
	im.mouse_filter = Control.MOUSE_FILTER_IGNORE
	im.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	im.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	im.set_anchors_preset(Control.PRESET_FULL_RECT)
	im.texture = Cards.web_image(url, what) if url != "" else (UI.back() if what == "back" else null)
	t.add_child(im)
	if url == "" and what == "mat":
		t.text = "Arte de tu\ncomandante"
	if on:
		var f := Panel.new()
		f.mouse_filter = Control.MOUSE_FILTER_IGNORE
		f.set_anchors_preset(Control.PRESET_FULL_RECT)
		var bx := UI.box(Color.TRANSPARENT, 6, 0, 5, UI.LIGHT)
		bx.draw_center = false
		f.add_theme_stylebox_override("panel", bx)
		t.add_child(f)
	t.pressed.connect(func():
		Game.set_look(what, url)
		v.get_meta("fill_" + what).call())
	if url != "":
		var x := UI.button("x", func():
			Game.forget_look(what, url)
			v.get_meta("fill_" + what).call())
		x.tooltip_text = "Quitar de tu perfil"
		x.position = Vector2(sz.x - 34, 4)
		x.size = Vector2(30, 28)
		x.add_theme_stylebox_override("normal", UI.box(UI.TABLE.darkened(0.3), 4, 6))
		t.add_child(x)
	return t
