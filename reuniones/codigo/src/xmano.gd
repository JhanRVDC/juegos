class_name XMano
extends Node
## Mover cosas a mano en la mesa con motor. Cada orden la hace el motor y sale en el registro de todos.

var t                          # la mesa (xtable)
var arts := {}                 # nombre de una ficha inventada -> {"art": [enlace, entera], "type", "text"}

const ZONES := [["mano", "A la mano"], ["mesa", "Al campo"], ["cementerio", "Al cementerio"], ["exilio", "Al exilio"], ["arriba", "Arriba de la biblioteca"], ["fondo", "Al fondo de la biblioteca"], ["mando", "A la zona de mando"]]
const HERE := {"hand": "mano", "bf": "mesa", "gy": "cementerio", "ex": "exilio", "cmd": "mando"}
const KEYS := [["flying", "Volar"], ["haste", "Prisa"], ["trample", "Arrollar"], ["vigilance", "Vigilancia"], ["lifelink", "Vínculo vital"], ["deathtouch", "Toque mortal"], ["first strike", "Dañar primero"], ["double strike", "Dañar dos veces"], ["menace", "Amenaza"], ["reach", "Alcance"], ["hexproof", "Antimaleficio"], ["indestructible", "Indestructible"]]
const COUNTERS := [["+1/+1", "+1/+1"], ["-1/-1", "-1/-1"], ["loyalty", "lealtad"], ["charge", "carga"], ["lore", "capítulo"], ["shield", "escudo"], ["stun", "aturdimiento"], ["time", "tiempo"], ["oil", "aceite"]]

func order(o: Dictionary) -> void:
	var m: Motor = t.m
	t.mark_play()
	if await m.ask("gameManual", [m.game, "", JSON.stringify(o)]) != true:
		t._toast(Lang.x("No se ha podido: %s") % m.error)

## Pide un número y lo pasa a cb.
func number(title: String, now: int, lo: int, hi: int, cb: Callable) -> void:
	var v := UI.dialog(t, title, 360)
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.value = now
	s.get_line_edit().add_theme_font_size_override("font_size", 24)
	v.add_child(s)
	var go := func(_x = null):
		s.apply()
		UI.close(v)
		cb.call(int(s.value))
	s.get_line_edit().text_submitted.connect(go)
	t._row(v, [["Aceptar", go, true], ["Cancelar", func(): UI.close(v)]])
	s.get_line_edit().grab_focus()
	s.get_line_edit().select_all()

func _people(cb: Callable, me := true) -> Array:
	return t.view.get("players", []).filter(func(p): return me or p.playerId != Game.pid).map(func(p): return [Game.pname(p.playerId), func(): cb.call(p.playerId)])

# ---------------------------------------------------------------- una carta

func card_menu(c: Dictionary, zone: String) -> void:
	var u := str(c.get("u", ""))
	if u == "" or t.watching or t.over or not HERE.has(zone):
		return
	var ids := [u]
	var it: Array = []
	if zone == "bf":
		it.append(["Enderezar" if c.get("t", false) else "Girar", func(): order({"op": "girar", "ids": ids, "poner": not c.get("t", false)})])
		it.append(["Poner contadores", COUNTERS.map(func(k): return [k[1], func(): number(Lang.x("¿Cuántos contadores?"), 1, 1, 999, func(n): order({"op": "contador", "ids": ids, "tipo": k[0], "n": n}))]) + [["Otro...", func(): _other(ids)]]])
		var has: Array = _counters(u)
		if has.size() > 0:
			it.append(["Quitar contadores", has.map(func(k): return ["%s (%d)" % [k[0], k[1]], func(): number(Lang.x("¿Cuántos contadores?"), 1, 1, k[1], func(n): order({"op": "contador", "ids": ids, "tipo": k[0], "n": -n}))])])
		it.append(["Cambiar fuerza y resistencia...", func(): _power(ids)])
		it.append(["Dar habilidades...", func(): _keys(ids)])
		it.append(["Crear copias...", func(): number(Lang.x("¿Cuántas?"), 1, 1, 60, func(n): order({"op": "copia", "ids": ids, "n": n}))])
		it.append(["Dar el control a", _people(func(p): order({"op": "control", "ids": ids, "quien": p}))])
		it.append("-")
	for z in ZONES:
		if z[0] == HERE[zone] or z[0] == "mando" and not c.get("cm", false) and not _chief(c):
			continue
		if z[0] == "mesa":
			it.append(["Al campo", func(): order({"op": "mover", "ids": ids, "zona": "mesa"})])
			it.append(["Al campo, girada", func(): order({"op": "mover", "ids": ids, "zona": "mesa", "girada": true})])
			it.append(["Poner en mesa boca abajo", func(): order({"op": "mover", "ids": ids, "zona": "mesa", "abajo": true})])
		else:
			it.append([z[1], func(): order({"op": "mover", "ids": ids, "zona": z[0]})])
	UI.menu(t, it, t.get_global_mouse_position())

func _chief(c: Dictionary) -> bool:
	return t.chiefs.keys().any(func(k): return k.begins_with(Motor.bare(str(c.get("n", ""))) + "|") or k.begins_with(str(c.get("n", "")) + "|"))

func _counters(u: String) -> Array:
	for p in t.view.get("players", []):
		var q: Dictionary = p.battlefield.get(u, {})
		if q.get("counters") is Array:
			return q.counters.map(func(k): return [str(k.name), int(k.count)])
	return []

func _other(ids: Array, who := "") -> void:
	var v := UI.dialog(t, "Poner contadores", 420)
	var e := LineEdit.new()
	e.placeholder_text = "Tipo, en inglés: verse, quest, finality..."
	v.add_child(e)
	var s := SpinBox.new()
	s.min_value = -99
	s.max_value = 999
	s.value = 1
	v.add_child(s)
	t._row(v, [["Aceptar", func():
		s.apply()
		if e.text.strip_edges() != "":
			var o := {"op": "contador", "ids": ids, "tipo": e.text.strip_edges(), "n": int(s.value)}
			if who != "":
				o["quien"] = who
			order(o)
		UI.close(v), true], ["Cancelar", func(): UI.close(v)]])
	e.grab_focus()

func _power(ids: Array) -> void:
	var v := UI.dialog(t, "Fuerza y resistencia", 420)
	var h := HBoxContainer.new()
	v.add_child(h)
	var a: Array = []
	for i in 2:
		var s := SpinBox.new()
		s.min_value = -999
		s.max_value = 999
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(s)
		a.append(s)
	var how := OptionButton.new()
	how.add_item("Sumar a lo que tiene")
	how.add_item("Ponerla en ese valor")
	v.add_child(how)
	var long := CheckBox.new()
	long.text = "Que dure toda la partida, no solo este turno"
	v.add_child(long)
	t._row(v, [["Aceptar", func():
		a[0].apply()
		a[1].apply()
		order({"op": "fuerza", "ids": ids, "p": int(a[0].value), "t": int(a[1].value), "base": how.selected == 1, "siempre": long.button_pressed})
		UI.close(v), true], ["Cancelar", func(): UI.close(v)]])

func _key_boxes(v: Control) -> Array:
	var g := GridContainer.new()
	g.columns = 4
	v.add_child(g)
	return KEYS.map(func(k):
		var b := CheckBox.new()
		b.text = k[1]
		g.add_child(b)
		return b)

func _picked(l: Array) -> Array:
	var o: Array = []
	for i in l.size():
		if l[i].button_pressed:
			o.append(KEYS[i][0])
	return o

func _keys(ids: Array) -> void:
	var v := UI.dialog(t, "Dar habilidades", 640)
	var l := _key_boxes(v)
	var long := CheckBox.new()
	long.text = "Que dure toda la partida, no solo este turno"
	v.add_child(long)
	t._row(v, [["Aceptar", func():
		var k := _picked(l)
		if k.size() > 0:
			order({"op": "habilidad", "ids": ids, "cuales": k, "siempre": long.button_pressed})
		UI.close(v), true], ["Cancelar", func(): UI.close(v)]])

# ---------------------------------------------------------------- un jugador y su biblioteca

func player_menu(p: String) -> void:
	if t.watching or t.over:
		return
	var it: Array = [
		["Ganar vidas...", func(): number(Lang.x("Vidas que gana"), 1, 1, 9999, func(n): order({"op": "vida", "quien": p, "n": n}))],
		["Perder vidas...", func(): number(Lang.x("Vidas que pierde"), 1, 1, 9999, func(n): order({"op": "vida", "quien": p, "n": -n}))],
		["Poner las vidas en...", func(): number(Lang.x("Vidas"), int(Game.state(p).get("life", 40)), -999, 9999, func(n): order({"op": "vida", "quien": p, "n": n, "poner": true}))],
		["Contadores", [["poison", "Veneno"], ["energy", "Energía"], ["experience", "Experiencia"], ["rad", "Radiación"]].map(func(k): return [k[1], func(): number(Lang.x("Cuántos (en negativo, se quitan)"), 1, -99, 99, func(n): order({"op": "contador", "ids": [], "quien": p, "tipo": k[0], "n": n}))]) + [["Otro...", func(): _other([], p)]]]]
	if p == Game.pid:
		it += ["-", ["Crear fichas...", tokens], ["Ponerme maná", [["W", "Blanco"], ["U", "Azul"], ["B", "Negro"], ["R", "Rojo"], ["G", "Verde"], ["C", "Incoloro"]].map(func(k): return [k[1], func(): number(Lang.x("¿Cuánto?"), 1, 1, 60, func(n): order({"op": "mana", "colores": range(n).map(func(_i): return k[0])}))])]]
	it += ["-", ["Robar cartas...", func(): number(Lang.x("¿Cuántas?"), 1, 1, 60, func(n): order({"op": "robar", "quien": p, "n": n}))], ["Milear cartas...", func(): number(Lang.x("¿Cuántas?"), 1, 1, 60, func(n): order({"op": "moler", "quien": p, "n": n}))]]
	if p == Game.pid:
		it += [["Buscar en mi biblioteca", [["mano", "Y a la mano"], ["mesa", "Y al campo"], ["arriba", "Y arriba de la biblioteca"], ["cementerio", "Y al cementerio"], ["exilio", "Y al exilio"]].map(func(z): return [z[1], func(): number(Lang.x("¿Cuántas?"), 1, 1, 60, func(n): order({"op": "buscar", "zona": z[0], "n": n}))])], ["Barajar mi biblioteca", func(): order({"op": "barajar"})]]
	UI.menu(t, it, t.get_global_mouse_position())

# ---------------------------------------------------------------- fichas

var deck: Dictionary = {}

func _known() -> Array:
	var o: Array = []
	var seen := {}
	for c in deck.get("cards", []):
		for q in Cards.db.get(c.id, {}).get("tk", []):
			if q.n != "Copy" and not seen.has(q.n + q.type):
				seen[q.n + q.type] = true
				o.append(q.id)
	return o

## Lo que el motor necesita saber de una ficha de Scryfall.
func _from(id: String) -> Dictionary:
	var k: Dictionary = Cards.db.get(id, {})
	var f: Dictionary = k.faces[0]
	var low := str(f.get("or", "")).to_lower()
	var ty := str(k.type).get_slice("//", 0).replace("Token", "").replace("Legendary", "")
	return {"op": "ficha", "nombre": str(k.n).get_slice(" // ", 0), "p": int(str(f.get("p", "0"))), "t": int(str(f.get("t", "0"))), "colores": k.get("ci", []), "tipos": Array(ty.get_slice("—", 0).split(" ", false)),
		"subtipos": Array(ty.get_slice("—", 1).split(" ", false)) if ty.contains("—") else [], "cuales": KEYS.map(func(q): return q[0]).filter(func(q): return Combat.rx("(^|\\n|, )" + q + "\\b").search(low) != null), "texto": low.strip_edges() != ""}

func tokens() -> void:
	var v := UI.dialog(t, "Crear fichas", 900)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	v.add_child(top)
	var q := LineEdit.new()
	q.placeholder_text = "Buscar una ficha: Treasure, Soldado, Zombie..."
	q.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(q)
	top.add_child(UI.label("Cantidad"))
	var n := SpinBox.new()
	n.min_value = 1
	n.max_value = 60
	top.add_child(n)
	var tap := CheckBox.new()
	tap.text = "Giradas"
	top.add_child(tap)
	var info := UI.label("Las tuyas y las que crea tu mazo:", 16, UI.SOFT)
	v.add_child(info)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(900, clampf(t.size.y - 600, 210, 420))
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var g := GridContainer.new()
	g.columns = 6
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	sc.add_child(g)
	var make := func(o: Dictionary):
		n.apply()
		o["n"] = int(n.value)
		o["girada"] = tap.button_pressed
		order(o)
		UI.close(v)
	var show := func(l: Array):
		for c in g.get_children():
			c.queue_free()
		for id in l:
			if id is String and not Cards.db.has(id):
				continue
			var h := Button.new()
			h.custom_minimum_size = Vector2(140, 140 * CardView.RATIO)
			h.flat = true
			var cv := CardView.new()
			cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(cv)
			g.add_child(h)
			if id is Dictionary:
				cv.setup(face(id), "", "token")
				h.pressed.connect(func():
					teach(id)
					make.call(id.o.duplicate(true)))
				var x := UI.button("x", func():
					Game.profile["fichas2"] = Game.profile.get("fichas2", []).filter(func(k): return k != id)
					Game.save_profile()
					h.queue_free())
				x.tooltip_text = "Quitar de tu perfil"
				x.position = Vector2(106, 4)
				x.size = Vector2(30, 28)
				h.add_child(x)
			else:
				cv.setup({"s": id, "n": Cards.db[id].n}, "", "token")
				h.pressed.connect(func(): make.call(_from(id)))
			cv.place(Vector2.ZERO, h.custom_minimum_size, 0, false)
	var mine := _known()
	var saved: Array = Game.profile.get("fichas2", [])
	show.call(saved + mine)
	var need: Array = mine.filter(func(i): return not Cards.db.has(i))
	if need.size() > 0:
		var r := await Cards.api("/cards/collection", {"identifiers": need.slice(0, 75).map(func(i): return {"id": i})})
		for c in r.get("data", []):
			Cards.add(c)
		if not is_instance_valid(g):
			return
		if q.text == "":
			show.call(saved + mine)
	if saved.is_empty() and mine.is_empty():
		info.text = "Tu mazo no crea fichas conocidas. Búscala arriba o invéntala abajo."
	q.text_submitted.connect(func(x: String):
		info.text = "Buscando..."
		var l: Array = []
		for pre in ["t:token ", "t:token lang:es "]:
			var r := await Cards.api("/cards/search?unique=art&q=" + (pre + x).uri_encode())
			for c in r.get("data", []).slice(0, 24):
				l.append(Cards.add(c).id)
			if l.size() > 0:
				break
		if not is_instance_valid(g):
			return
		info.text = "Pulsa una ficha para crearla:" if l.size() > 0 else "No hay ninguna ficha con ese nombre. Prueba en inglés o invéntala abajo."
		show.call(l))
	_invent(v, info, make)
	q.grab_focus()

func _invent(v: Control, info: Label, make: Callable) -> void:
	v.add_child(UI.label("Inventar una ficha", 20, UI.TEXT, UI.display))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	var nm := LineEdit.new()
	nm.placeholder_text = "Nombre"
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(nm)
	var ty := OptionButton.new()
	for x in ["Criatura", "Criatura artefacto", "Artefacto", "Encantamiento", "Tierra"]:
		ty.add_item(x)
	h.add_child(ty)
	var sub := LineEdit.new()
	sub.placeholder_text = "Tipo, en inglés: Cat"
	sub.custom_minimum_size.x = 180
	h.add_child(sub)
	var pt: Array = []
	for i in 2:
		var s := SpinBox.new()
		s.max_value = 999
		s.value = 1
		s.tooltip_text = "Fuerza" if i == 0 else "Resistencia"
		h.add_child(s)
		pt.append(s)
	var cl := HBoxContainer.new()
	v.add_child(cl)
	var cols: Array = [["W", "Blanco"], ["U", "Azul"], ["B", "Negro"], ["R", "Rojo"], ["G", "Verde"]].map(func(k):
		var b := CheckBox.new()
		b.text = k[1]
		cl.add_child(b)
		return [k[0], b])
	var keys := _key_boxes(v)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var url := LineEdit.new()
	url.placeholder_text = "Enlace de una imagen, si quieres"
	url.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(url)
	var full := OptionButton.new()
	full.add_item("Con marco y nombre")
	full.add_item("La imagen es la carta entera")
	row.add_child(full)
	var go := UI.button("Crear ficha propia", func(): pass, true)
	row.add_child(go)
	go.pressed.connect(func():
		go.disabled = true
		var art = await _image(url.text.strip_edges(), full.selected == 1, info)
		if not is_instance_valid(go):
			return
		go.disabled = false
		if art == null:
			return
		var types: Array = [["Creature"], ["Artifact", "Creature"], ["Artifact"], ["Enchantment"], ["Land"]][ty.selected]
		var body: bool = types.has("Creature")
		for s in pt:
			s.apply()
		# el nombre es la clave de su imagen: sin tildes, que el motor las quita
		var name := Combat.rx("[^A-Za-z0-9 ',-]").sub(Motor.bare(nm.text), "", true).strip_edges().left(30)
		var one := {"o": {"op": "ficha", "inventada": true, "nombre": name if name != "" else "Ficha", "p": int(pt[0].value) if body else 0, "t": int(pt[1].value) if body else 0, "tipos": types,
			"subtipos": Array(sub.text.capitalize().split(" ", false)), "colores": cols.filter(func(k): return k[1].button_pressed).map(func(k): return k[0]), "cuales": _picked(keys)}, "art": art, "n": nm.text.left(30) if nm.text.strip_edges() != "" else "Ficha"}
		Game.profile["fichas2"] = ([one] + Game.profile.get("fichas2", []).filter(func(k): return k != one)).slice(0, 40)
		Game.save_profile()
		teach(one)
		make.call(one.o.duplicate(true)))

func _image(u: String, whole: bool, info: Label) -> Variant:
	if u == "":
		return ["", false]
	if u.begins_with("http://"):
		u = "https://" + u.substr(7)
	elif not u.begins_with("https://"):
		u = "https://" + u
	info.text = "Descargando la imagen..."
	var kind := "card" if whole else "tok"
	var err: String = "" if Cards.web_tex.get(kind + u) else await Cards.load_web(u, kind)
	if is_instance_valid(info):
		info.text = err
	return [u, whole] if err == "" else null

## Cómo se pinta una ficha inventada.
func face(one: Dictionary) -> Dictionary:
	var o: Dictionary = one.o
	var body: bool = o.tipos.has("Creature")
	var c := {"s": "", "n": one.n, "x": {"n": one.n, "type": " ".join(o.tipos) + (" — " + " ".join(o.subtipos) if o.subtipos.size() > 0 else ""), "text": ", ".join(KEYS.filter(func(k): return o.cuales.has(k[0])).map(func(k): return Lang.x(k[1]))), "p": str(o.p) if body else "", "t": str(o.t) if body else "", "or": ""}}
	Game.dress(c, one.art)
	return c

## Que todos los de la sala sepan cómo es esta ficha.
func teach(one: Dictionary) -> void:
	arts[str(one.o.nombre)] = one
	if t.online:
		Net.send({"k": "me", "a": "arte", "one": one})
		var hb: Hub = t.get_parent().hub
		if hb:
			if not hb.call.has("arts"):
				hb.call["arts"] = []
			hb.call.arts.append(one)

func learn(one) -> void:
	if one is Dictionary and one.get("o") is Dictionary and one.get("art") is Array and one.o.get("tipos") is Array and one.o.get("subtipos") is Array and one.o.get("cuales") is Array and arts.size() < 200:
		one["n"] = str(one.get("n", "")).left(30)
		arts[str(one.o.get("nombre", "")).left(30)] = one
		t._resee()
