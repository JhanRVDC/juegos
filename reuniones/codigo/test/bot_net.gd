extends "res://test/bot.gd"
func ana() -> void: await chaos()
func beto() -> void: await chaos()
func carla() -> void: await chaos()
func dani() -> void: await chaos()
func chaos() -> void:
	seed(hash(who + OS.get_environment("MESA_SEED")))
	Game.set_me({"mode": "ayudas"})
	for i in 8: Game.move([Game.me.zones.lib[0].u], "bf")
	var t0 := Game.now()
	var n := 0
	while Game.now() - t0 < 45:
		n += 1
		var bf: Array = Game.me.zones.bf.map(func(q): return q.u)
		var ot: Array = Game.others.keys()
		match randi() % 9:
			0, 1: if bf.size(): Game.give(bf.pick_random(), ot.pick_random())
			2: if bf.size(): Game.move([bf.pick_random()], ["gy", "hand", "ex", "lib"].pick_random())
			3: if Game.me.zones.hand.size(): Game.move([Game.me.zones.hand.pick_random().u], "bf")
			4: Game.draw_cards(1)
			5: if bf.size(): Game.attack([bf.pick_random()], ot.pick_random())
			6: if Game.can_turn(): Game.next_phase()
			7: if randi() % 5 == 0: Game.undo()
			8:
				if randi() % 14 == 0:
					for l in Net.links:
						if l.ws: l.ws.close()
				elif randi() % 25 == 0 and who != "ana":
					var code := Net.room
					Game._write_save(); Net.leave(); Game._blank(); await w(1.0); Game.join_room(code); main._route()
		await w(0.12)
	await w(12)
	var mine := 0
	for p in Game.players():
		var z: Dictionary = Game.state(p).zones
		for k in z: mine += z[k].filter(func(q): return q.o == Game.pid and not q.get("k", false)).size()
	ok(mine == 100, "sus 100 cartas siguen existiendo tras %d acciones (hay %d)" % [n, mine])
	print("ESTADO ", who, " ", hash([Game.table.active, int(Game.table.turn), int(Game.table.phase)]))
