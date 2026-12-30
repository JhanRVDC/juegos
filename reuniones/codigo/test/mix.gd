extends "res://test/trio.gd"
func _ready():
	await w(1); var main = get_parent(); var who := OS.get_environment("WHO"); Game.profile.name = who; var host := who == "ana"
	if Cards.list_decks().is_empty():
		var meta = await Cards.read_link("moxfield", "1Pr-4hpbxEq62ArYb1Y6yg"); var r = await Cards.resolve_rows(meta.rows, "es", func(_x): pass); main._store(main._finish(r, meta))
	var d: Dictionary = Cards.list_decks()[0]; var md := "auto" if host else "ayudas"
	if not host: Game.pid += "b"
	Game.join_room("BQTSPERB"); if host: Game.table.host = Game.pid; Game.table.v = 5
	main.lobby(); Game.set_deck(d); Game.profile["mode"] = md; Game.set_me({"mode": md, "ready": true, "name": who})
	ok(await until(func(): return Game.others.size() >= 1), "ve al otro")
	if host:
		await w(1); await shot("mix0"); Game.add_bot({"name": "Rufo", "deck": d}, 3); Game.add_bot({"name": "Berta", "deck": d}, 3)
	ok(await until(func(): return Game.others.size() == 3 and Game.others.values().filter(func(o): return o.get("ai", false)).size() == 2), "sala con dos personas y dos bots"); await w(1); await shot("mix1_" + who)
	if host: Net.pace = .3; Game.start_game()
	ok(await until(func(): return Game.in_game() and Game.table.order.size() == 4 and Game.me.zones.hand.size() == 7), "empieza con cuatro en la mesa")
	await w(1.5); var ask: Array = main.screen.find_children("*", "Button", true, false).filter(func(b): return b.text == "Me la quedo" and b.is_visible_in_tree()); ok(ask.size() == (1 if host else 0), "pregunta por la mano solo en automático"); await shot("mix2_" + who); if ask.size(): ask[0].pressed.emit()
	if host: Game.set_table({"turn": 1, "phase": 0, "active": Net.peers.keys()[0]}); Net.paused = true; await w(3); Game.stack_push(Game.me.zones.lib[0]); Game.me["stack"][-1]["n"] = "Prueba"; Game._commit()
	else:
		ok(await until(func(): return Game.stack_all().any(func(e): return e.n == "Prueba")), "beto ve el hechizo de ana en la pila"); Game.set_hold(true); var had := Game.stack_all().map(func(e): return e.n); await w(17); print("   pila ", had, " -> ", Game.stack_all().map(func(e): return e.n)); ok(Game.stack_all().any(func(e): return e.n == "Prueba"), "beto para la pila 17 s"); await shot("mix_pila"); var it: Array = Game.stack_all().filter(func(e): return e.n == "Prueba"); Game.tell(it[0].p, {"act": "counter", "id": it[0].id}, "ask"); await w(2.5); ok(not Game.stack_all().any(func(e): return e.n == "Prueba"), "y la contrarresta"); Game.set_hold(false)
	if not host: await w(2.5); Game.set_pass(""); ok(await until(func(): return Game.stack_all().any(func(e): return e.n == "Dos")), "llega otro"); var it2: Array = Game.stack_all(); Game.set_pass(it2[-1].id); await w(2.5); ok(not Game.stack_all().any(func(e): return e.n == "Dos"), "con Vale se resuelve sin esperar"); Game.set_easy(true); await w(.6); await shot("mix_easy"); ok(await until(func(): return Game.stack_all().any(func(e): return e.n == "Tres"), 15), "llega otro más"); await w(3); ok(not Game.stack_all().any(func(e): return e.n == "Tres"), "con No respondo pasa solo"); await until(func(): return Game.table.active == Game.pid, 60); await w(.3); ok(not Game.me.get("easy", false), "y se quita al tocarme")
	if host: await w(25); Game.stack_push(Game.me.zones.lib[0]); Game.me["stack"][-1]["n"] = "Dos"; Game._commit(); await w(7); Game.stack_push(Game.me.zones.lib[0]); Game.me["stack"][-1]["n"] = "Tres"; Game._commit(); await w(5); Net.paused = false; Game.set_table({"active": Game.others.keys().filter(func(p): return not Game.is_bot(p))[0], "turn": 1, "phase": 0}); await w(1); Net.paused = true
	if host: ok(Game.countered.size() == 1, "a ana le consta"); Net.paused = false
	var seen := {}; var drew := false; var t := 0.0; var back := false
	while t < 170 and int(Game.table.turn) < 5:
		await w(.4); t += .4; seen[Game.table.active] = true
		if Game.table.active == Game.pid:
			var h: int = Game.me.zones.hand.size()
			if host:
				if await until(func(): return int(Game.table.phase) == 3 or Game.table.active != Game.pid, 12) and Game.table.active == Game.pid: drew = drew or Game.me.zones.hand.size() == h + 1
			await w(.6); var l: Array = Game.me.zones.hand.filter(func(c): return Game.default_row(c) == 2)
			if l.size() and Game.table.active == Game.pid: main.screen.play([l[0].u])
			if Game.table.active == Game.pid: Game.pass_turn()
			await w(1)
		if host and not back and int(Game.table.turn) == 3:
			back = true; var n: int = Game.others[Net.peers.keys()[0]].zones.bf.size(); Game._write_save(); var code := Net.room; var ks := Net.peers.keys(); Game.leave_room(); await w(1); main.join(code) if main.has_method("join") else Game.join_room(code); await w(2.5)
			ok(Net.peers.keys() == ks and Net.peers[ks[0]].me.zones.bf.size() >= n and Game.in_game(), "sale y vuelve: los bots siguen (%d cartas, ahora %d)" % [n, Net.peers.values()[0].me.zones.bf.size() if Net.peers.size() else -1])
			if not main.screen.has_method("play"): main.table_screen() if main.has_method("table_screen") else null
	ok(int(Game.table.turn) >= 5 and seen.size() == 4, "cinco vueltas, juegan los cuatro (%d) en %.0f s" % [seen.size(), t]); if host: ok(drew, "automático: endereza, roba y llega a la principal")
	ok(Game.others.values().filter(func(o): return o.get("ai", false)).all(func(o): return o.zones.bf.size() > 1), "los bots tienen mesa: %s" % [Game.others.values().map(func(o): return o.zones.bf.size())]); await shot("mix3_" + who); await w(5); print("FIN"); get_tree().quit()
func shot(n): await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png(OS.get_environment("MESA_OUT") + "/" + n + ".png")
