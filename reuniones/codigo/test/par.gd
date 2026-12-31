extends "res://test/ola.gd"
func use(c, eff := ""):
	var r := Resolver.new(t); t.add_child(r); await r.run(c, eff if eff != "" else Watch.triggers(c)[0].eff); await w(.6); r.queue_free()
func _ready():
	await w(1); main = get_parent(); await decks(); Lang.use("es"); var ds := Cards.list_decks(); Game.profile["mode"] = "auto"; main.start_solo(ds[0], [{"name": "Rufo", "deck": ds[1]}], 3, 5.0); await w(3); Net.paused = true; t = main.screen; Game.set_me({"kept": Game.me.gid}); shut(); Game.set_table({"active": Game.pid, "on": true}); await turn(5); Net.paused = false
	var foe: String = Game.others.keys()[0]; var bot = (Net.peers.values() if Net.peers is Dictionary else Net.peers).filter(func(b): return b.pid == foe)[0]; bot.busy = true; t._auto_key = Game._turn_key(); Purse.other = true
	var give := func(n: String): var k = Cards.add(await Cards.api("/cards/named?exact=" + n.uri_encode())); var c := {"u": bot._uid(), "s": k.id, "n": k.n, "o": bot.pid, "t": false, "r": 0}; c["r"] = bot.default_row(c); bot.me.zones.bf.append(c); bot._commit(); bot._flush(); await w(.5); return c
	Game.set_table({"phase": 3})
	var mine: Array = Game.me.cmds; print("  CMDS ", mine, " ", Game.me.zones.cmd.size())
	var k2 = await add("Krenko, Mob Boss", "cmd"); k2["cm"] = true; Game.me.cmds = Game.me.cmds + [{"u": k2.u, "s": k2.s, "n": k2.n}]; Game._commit(); await w(1.5)
	Game.commander_damage(bot.me.cmds[0].u, 7); await w(1); await shot("pa1"); ok(t.boards[Game.pid].piles.has("cmd2") and t.boards[Game.pid].piles.cmd2.count == 1, "se ven los dos")
	Game.commander_damage(k2.u, 16); bot.me.cd[mine[0].u] = 12; bot._commit(); bot._flush(); Game.move([k2.u], "bf"); await w(1); await shot("pa2"); ok(t.boards[Game.pid].piles.cmd2.count == 0 and t.boards[Game.pid].piles.cmd.count == 1, "el segundo sale y su hueco queda vacío"); for i in 9: await add("Forest")
	ok(not Game.me.get("cb", false), "sin Ascender no hay bendición"); await add("Wayward Swordtooth"); await w(.6); ok(Game.me.get("cb", false), "bendición sola"); await shot("pa3"); print("FIN"); get_tree().quit()
