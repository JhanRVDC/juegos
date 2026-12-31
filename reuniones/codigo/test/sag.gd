extends "res://test/ola.gd"
func use(c, eff := ""):
	var r := Resolver.new(t); t.add_child(r); await r.run(c, eff if eff != "" else Watch.triggers(c)[0].eff); await w(.6); r.queue_free()
func _ready():
	await w(1); main = get_parent(); await decks(); Lang.use("es"); var ds := Cards.list_decks(); Game.profile["mode"] = "auto"; main.start_solo(ds[0], [{"name": "Rufo", "deck": ds[1]}], 3, 5.0); await w(3); Net.paused = true; t = main.screen; Game.set_me({"kept": Game.me.gid}); shut(); Game.set_table({"active": Game.pid, "on": true}); await turn(5); Net.paused = false
	var foe: String = Game.others.keys()[0]; var bot = (Net.peers.values() if Net.peers is Dictionary else Net.peers).filter(func(b): return b.pid == foe)[0]; bot.busy = true; t._auto_key = Game._turn_key(); Purse.other = true
	var give := func(n: String): var k = Cards.add(await Cards.api("/cards/named?exact=" + n.uri_encode())); var c := {"u": bot._uid(), "s": k.id, "n": k.n, "o": bot.pid, "t": false, "r": 0}; c["r"] = bot.default_row(c); bot.me.zones.bf.append(c); bot._commit(); bot._flush(); await w(.5); return c
	Game.set_table({"phase": 3})
	var cl = await add("Clive, Ifrit's Dominant"); await w(.5); print("  CLIVE ", Game.find(cl.u)[2].get("c", {}), " ", Watch._types(Game.find(cl.u)[2]), " ", Watch.triggers(Game.find(cl.u)[2]).map(func(q): return [q.evs, q.eff]), " ", Resolver.abilities(cl).map(func(a): return [a.cost, a.eff]))
	Game.move([cl.u], "hand"); shut(); fund("R", 6); t.play([cl.u]); await w(2); await shot("sg1"); ok(not Game.find(cl.u)[2].get("c", {}).has("capítulo"), "Clive no entra con capítulo"); shut()
	use(cl, Resolver.abilities(Game.find(cl.u)[2])[0].eff); await w(1.5); var f = Game.find(cl.u); ok(f[0] == "bf" and int(f[2].get("f", 0)) == 1 and int(f[2].get("c", {}).get("capítulo", 0)) == 1, "se da la vuelta y capítulo 1: %s f=%s %s" % [f[0], f[2].get("f", 0), f[2].get("c", {})]); await w(1.5); await shot("sg2"); print("  CAP ", Watch.triggers(f[2]).map(func(q): return [q.evs, q.eff.left(90)]))
	print("FIN"); get_tree().quit()
