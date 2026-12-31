extends "res://test/ola.gd"
func use(c, eff := ""):
	var r := Resolver.new(t); t.add_child(r); await r.run(c, eff if eff != "" else Watch.triggers(c)[0].eff); await w(.6); r.queue_free()
func _ready():
	await w(1); main = get_parent(); await decks(); Lang.use("es"); var ds := Cards.list_decks(); Game.profile["mode"] = "auto"; main.start_solo(ds[0], [{"name": "Rufo", "deck": ds[1]}], 3, 5.0); await w(3); Net.paused = true; t = main.screen; Game.set_me({"kept": Game.me.gid}); shut(); Game.set_table({"active": Game.pid, "on": true}); await turn(5); Net.paused = false
	var foe: String = Game.others.keys()[0]; var bot = (Net.peers.values() if Net.peers is Dictionary else Net.peers).filter(func(b): return b.pid == foe)[0]; bot.busy = true; t._auto_key = Game._turn_key(); Purse.other = true
	var give := func(n: String): var k = Cards.add(await Cards.api("/cards/named?exact=" + n.uri_encode())); var c := {"u": bot._uid(), "s": k.id, "n": k.n, "o": bot.pid, "t": false, "r": 0}; c["r"] = bot.default_row(c); bot.me.zones.bf.append(c); bot._commit(); bot._flush(); await w(.5); return c
	Game.set_table({"phase": 3})
	var cl = await add("Clavileño, First of the Blessed"); var v1 = await add("Vampire Nighthawk"); var v2 = await add("Bloodghast"); var os = await add("Grizzly Bears"); print("  CLAVI ", Watch.triggers(cl).map(func(q): return [q.evs, q.eff]))
	print("  PLAN ", Resolver.plan(Watch.triggers(cl)[0].eff).steps.map(func(x): return [x.k, x.m[0]]), Resolver.plan(Watch.triggers(cl)[0].eff).rest)
	t._auto_key = Game._turn_key(); t.strike([v1.u, v2.u, os.u], foe); await w(2.5); await shot("cv1"); print("  VENTANAS ", boxes().size()); await choose("Vampire Nighthawk"); await w(1.2); var f = Game.find(v1.u); print("  NIGHT ", f[2].get("atp", ""), " | ", f[2].get("gq", "")); ok(Watch._types(f[2]).contains("Demon"), "el Nighthawk es Demonio"); await shot("cv2")
	Game.edit([v1.u, v2.u, os.u], func(c): c.erase("atk")); Game.set_table({"phase": 5}); var h: int = Game.me.zones.hand.size(); Game.move([v1.u], "gy"); await w(2.5); await quiet(); await shot("cv3"); ok(Game.me.zones.hand.size() == h + 1, "roba al morir"); var tk: Array = Game.me.zones.bf.filter(func(c): return c.get("k", false)); ok(tk.size() == 1 and tk[0].t and Combat.pt(tk[0]) == Vector2i(4, 3), "ficha: %s" % [tk.map(func(c): return [c.n, Combat.pt(c), c.t, Combat.has(c, "flying")])])
	print("FIN"); get_tree().quit()
