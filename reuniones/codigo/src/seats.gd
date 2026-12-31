class_name Seats
extends Control
## La mesa redonda de la sala: cada silla es un jugador, con el arte de su comandante.

func _ready() -> void:
	Game.changed.connect(func(_p): queue_redraw())
	Game.table_changed.connect(queue_redraw)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	Cards.symbol_ready.connect(queue_redraw)
	Cards.image_ready.connect(func(_k): queue_redraw())
	Cards.card_ready.connect(func(_k): queue_redraw())
	var t := Timer.new()
	t.wait_time = 1.0
	t.autostart = true
	t.timeout.connect(queue_redraw)
	add_child(t)

func _draw() -> void:
	var c := size / 2
	var r := minf(size.x, size.y) * 0.5
	draw_circle(c + Vector2(0, 7), r * 0.58, Color(0, 0, 0, 0.35), true, -1, true)
	draw_circle(c, r * 0.565, UI.RAISED, true, -1, true)
	draw_circle(c, r * 0.535, UI.INK, true, -1, true)
	draw_circle(c, r * 0.525, UI.FELT, true, -1, true)
	draw_arc(c, r * 0.49, 0, TAU, 96, Color(UI.LIGHT, 0.8), 2.0, true)
	draw_string(UI.body, c + Vector2(-200, -30), Lang.x("Código de la sala"), HORIZONTAL_ALIGNMENT_CENTER, 400, 19, UI.TEXT)
	draw_string(UI.display, c + Vector2(-200, 22), Net.pretty_code(Net.room), HORIZONTAL_ALIGNMENT_CENTER, 400, 44, UI.TEXT)
	var ps: Array = Game.players().filter(func(p): return Game.online(p))
	ps.erase(Game.pid)
	ps.push_front(Game.pid)
	var n := maxi(4, mini(6, ps.size() + 1))
	for i in n:
		var a := PI / 2 + TAU * i / n
		var p := c + Vector2(cos(a), sin(a)) * r * 0.76
		var sr := r * 0.2
		if i >= ps.size():
			draw_circle(p, sr, UI.TABLE.lightened(0.05), true, -1, true)
			draw_arc(p, sr, 0, TAU, 48, UI.LINE, 2, true)
			draw_string(UI.body, p + Vector2(-80, 6), Lang.x("Silla libre"), HORIZONTAL_ALIGNMENT_CENTER, 160, 17, UI.SOFT)
			continue
		var s := Game.state(ps[i])
		var cols := UI.ci_syms(s.get("ci", []))
		draw_circle(p, sr, UI.PANEL, true, -1, true)
		var im: Texture2D = Cards.image(s.art, 0, "art") if s.get("art", "") != "" else null
		if im:
			var pts := PackedVector2Array()
			var uv := PackedVector2Array()
			var asp := im.get_width() / float(im.get_height())
			for k in 48:
				var d := Vector2(cos(TAU * k / 48), sin(TAU * k / 48))
				pts.append(p + d * sr)
				uv.append(Vector2(0.5 + d.x * 0.5 / asp, 0.5 + d.y * 0.5))
			draw_colored_polygon(pts, Color.WHITE, uv, im)
		draw_arc(p, sr, 0, TAU, 72, Color(UI.LIGHT, 0.6), 3, true)
		for k in cols.size():
			var an := -PI / 2 + (k - (cols.size() - 1) / 2.0) * 0.42
			UI.pip(self, p + Vector2(cos(an), sin(an)) * sr, sr * 0.17, cols[k])
		var nm: String = s.name + (" (tú)" if ps[i] == Game.pid else "")
		var st: String = "Listo" if s.get("ready", false) else ("Eligiendo mazo" if s.get("deck", "") == "" else "Preparándose")
		nm = Lang.x(nm)
		st = Lang.x(st)
		var w := maxf(UI.bold.get_string_size(nm, 0, -1, 20).x, UI.body.get_string_size(st, 0, -1, 16).x) + 24
		draw_style_box(UI.box(UI.TABLE.darkened(0.35), 6), Rect2(p + Vector2(-w / 2, sr * 0.45), Vector2(w, 50)))
		draw_string(UI.bold, p + Vector2(-w / 2, sr * 0.45 + 22), nm, HORIZONTAL_ALIGNMENT_CENTER, w, 20, UI.TEXT)
		draw_string(UI.body, p + Vector2(-w / 2, sr * 0.45 + 42), st, HORIZONTAL_ALIGNMENT_CENTER, w, 16, UI.LIGHT if s.get("ready", false) else UI.SOFT)
