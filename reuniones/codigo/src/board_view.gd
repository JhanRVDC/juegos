class_name BoardView
extends Control
## Tapete de un jugador: su comandante de fondo, sus vidas, montones y tres filas
## (criaturas, resto de permanentes y tierras).

var pid := ""
var table: Node
var art := TextureRect.new()
var frame := Control.new()
var layer := Control.new()
var top_frame := Control.new()
var piles := {}
var cards := {}
var minus: Button
var plus: Button
var rows_rect := Rect2()
var row_y: Array = [0, 0, 0]
var row_h: Array = [0, 0, 0]
var band_from := Vector2.INF
var band_to := Vector2.ZERO
var info_w := 150.0
var low := true           # está abajo, en grande

func _init(p := "", t: Node = null) -> void:
	pid = p
	table = t
	clip_contents = true
	art.stretch_mode = TextureRect.STRETCH_SCALE
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	frame.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	Cards.symbol_ready.connect(frame.queue_redraw)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	for c in [art, frame, layer, top_frame]:
		c.set_anchors_preset(PRESET_FULL_RECT)
		c.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(c)
	art.material = UI.cloth()
	frame.draw.connect(_paint)
	top_frame.draw.connect(_paint_top)
	for z in ["cmd", "lib", "gy", "ex"]:
		piles[z] = Pile.new(pid, z, table)
		add_child(piles[z])
	if pid == Game.pid:
		minus = _life_btn("-", -1)
		plus = _life_btn("+", 1)
	tooltip_text = " "
	resized.connect(sync)
	Cards.web_ready.connect(func(k): if k.begins_with("mat"): sync())
	Cards.image_ready.connect(func(k): if k.ends_with("_art") and Game.state(pid).get("art", "") != "" and k.begins_with(Game.state(pid).art): sync())
	Cards.card_ready.connect(func(id): if id == Game.state(pid).get("art", ""): sync())

func _life_btn(t: String, d: int) -> Button:
	var b := UI.button(t, func(): Game.set_life(int(Game.me.life) + d))
	b.add_theme_font_size_override("font_size", 24)
	b.add_theme_stylebox_override("normal", UI.key(Color(UI.RAISED, 0.95), 2, 0, 2))
	b.focus_mode = FOCUS_NONE
	add_child(b)
	return b

func mine() -> bool:
	return pid == Game.pid

func sync() -> void:
	var s := Game.state(pid)
	if s.is_empty() or size.x < 20:
		return
	var mat := Cards.web_image(str(s.get("mat", "")), "mat")
	art.texture = mat if mat else Cards.big_art(s.get("art", ""))
	if art.texture == null:
		art.texture = UI.felt()
	var active: bool = Game.table.active == pid and Game.table.on
	var cm: ShaderMaterial = art.material
	cm.set_shader_parameter("box", size)
	cm.set_shader_parameter("full", 1.0 if mat and mat.get_width() >= 1200 else 0.0)
	cm.set_shader_parameter("dark", 0.22 if mat else 0.56)
	cm.set_shader_parameter("stitch", Color(UI.LIGHT, 1.0 if active else 0.5))
	cm.set_shader_parameter("lit", 1.0 if active else 0.0)
	modulate = Color(0.6, 0.6, 0.6) if s.dead else Color.WHITE
	info_w = clampf(size.x * 0.16, 98.0 if size.x < 340 else 122.0, 190.0)
	cm.set_shader_parameter("left", info_w)
	var hurt := hits(s).size() > 0 and not rings()
	var pair: bool = s.get("cmds", []).size() > 1
	var ph := minf((size.y - (166 if hurt else 126)) / 2.0 - 6, (info_w - 22) / 2.0 * CardView.RATIO)
	var pw := ph / CardView.RATIO
	var x0 := 6 + (info_w - 6 - pw * 2 - 5) / 2.0
	var y0 := size.y - ph * 2 - 16
	var i := 0
	if pair and not piles.has("cmd2"):
		piles["cmd2"] = Pile.new(pid, "cmd", table)
		piles.cmd2.slot = 1
		add_child(piles.cmd2)
	if piles.has("cmd2"):
		piles.cmd2.visible = pair
	piles.cmd.slot = 0 if pair else -1
	# con dos comandantes, los dos arriba y los otros tres montones debajo
	var small := (pw * 2 + 5 - 8) / 3.0
	for z in ["cmd", "cmd2", "lib", "gy", "ex"] if pair else ["cmd", "lib", "gy", "ex"]:
		var p: Pile = piles[z]
		if pair and i >= 2:
			var sh := small * CardView.RATIO
			p.position = Vector2(x0 + (i - 2) * (small + 4), y0 + ph + 5 + (ph - sh) / 2.0)
			p.size = Vector2(small, sh)
		else:
			p.position = Vector2(x0 + (i % 2) * (pw + 5), y0 + (i / 2) * (ph + 5))
			p.size = Vector2(pw, ph)
		p.sync()
		i += 1
	if minus:
		var bw := 34 if info_w > 150 else 24
		minus.position = Vector2(12, 48)
		minus.size = Vector2(bw, 36)
		plus.position = Vector2(info_w - bw - 6, 48)
		plus.size = Vector2(bw, 36)
	_layout(s)
	frame.queue_redraw()
	top_frame.queue_redraw()

func _layout(s: Dictionary) -> void:
	rows_rect = Rect2(info_w + 14, 12, size.x - info_w - (22 if size.x < 340 else 30), size.y - 24)
	var rows: Array = [[], [], []]
	var att := {}
	var free: Array = []
	homes.clear()
	var on_table := {}
	for p in Game.players():
		for c in Game.state(p).get("zones", {}).get("bf", []):
			on_table[c.u] = true
	for p in Game.players():
		for c in Game.state(p).get("zones", {}).get("bf", []):
			if c.has("a") and on_table.has(c.a):
				if not att.has(c.a):
					att[c.a] = []
				att[c.a].append([c, p])
			elif p == pid and c.has("px"):
				free.append(c)
			elif p == pid:
				rows[clampi(int(c.get("r", 0)), 0, 2)].append(c)
	pile_of.clear()
	for r in 3:
		rows[r] = _together(rows[r], att)
	var w := [0.0, 0.0, 0.0]
	for r in 3:
		w[r] = 1.0 if rows[r].size() > 0 else 0.3
	var tot: float = w[0] + w[1] + w[2]
	var order := [0, 1, 2]
	var y := rows_rect.position.y
	for r in order:
		row_h[r] = rows_rect.size.y * w[r] / tot
		row_y[r] = y
		y += row_h[r]
	var used := {}
	var seq: Array = []
	for r in 3:
		var h: float = minf(row_h[r] - 8, rows_rect.size.y * 0.46)
		if rows[r].is_empty():
			continue
		var cw := h / CardView.RATIO
		var steps: Array = []
		var total := 0.0
		# las iguales se montan; si son muchas, cada vez más juntas
		var runs: Array = []
		for k in rows[r].size():
			if k > 0 and _twin(rows[r][k - 1], rows[r][k], att):
				runs[-1].append(rows[r][k].u)
			else:
				runs.append([rows[r][k].u])
			pile_of[rows[r][k].u] = runs[-1]
		for k in rows[r].size():
			var c: Dictionary = rows[r][k]
			var slot: float = h * 0.98 if c.t else cw
			slot += 7
			if k + 1 < rows[r].size():
				var n: Dictionary = rows[r][k + 1]
				if _twin(n, c, att):
					slot = minf((h if c.t else cw) * 0.3, cw * 0.9 / maxf(1, pile_of[c.u].size() - 1))
			slot += att.get(c.u, []).size() * cw * 0.36
			steps.append(slot)
			total += slot
		var last_w: float = (h if rows[r][-1].t else cw)
		var span: float = total - steps[-1] + last_w + att.get(rows[r][-1].u, []).size() * cw * 0.36
		var k_sc := 1.0
		if span > rows_rect.size.x:
			k_sc = (rows_rect.size.x - last_w) / maxf(1.0, span - last_w)
		var x: float = rows_rect.position.x + maxf(0.0, (rows_rect.size.x - span) / 2.0)
		var cy: float = row_y[r] + row_h[r] / 2.0
		var run := 1
		for k in rows[r].size():
			var c: Dictionary = rows[r][k]
			var vw: float = h if c.t else cw
			var a: Array = att.get(c.u, [])
			for q in range(a.size() - 1, -1, -1):
				var pos := Vector2(x + vw / 2.0 + (q + 1) * cw * 0.36 * k_sc, cy - h * 0.06)
				seq.append([a[q][0], a[q][1], pos - Vector2(cw, h) / 2, Vector2(cw, h)])
				_nested(a[q][0], att, pos, Vector2(cw, h), seq)
			var same: bool = k > 0 and _twin(rows[r][k - 1], c, att)
			run = run + 1 if same else 1
			var goes: bool = k + 1 < rows[r].size() and _twin(rows[r][k + 1], c, att)
			seq.append([c, pid, Vector2(x + vw / 2.0, cy) - Vector2(cw, h) / 2, Vector2(cw, h), 0 if goes else run])
			x += steps[k] * k_sc
	# las que su dueño ha colocado a mano, donde las dejó
	_fit(free)
	var heaps: Array = []
	for c in free:
		var put := false
		for hp in heaps:
			if (_twin(hp[0], c, att) or c.get("eng", false)) and absf(float(hp[0].px) - float(c.px)) < 0.006 and absf(float(hp[0].py) - float(c.py)) < 0.006:
				hp.append(c)
				pile_of[c.u] = pile_of[hp[0].u]
				pile_of[c.u].append(c.u)
				put = true
				break
		if not put:
			heaps.append([c])
			pile_of[c.u] = [c.u]
	free = []
	for hp in heaps:
		free.append_array(hp)
	for c in free:
		var h := hand_size().y
		var cw := hand_size().x
		var home := spot(Vector2(float(c.px), float(c.py)))
		var heap: Array = pile_of[c.u]
		var pos := home + Vector2(minf(cw * 0.12, cw * 0.7 / maxf(1, heap.size() - 1)) * heap.find(c.u), 0)
		# las giradas de un montón, al lado de las que aún no lo están
		if c.t and free.any(func(q): return not q.t and (q.s == c.s and q.n == c.n or c.get("eng", false)) and absf(float(q.px) - float(c.px)) < 0.006 and absf(float(q.py) - float(c.py)) < 0.006):
			pos.x += cw * 1.55
		homes[c.u] = home
		var a: Array = att.get(c.u, [])
		for q in range(a.size() - 1, -1, -1):
			var ap := pos + Vector2((q + 1) * cw * 0.36, -h * 0.06)
			seq.append([a[q][0], a[q][1], ap - Vector2(cw, h) / 2, Vector2(cw, h)])
			_nested(a[q][0], att, ap, Vector2(cw, h), seq)
		seq.append([c, pid, pos - Vector2(cw, h) / 2, Vector2(cw, h), heap.size() if heap[-1] == c.u else 0])
	goal.clear()
	for q in seq:
		var c: Dictionary = q[0]
		used[c.u] = true
		if q[1] == pid and not c.has("a"):
			goal[c.u] = homes.get(c.u, q[2] + q[3] / 2)
		var v: CardView
		var fresh := not cards.has(c.u)
		if fresh:
			v = CardView.new()
			v.table = table
			cards[c.u] = v
			layer.add_child(v)
		else:
			v = cards[c.u]
		v.stack = q[4] if q.size() > 4 else 0
		v.buried = pile_of.get(c.u, []).size() > 1 and pile_of[c.u][-1] != c.u
		v.selected = table.selection.has(c.u)
		v.setup(c, q[1], "bf")
		v.place(q[2], q[3], PI / 2 if c.t else 0.0, not fresh)
		layer.move_child(v, -1)
	for u in cards.keys():
		if not used.has(u):
			cards[u].queue_free()
			cards.erase(u)

## Las que forman un montón con cada carta, ella incluida.
var pile_of := {}
var homes := {}

## ¿Son iguales y sin nada que las distinga?
func _twin(a: Dictionary, b: Dictionary, att := {}) -> bool:
	if a.has("mk") and a.mk == b.get("mk", "") and a.t == b.t:
		return _plain(a, att) and _plain(b, att)
	return a.has("was") == b.has("was") and a.get("cp", false) == b.get("cp", false) and a.s == b.s and a.n == b.n and a.t == b.t and a.get("im", "") == b.get("im", "") and a.get("bp", []) == b.get("bp", []) and a.get("bt", []) == b.get("bt", []) and _plain(a, att) and _plain(b, att)

## Junta las fichas iguales de una fila aunque hayan entrado en momentos distintos.
func _together(l: Array, att: Dictionary) -> Array:
	var o: Array = []
	for c in l:
		var at := -1
		if c.get("k", false) or c.has("mk"):
			for i in range(o.size() - 1, -1, -1):
				if _twin(o[i], c, att):
					at = i
					break
		if at >= 0:
			o.insert(at + 1, c)
		else:
			o.append(c)
	return o

var span := Vector2(0, 1)

## Tamaño de una carta colocada a mano.
func hand_size() -> Vector2:
	var h := rows_rect.size.y * 0.32
	return Vector2(h / CardView.RATIO, h)

## En las mesas estrechas lo ocupado se estira a todo el ancho, para que no se amontone.
func _fit(l: Array) -> void:
	span = Vector2(0, 1)
	if l.is_empty() or rows_rect.size.x > rows_rect.size.y * 2.2 or get_viewport().gui_is_dragging() and mine():
		return
	var lo := 1.0
	var hi := 0.0
	for c in l:
		lo = minf(lo, float(c.px))
		hi = maxf(hi, float(c.px))
	var m := (lo + hi) / 2.0
	var half := maxf(0.2, (hi - lo) / 2.0)
	span = Vector2(m - half, m + half)

func _room() -> Rect2:
	# medio hueco a cada lado para que quepa girada
	return rows_rect.grow_individual(-hand_size().y / 2, -hand_size().y / 2, -hand_size().y / 2, -hand_size().y / 2)

func spot(p: Vector2) -> Vector2:
	var r := _room()
	return r.position + Vector2(clampf((p.x - span.x) / (span.y - span.x), 0, 1), clampf(p.y, 0, 1)) * r.size

func unspot(q: Vector2) -> Vector2:
	var r := _room()
	var u := (q - r.position) / r.size
	return Vector2(clampf(span.x + clampf(u.x, 0, 1) * (span.y - span.x), 0, 1), clampf(u.y, 0, 1))

## Mientras se arrastra: los huecos y dónde va a caer.
var _ghost := false
func _process(_d: float) -> void:
	if not mine():
		return
	var on := get_viewport().gui_is_dragging() and _aim().size() > 0
	if on or _ghost:
		top_frame.queue_redraw()
	_ghost = on

func _aim() -> Dictionary:
	var d = get_viewport().gui_get_drag_data()
	if not d is Dictionary or not d.has("uids") or d.get("zone", "") != "bf" and not Game.by_hand():
		return {}
	var m := get_local_mouse_position()
	if not Rect2(Vector2(info_w, 0), Vector2(size.x - info_w, size.y)).has_point(m):
		return {}
	if d.get("zone", "") != "bf":
		var f := Game.find(d.uids[0])
		if f.is_empty() or not str(Cards.db.get(f[2].s, {}).get("type", "")).contains("Land") and Cards.is_type(f[2].s, "Instant") or Cards.is_type(f[2].s, "Sorcery"):
			return {}
	return magnet(m - d.get("grab", Vector2.ZERO) * hand_size().y, d.uids)

## Dónde cae una carta soltada en "q" (su centro, en píxeles). Libre, salvo que esté casi
## a la altura de otra: entonces se pone recta con ella y, si está casi al lado, pegada.
## Con Alt no se ajusta nada.
func magnet(q: Vector2, skip: Array) -> Dictionary:
	var r := _room()
	q = q.clamp(r.position, r.end)
	var out := {"pos": q, "line": INF}
	if Input.is_key_pressed(KEY_ALT):
		return out
	var s := hand_size()
	# encima de una igual: al montón
	var me_f := Game.find(skip[0]) if skip.size() > 0 else []
	if me_f.size() > 0:
		for u in goal:
			if skip.has(u) or not cards.has(u) or cards[u].data.has("a") or cards[u].owner_pid != pid:
				continue
			var twin: bool = cards[u].data.s == me_f[2].s and cards[u].data.n == me_f[2].n or cards[u].data.has("mk") and cards[u].data.mk == me_f[2].get("mk", "")
			# con motor se puede amontonar cualquier cosa, soltándola bien encima
			if twin or me_f[2].get("eng", false):
				if absf(goal[u].x - q.x) < s.x * (0.5 if twin else 0.28) and absf(goal[u].y - q.y) < s.y * (0.35 if twin else 0.25):
					out.pos = goal[u]
					out["heap"] = true
					out["on"] = u
					return out
	var by := s.y * 0.3
	var row: Array = []
	for u in cards:
		var v: CardView = cards[u]
		if skip.has(u) or v.owner_pid != pid or v.data.has("a"):
			continue
		var m: Vector2 = _going(v)
		if absf(m.y - q.y) < by:
			by = absf(m.y - q.y)
			out.line = m.y
	if out.line == INF:
		return out
	out.pos.y = out.line
	var bx := s.x * 0.15
	var f := Game.find(skip[0]) if skip.size() > 0 else []
	var w: float = s.y if f.size() > 0 and f[2].get("t", false) else s.x
	for u in cards:
		var v: CardView = cards[u]
		if skip.has(u) or v.owner_pid != pid or v.data.has("a"):
			continue
		var m: Vector2 = _going(v)
		if absf(m.y - out.line) > 2:
			continue
		var tight: float = (w + (v.size.y if v.data.get("t", false) else v.size.x)) / 2 + 6
		for x in [m.x + tight, m.x - tight, m.x + s.y + 6, m.x - s.y - 6]:
			if absf(x - q.x) < bx and x >= r.position.x and x <= r.end.x:
				bx = absf(x - q.x)
				out.pos.x = x
	return out

## El centro de una carta en su sitio, aunque aún se esté moviendo hacia él.
func _going(v: CardView) -> Vector2:
	return goal.get(v.data.u, v.position + v.size / 2)
var goal := {}

## Dónde están ahora las que se colocan solas, de 0 a 1.
func places() -> Dictionary:
	var o := {}
	for u in goal:
		# las montadas quedan como un montón
		var lead: String = pile_of[u][0] if pile_of.has(u) and goal.has(pile_of[u][0]) else u
		o[u] = unspot(goal[lead])
	return o

func _paint_aim() -> void:
	var a := _aim()
	if a.is_empty():
		return
	var s := hand_size()
	if a.line != INF:
		top_frame.draw_dashed_line(Vector2(rows_rect.position.x, a.line + s.y / 2 + 3), Vector2(rows_rect.end.x, a.line + s.y / 2 + 3), Color(UI.LIGHT, 0.55), 2, 10)
	var b := UI.box(Color(UI.LIGHT, 0.16), 4, 0, 2, UI.LIGHT)
	top_frame.draw_style_box(b, Rect2(a.pos - s / 2, s))

func _nested(c: Dictionary, att: Dictionary, pos: Vector2, sz: Vector2, seq: Array) -> void:
	var i := 1
	for a in att.get(c.u, []):
		if seq.size() < 400 and a[0].u != c.a:
			seq.insert(maxi(0, seq.size() - 1), [a[0], a[1], pos + Vector2(sz.x * 0.3 * i, -sz.y * 0.05) - sz / 2, sz])
			i += 1

func _plain(c: Dictionary, att: Dictionary) -> bool:
	if c.has("gq") or c.has("ga") or c.has("atp") or c.has("pp") or c.has("pk") or c.has("tk") or c.has("fx"):
		return false
	return c.get("c", {}).is_empty() and not att.has(c.u) and not c.has("atk") and not c.has("tp") and Watch.missed(c.u).is_empty() and c.get("note", "") == "" and int(c.get("r", 0)) != 1 or (c.get("k", false) and c.get("c", {}).is_empty() and not att.has(c.u))

func _paint() -> void:
	var s := Game.state(pid)
	if s.is_empty():
		return
	var bg := UI.box(Color(UI.DEEP, 0.72), 3)
	bg.corner_radius_top_right = 0
	bg.corner_radius_bottom_right = 0
	frame.draw_style_box(bg, Rect2(9, 9, info_w - 7, size.y - 18))
	var n: String = s.name
	if not Game.online(pid):
		n += " (sin conexión)"
	frame.draw_string(UI.bold, Vector2(12, 28), Lang.x(n), HORIZONTAL_ALIGNMENT_CENTER, info_w - 16, 18, UI.TEXT if Game.online(pid) else UI.SOFT)
	# la vida, dentro de un aro con los colores del comandante
	var life := int(s.life)
	var o := life_at()
	var lr := 26.0 if rings() else 31.0
	var cols := UI.ci_syms(s.get("ci", []))
	frame.draw_circle(o, lr, Color(UI.DEEP, 0.9), true, -1, true)
	frame.draw_arc(o, lr, 0, TAU, 64, Color(UI.LIGHT, 0.55), 2, true)
	for i in cols.size():
		var an := PI / 2 - (i - (cols.size() - 1) / 2.0) * 0.62
		UI.pip(frame, o + Vector2(cos(an), sin(an)) * lr, 8.5 if lr > 30 else 7.5, cols[i])
	var lt := "Fuera" if s.dead else str(life)
	var ls := 19 if s.dead else (28 if lt.length() > 2 else 36)
	if rings():
		ls = int(ls * 0.84)
	frame.draw_string(UI.display, o + Vector2(-40, ls * 0.33), Lang.x(lt), HORIZONTAL_ALIGNMENT_CENTER, 80, ls, UI.DANGER if life <= 10 else UI.TEXT)
	var bits: Array = []
	if not mine():
		bits.append("Mano %d" % int(s.get("n_hand", 0)))
	for k in [["poison", "Ven."], ["energy", "En."], ["exp", "Exp."], ["rad", "Rad."]]:
		if int(s.get(k[0], 0)) > 0:
			bits.append("%s %d" % [k[1], int(s[k[0]])])
	if s.get("monarch", false):
		bits.append("Monarca")
	if s.get("cb", false):
		bits.append("Bendición")
	if s.get("ini", false):
		bits.append("Iniciativa")
	if int(s.get("speed", 0)) > 0:
		bits.append("Vel. %d" % int(s.speed))
	if rings():
		_paint_rings()
	else:
		_paint_hits(s)
	frame.draw_string(UI.body, Vector2(10, 120), "  ".join(bits.map(func(t): return Lang.x(t))), HORIZONTAL_ALIGNMENT_CENTER, info_w - 12, 15, UI.TEXT)
	if not mine():
		# el maná que tiene flotando y lo que le falta por pagar
		var pl: Dictionary = s.get("pool", {})
		var px := info_w + 24
		for k in ManaView.CELLS:
			var q := ManaView.count(pl, k)
			if q > 0:
				if k == "any":
					ManaView.any_pip(frame, Vector2(px, 26), 10)
				else:
					UI.pip(frame, Vector2(px, 26), 10, k)
				frame.draw_string(UI.bold, Vector2(px + 14, 32), str(q), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UI.TEXT)
				px += 42
		var miss := ManaView.lacking(s)
		if miss > 0:
			frame.draw_string(UI.bold, Vector2(px - 8, 32), Lang.x("Falta pagar %d" % miss), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, CardView.ALERT)
	if mine() and Watch.missed(Watch.MONARCH).size() > 0:
		CardView.sign_at(frame, o + Vector2(27, -25), 11)
	if mine() and s.zones.bf.is_empty() and not Replay.viewing:
		frame.draw_string(UI.body, Vector2(info_w, size.y / 2), Lang.x("Arrastra aquí una carta de la mano para jugarla" if low else "Tu mesa"), HORIZONTAL_ALIGNMENT_CENTER, size.x - info_w, 20, UI.SOFT)

## Daño de comandante que lleva encima: [[carta, daño]], de más a menos.
static func hits(s: Dictionary) -> Array:
	var o: Array = []
	for p in Game.players():
		for c in Game.state(p).get("cmds", []):
			var n := int(s.get("cd", {}).get(c.u, 0))
			if n > 0:
				o.append([c, n])
	o.sort_custom(func(a, b): return a[1] > b[1])
	return o

## Con motor: la vida a la izquierda y, a su derecha, un circulito por cada comandante rival con el daño que le ha hecho.
func rings() -> bool:
	return not (minus and minus.visible) and (Motor.busy or Replay.viewing)

func life_at() -> Vector2:
	if not rings() or foes().is_empty():
		return Vector2(4 + info_w / 2.0, 66)
	return Vector2(9 + (info_w - 7 - _ring_w()) / 2.0, 66)

## [[carta, daño, de quién]] de todos los comandantes rivales, también los que aún no han pegado, en el orden de la mesa.
func foes() -> Array:
	var o: Array = []
	var s := Game.state(pid)
	var cd: Dictionary = s.get("cd", {})
	var ps: Array = table.seats() if table.has_method("seats") else Game.players()
	for p in ps:
		for c in Game.state(p).get("cmds", []):
			var n := int(cd.get(c.u, 0))
			if p != pid or n > 0:
				o.append([c, n, p])
	return o

func _ring_r() -> float:
	var n := foes().size()
	return 13.0 if n <= 3 and info_w > 110 else (11.0 if n <= 3 else 9.5)

func _ring_w() -> float:
	return (_ring_r() * 2 + 5) * (1 if foes().size() <= 3 else 2)

func _ring_at(i: int, n: int) -> Vector2:
	var r := _ring_r()
	var per := n if n <= 3 else ceili(n / 2.0)
	var row := i % per
	var x := info_w - 2 - _ring_w() + r + 1 + (i / per) * (r * 2 + 4)
	return Vector2(x, 75 + (row - (per - 1) / 2.0) * (r * 2 + 3))

func _paint_rings() -> void:
	var l := foes()
	var r := _ring_r()
	for i in l.size():
		var at := _ring_at(i, l.size())
		var n: int = l[i][1]
		var im: Texture2D = Cards.big_art(l[i][0].s)
		frame.draw_circle(at, r, UI.DEEP, true, -1, true)
		if im:
			var pts := PackedVector2Array()
			var uv := PackedVector2Array()
			var k := float(im.get_height()) / im.get_width()
			for a in 28:
				var v := Vector2(cos(a * TAU / 28), sin(a * TAU / 28))
				pts.append(at + v * r)
				uv.append(Vector2(0.5 + v.x * 0.5 * k, 0.5 + v.y * 0.5))
			var tone := 0.45 if n > 0 else 0.62
			frame.draw_polygon(pts, PackedColorArray([Color(tone, tone, tone)]), uv, im)
		var col: Color = UI.DANGER if n >= 15 else (UI.LIGHT if n > 0 else Color(UI.SOFT, 0.5))
		frame.draw_arc(at, r, 0, TAU, 40, col, 2.0 if n > 0 else 1.2, true)
		if n > 0:
			var fs := int(r * (1.25 if n < 10 else 1.1))
			frame.draw_string_outline(UI.display, at + Vector2(-r, fs * 0.34), str(n), HORIZONTAL_ALIGNMENT_CENTER, r * 2, fs, 5, Color(0, 0, 0, 0.85))
			frame.draw_string(UI.display, at + Vector2(-r, fs * 0.34), str(n), HORIZONTAL_ALIGNMENT_CENTER, r * 2, fs, Color.WHITE)

const HIT_Y := 128.0
## La cara de cada comandante con el daño que ha hecho. Con 21 se pierde.
func _paint_hits(s: Dictionary) -> void:
	var l := hits(s)
	if l.is_empty():
		return
	var wide := info_w - 14
	var side := minf(26.0, (wide - 4.0 * l.size()) / l.size() * 0.52)
	var cell := minf(wide / l.size(), side * 2.5)
	var x := 10 + (wide - cell * l.size()) / 2.0
	for q in l:
		var r := Rect2(x, HIT_Y, side, side)
		var tone := UI.DANGER if q[1] >= 15 else UI.LIGHT
		frame.draw_rect(r.grow(1.5), tone)
		var im: Texture2D = Cards.big_art(q[0].s)
		if im:
			var h := float(im.get_height())
			frame.draw_texture_rect_region(im, r, Rect2((im.get_width() - h) / 2.0, 0, h, h))
		else:
			frame.draw_rect(r, UI.DEEP)
		frame.draw_string(UI.display, Vector2(x + side + 4, HIT_Y + side * 0.8), str(q[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(side * 0.82), UI.DANGER if q[1] >= 15 else UI.TEXT)
		x += cell

func _get_tooltip(at: Vector2) -> String:
	if rings():
		var f := foes()
		for i in f.size():
			if at.distance_to(_ring_at(i, f.size())) < _ring_r() + 2:
				return Lang.x("%s, de %s: %d de daño de comandante. Con 21 se pierde.") % [Cards.display_name(f[i][0].s, f[i][0].n), Game.pname(f[i][2]), f[i][1]]
		return ""
	if at.x < info_w and at.y > HIT_Y - 4 and at.y < HIT_Y + 30:
		var l := hits(Game.state(pid))
		if l.size() > 0:
			return Lang.x("Daño de comandante (con 21 de uno se pierde)") + "\n" + "\n".join(l.map(func(q): return "%s: %d" % [Cards.display_name(q[0].s, q[0].n), q[1]]))
	return ""

func _paint_top() -> void:
	if _ghost:
		_paint_aim()
	if band_from != Vector2.INF:
		var r := Rect2(band_from, band_to - band_from).abs()
		top_frame.draw_rect(r, Color(UI.LIGHT, 0.15))
		top_frame.draw_rect(r, UI.LIGHT, false, 1)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
			table.player_menu(pid)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed and e.double_click:
				band_from = Vector2.INF
				table.focus_on(pid)
			elif e.pressed and mine():
				if e.position.x < info_w and e.position.y > HIT_Y - 4 and e.position.y < HIT_Y + 30 and hits(Game.me).size() > 0:
					table.commander_dialog()
				elif e.position.x < info_w and e.position.y >= 80 and e.position.y < 101 and Watch.missed(Watch.MONARCH).size() > 0:
					Watch.dismiss(Watch.MONARCH)
				elif e.position.x < info_w and e.position.y > 38 and e.position.y < 82:
					UI.ask_text(table, "Tus vidas", str(int(Game.me.life)), "Cambiar", func(t): if t.is_valid_int(): Game.set_life(int(t)))
				else:
					band_from = e.position
					band_to = e.position
			elif not e.pressed and band_from != Vector2.INF:
				var r := Rect2(band_from, band_to - band_from).abs()
				band_from = Vector2.INF
				var sel: Array = []
				if r.size.length() > 8:
					for u in cards:
						var v: CardView = cards[u]
						if v.owner_pid == Game.pid and r.has_point(v.position + v.size / 2):
							sel.append(u)
				table.select(sel)
				top_frame.queue_redraw()
	elif e is InputEventMouseMotion and band_from != Vector2.INF:
		band_to = e.position
		top_frame.queue_redraw()

func row_at(y: float) -> int:
	for r in 3:
		if y >= row_y[r] and y < row_y[r] + row_h[r]:
			return r
	return 0 if low == (y < size.y / 2) else 2

func index_at(x: float, row: int, skip: Array) -> int:
	var n := 0
	for c in Game.me.zones.bf:
		if int(c.get("r", 0)) == row and not c.has("a") and not skip.has(c.u) and cards.has(c.u):
			var v: CardView = cards[c.u]
			if v.position.x + v.size.x / 2 < x:
				n += 1
	return n

func _can_drop_data(_p: Vector2, d) -> bool:
	return d is Dictionary and d.has("uids")

func _drop_data(p: Vector2, d) -> void:
	drop_at(p, d)

func drop_at(p: Vector2, d: Dictionary) -> void:
	if not mine():
		table.drop_on_player(pid, d)
		return
	if table.has_method("pin"):
		if d.zone == "bf":
			var g := magnet(p, d.uids)
			# al soltarla sobre otra, las de debajo se quedan quietas en ese mismo sitio
			table.pin(d.uids + (pile_of.get(g.on, [g.on]).filter(func(u): return not d.uids.has(u)) if g.has("on") else []), unspot(g.pos), g.has("on"))
		else:
			table._drop(d)
		return
	if d.zone == "bf":
		var to := magnet(p - d.get("grab", Vector2.ZERO) * hand_size().y, d.uids)
		Game.put_at(d.uids, unspot(to.pos), d.get("from", ""), places())
		return
	var by := Game.by_hand()
	var to := unspot(magnet(p, d.uids).pos)
	# soltarla en la mesa es lanzarla, igual que con un clic
	var spell: bool = d.uids.any(func(u): return Game.is_spell(u))
	if d.zone in ["hand", "cmd"] or spell and d.zone != "bf":
		for u in d.uids.duplicate():
			if not await table.play([u]):
				return
			var g := Game.find(u)
			if by and not g.is_empty() and g[0] == "bf" and not g[2].has("a"):
				Game.put_at([u], to, "", {}, true)
		return
	var row := row_at(p.y)
	if d.zone != "bf":
		# al jugarla va a su fila natural, salvo que se suelte aposta en otra
		var f := Game.find(d.uids[0])
		if not f.is_empty() and Game.default_row(f[2]) == 2:
			row = 2
		elif row == 2 and not f.is_empty():
			row = Game.default_row(f[2])
	Game.move(d.uids, "bf", {"row": row, "index": index_at(p.x, row, d.uids)})
	table.paid()
	if by:
		Game.put_at(d.uids, to, "", {}, true)
