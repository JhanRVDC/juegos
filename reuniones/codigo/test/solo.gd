extends Node
var main
var n_ok := 0
var err := 0
func w(t: float): await get_tree().create_timer(t).timeout
func shot(n):
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("MESA_OUT") + "/" + n + ".png")
func ok(c, t):
	if c: n_ok += 1
	else: err += 1
	print("OK   " if c else "FAIL ", t)
func _ready():
	main = get_parent(); await w(.5)
	if Cards.list_decks().size() < 4:
		for id in ["1Pr-4hpbxEq62ArYb1Y6yg", "6-xqeqeekkeuI8I3tg1yyw", "XxpLSd4lFkuUpcqMSZFubA", "e5jNQInCW06bN-tZ9yEt9Q"]:
			var meta = await Cards.read_link("moxfield", id); var res = await Cards.resolve_rows(meta.rows, "es", func(_x): pass)
			main._store(main._finish(res, meta))
	for d in Cards.list_decks():
		var m := Level.measure(d); print("NIVEL ", d.name, " => ", m.b, " | ", " ".join(m.why), " | ", Level.stats_line(m))
	if OS.has_environment("LANG2"): Lang.use(OS.get_environment("LANG2"))
	if OS.has_environment("SHOTS"):
		await shots()
		for k in Lang.miss: if Combat.rx("[áéíóúñ¿]| (de|la|el|los|las|un|una|que|con|en|por|para|no|tu|se) ").search(k): print("SIN TRADUCIR: ", k)
		print("FIN"); get_tree().quit(); return
	var games := int(OS.get_environment("GAMES"))
	for g in games:
		await game(g)
	print("FIN ok=%d mal=%d" % [n_ok, err]); get_tree().quit()
func riv(b, n, i) -> Array:
	var o := []; var used := []; var dl := Cards.list_decks()
	for k in n:
		var d := {}
		if OS.has_environment("PUB"): d = await Cards.rival_deck(b, func(_t): pass, used)
		if d.is_empty(): d = dl[(i + k) % dl.size()]
		used.append(d.get("file", "")); o.append({"name": ["Rufo", "Berta", "Lope"][k], "deck": d})
	return o
func press(t):
	for c in t.get_children():
		if c is ColorRect and c.visible and not c.is_queued_for_deletion():
			for b in c.find_children("*", "Button", true, false):
				if b.text != "" and b.text in ["Resolver el combate", "Al cementerio", "Al exilio", "A la mano", "A la biblioteca", "Dar el control", "Descartar una al azar", "Sacrificar la peor criatura", "Mis criaturas al cementerio", "Mis criaturas al exilio"] or b.text.begins_with("Perder ") or b.text.begins_with("Ganar "):
					if b.text == "Resolver el combate":
						for ob in c.find_children("*", "OptionButton", true, false):
							if ob.item_count > 1 and randf() < .5: ob.select(1); ob.item_selected.emit(1)
					b.pressed.emit(); return
func game(i):
	seed(int(OS.get_environment("SEED")) * 100 + i)
	var b: int = 1 + (i + int(OS.get_environment("SEED"))) % 5; var n: int = 1 + int(i) % 3; var dl := Cards.list_decks()
	var r := await riv(b, n, i)
	print("== partida ", i, " bracket ", b, " rivales ", r.map(func(x): return x.deck.name))
	var mio: Dictionary = dl[i % dl.size()]
	if OS.has_environment("PUB"):
		var q = await Cards.rival_deck(b, func(_t): pass, r.map(func(x): return x.deck.get("file", "")))
		if not q.is_empty(): mio = q
	print("   comandantes: ", ([mio] + r.map(func(x): return x.deck)).map(func(d): return ", ".join(d.cards.filter(func(c): return c.cmd).map(func(c): return c.n))))
	main.start_solo(mio, r, b, 0.03)
	var t0 := Time.get_ticks_msec(); var tk := ""; var stuck := t0; var played := {}
	while Time.get_ticks_msec() - t0 < 100000:
		await get_tree().process_frame
		if main.kind != "table" or not Game.in_game(): continue
		var t = main.screen; press(t)
		for p in Net.peers: 
			for z in Net.peers[p].me.zones.values():
				for c in z: if not c.has("u"): ok(false, "carta rota")
		if t.told: break
		var k := Game._turn_key()
		if k != tk: tk = k; stuck = Time.get_ticks_msec()
		if Time.get_ticks_msec() - stuck > 25000:
			ok(false, "atascada en %s fase %s busy=%s wait=%s" % [Game.pname(Game.table.active), Game.table.phase, Net.peers.values().map(func(x): return x.busy), Net.peers.values().map(func(x): return x.waiting)]); break
		if Game.table.active == Game.pid and not played.has(k) and not Game.me.dead:
			played[k] = true; Game.untap_all(); Game.draw_cards(1); Game.set_phase(3)
			for q in 3:
				var h: Array = Game.me.zones.hand.filter(func(c): return Cards.db.get(c.s, {}).get("type", "").contains("Land") if q == 0 else true)
				if h.size() > 0: t.play([h.pick_random().u])
			await w(.05); var foe: Array = t._opponents().filter(func(p): return not Game.others[p].dead)
			var cr: Array = Game.me.zones.bf.filter(func(c): return Game.is_creature(c) and not c.t)
			if foe.size() > 0 and cr.size() > 0:
				Game.set_phase(4); Game.attack(cr.map(func(c): return c.u), foe.pick_random()); await w(.25)
			if foe.size() > 0 and Game.others[foe[0]].zones.bf.size() > 0 and randf() < .3:
				Game.tell(foe[0], {"act": ["gy", "ex", "hand", "take", "tap"].pick_random(), "u": [Game.others[foe[0]].zones.bf.pick_random().u], "who": Game.pid})
			await w(.1); Game.pass_turn()
	await w(.3)
	var tot := {}
	var lives := []
	var all: Array = [Game] + Net.peers.values()
	for g in all:
		lives.append("%s %d%s mesa %d" % [g.me.name, g.me.life, " fuera" if g.me.dead else "", g.me.zones.bf.size()])
		for z in g.me.zones.values():
			for c in z:
				if not c.get("k", false): tot[c.o] = int(tot.get(c.o, 0)) + 1
	ok(tot.values().all(func(v): return v == 100), "100 cartas por jugador: %s" % [tot.values()])
	for p in Net.peers: print("   en mano de ", Net.peers[p].me.name, ": ", Net.peers[p].me.zones.hand.map(func(c): return c.n))
	print("   turno ", Game.table.turn, ", ", (Time.get_ticks_msec() - t0) / 1000, " s: ", lives, " fin=", main.screen.told if main.kind == "table" else "?")
	if OS.has_environment("LOG"): 
		for l in Game.log_lines.slice(0, 90): print("     ", Game.pname(l.p), ": ", Combat.rx("\\[\\[[^|]*\\|([^\\]]*)\\]\\]").sub(l.x, "$1", true))
	Game.leave_room(); main.home(); await w(.3)
	ok(Net.peers.is_empty() and Net.room == "", "sale limpia")
func shots():
	if OS.has_environment("STYLE"):
		var q := OS.get_environment("STYLE").split(",")
		Game.profile["style"] = q[0]
		if q.size() > 2: Game.profile["c1"] = q[1]; Game.profile["c2"] = q[2]
		main.home(); await w(1); main._styles(); await w(1); await shot("s0_estilos")
	main.home(); await w(3); await shot("s1_portada")
	main.solo_dialog(); await w(.6); await shot("s2_contra_ia")
	main.home(); main.deck_editor(Cards.list_decks()[1], func(_d): pass); await w(4); await shot("s3_nivel"); main.home()
	var r := await riv(3, 3, 0)
	main.start_solo(Cards.list_decks()[0], r, 3, 0.1); await w(1.5)
	var c := 0
	for i in 900:
		await w(.1); var t = main.screen
		if main.kind != "table": continue
		var dl: Array = t.get_children().filter(func(x): return x is ColorRect and x.visible and not x.is_queued_for_deletion())
		if dl.size() > 0 and c < 8 and (c < 2 or dl[0].find_children("*", "OptionButton", true, false).size() > 0): c += 1; await w(1.2); await shot("s4_panel%d" % c)
		press(t)
		if Game.table.active == Game.pid and Game.table.on:
			Game.untap_all(); Game.draw_cards(1)
			for q in 4:
				var h: Array = Game.me.zones.hand.filter(func(k): return Cards.db.get(k.s, {}).get("type", "").contains("Land") == (q == 0))
				if h.size() > 0: t.play([h[0].u])
			await w(.2); Game.pass_turn()
		if int(Game.table.turn) > int(OS.get_environment("STOP") if OS.has_environment("STOP") else "8") or t.told: break
	Net.paused = true
	if OS.has_environment("STOP"):
		var bf: Array = Game.me.zones.bf
		await w(1); press(main.screen); await w(1)
		Game.put_at([bf[0].u], Vector2(.2, .1)); Game.put_at([bf[-2].u], Vector2(.8, .45)); await w(1)
		main.screen.preview(Game.me.zones.bf[0]); await w(3); await shot("s7_libre")
		for i in Game.me.zones.bf.size(): if Game.me.zones.bf[i].has("px"): print("LIBRE ", Game.me.zones.bf[i].n)
		return
	var bp: String = Net.peers.keys().filter(func(p): return not Game.others[p].dead and Game.others[p].zones.bf.any(Game.is_creature))[0]
	main.screen._blocks(bp, {"u": Game.others[bp].zones.bf.filter(Game.is_creature).slice(0, 4).map(func(c): return c.u)}); await w(1)
	for ob in main.screen.find_children("*", "OptionButton", true, false):
		if ob.item_count > 1: ob.select(1); ob.item_selected.emit(1); break
	await w(1); await shot("s6_bloqueos"); await w(4); press(main.screen); await w(1); await shot("s5_mesa")
