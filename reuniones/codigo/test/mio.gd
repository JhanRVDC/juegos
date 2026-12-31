extends "res://test/ola.gd"
func use(c, eff := ""):
	var r := Resolver.new(t); t.add_child(r); await r.run(c, eff if eff != "" else Watch.triggers(c)[0].eff); await w(.6); r.queue_free()
func _ready():
	await w(1); main = get_parent(); await decks(); Lang.use("es"); var ds := Cards.list_decks(); Game.profile["mode"] = "auto"; main.start_solo(ds[0], [{"name": "Rufo", "deck": ds[1]}], 3, 5.0); await w(3); Net.paused = true; t = main.screen; Game.set_me({"kept": Game.me.gid}); shut(); Game.set_table({"active": Game.pid, "on": true}); await turn(5); Net.paused = false
	var foe: String = Game.others.keys()[0]; var bot = (Net.peers.values() if Net.peers is Dictionary else Net.peers).filter(func(b): return b.pid == foe)[0]; bot.busy = true; t._auto_key = Game._turn_key(); Purse.other = true
	var give := func(n: String): var k = Cards.add(await Cards.api("/cards/named?exact=" + n.uri_encode())); var c := {"u": bot._uid(), "s": k.id, "n": k.n, "o": bot.pid, "t": false, "r": 0}; c["r"] = bot.default_row(c); bot.me.zones.bf.append(c); bot._commit(); bot._flush(); await w(.5); return c
	Game.set_table({"phase": 3})
	Game.me.zones.bf.clear(); var clear := func(): Game.me.zones.bf.clear(); Watch.pend.clear(); shut(); Purse.empty(); Game._commit()
	# Zuko: firebending X y lo que viene del exilio
	var zk = await add("Fire Lord Zuko"); t.strike([zk.u], foe); await w(2); print("  ZUKO ", Watch.triggers(zk).map(func(q): return [q.evs, q.eff]), " maná ", Purse.total(Purse.pool())); ok(Purse.total(Purse.pool()) == Combat.pt(zk).x, "Zuko da %d rojos" % Combat.pt(zk).x)
	Game.edit([zk.u], func(c): c.erase("atk")); var ex = await add("Grizzly Bears", "ex"); Game.move([ex.u], "bf", {"put": true}); await w(2); await quiet(); ok(int(Game.find(ex.u)[2].get("c", {}).get("+1/+1", 0)) == 1, "algo entra del exilio: contador a cada una"); clear.call()
	# Jodah
	var jo = await add("Jodah, the Unifier"); var kr = await add("Krenko, Mob Boss", "hand"); await add("Isamaru, Hound of Konda", "lib"); var l0: Array = Game.me.zones.lib; l0.push_front(l0.pop_back()); Purse.empty(); fund("R", 6); t._auto_key = Game._turn_key(); t.play([kr.u]); await w(2.5); await shot("mi1"); print("  JODAH ventanas ", boxes().size()); await press("Hacerlo"); await w(1.2); await shot("mi2"); await press("Lanzarla"); await w(1.5); ok(Game.me.zones.bf.any(func(c): return c.n.begins_with("Isamaru")), "Jodah lanza a Isamaru gratis"); clear.call()
	# Raggadragga, Okinec
	var ra = await add("Raggadragga, Goreguts Boss"); var el = await add("Llanowar Elves"); var os = await add("Grizzly Bears"); await w(.3); ok(Combat.pt(el) == Vector2i(3, 3) and Combat.pt(os) == Vector2i(2, 2), "Raggadragga: elfo %s, oso %s" % [Combat.pt(el), Combat.pt(os)]); Game.move([ra.u], "ex"); Game.counter([os.u], "+1/+1", 2); var ok2 = await add("Sovereign Okinec Ahau"); use(ok2); await w(1.2); ok(int(Game.find(os.u)[2].c["+1/+1"]) == 4, "Okinec: oso con %s" % Game.find(os.u)[2].c); clear.call()
	# Vihaan, Satya
	var vi = await add("Vihaan, Goldwaker"); var so = await add("Sol Ring"); use(so, "create two treasure tokens"); await w(1.2); for q in Watch.triggers(vi): if q.eff.contains("become 3/3"): use(vi, q.eff)
	await w(1); await press("Sí"); await w(.6); print("  VIHAAN ", Game.me.zones.bf.map(func(c): return [c.n, Combat.pt(c), Game.is_creature(c)])); ok(Game.me.zones.bf.filter(func(c): return c.get("k", false) and Game.is_creature(c) and Combat.pt(c) == Vector2i(3, 3)).size() == 2, "Vihaan: tesoros 3/3"); clear.call()
	var sa = await add("Satya, Aetherflux Genius"); os = await add("Grizzly Bears"); t._auto_key = Game._turn_key(); Game.set_table({"phase": 3}); t.strike([sa.u], foe); await w(2.5); await choose("Grizzly Bears"); await w(1.5); print("  SATYA ", Game.me.zones.bf.map(func(c): return [c.n, c.get("k", false), c.t, c.get("atk", "") != ""]), " energía ", Game.me.energy, " ", Game.me.get("dly", [])); ok(Game.me.zones.bf.any(func(c): return c.get("k", false) and c.t and c.has("atk")), "Satya copia atacando"); clear.call()
	# radiación
	Game.me["rad"] = 3; var lf := int(Game.me.life); var gy: int = Game.me.zones.gy.size(); await turn(7); Game.set_table({"phase": 3}); await w(1.5); ok(Game.me.zones.gy.size() == gy + 3 and int(Game.me.rad) == 3 - (lf - int(Game.me.life)), "radiación: muele %d, vidas -%d, quedan %d" % [Game.me.zones.gy.size() - gy, lf - int(Game.me.life), Game.me.rad])
	# daño a criaturas
	var ji = await add("Jackal Pup"); print("  PUP ", Watch.triggers(ji).map(func(q): return [q.evs, q.eff])); lf = int(Game.me.life); Game.obey({"act": "hurt", "u": [ji.u], "n": 2}); await w(2); await quiet(); ok(int(Game.me.life) == lf - 2, "Jackal Pup: %d" % (int(Game.me.life) - lf)); clear.call()
	# maná sin gastar con Yurlok y Omnath
	var yu = await add("Yurlok of Scorch Thrash"); Purse.empty(); Game.set_table({"phase": 5}); await w(.8); Purse.earn(["G", "G"]); Game._commit(); lf = int(Game.me.life); print("  POOL ", Purse.pool(), " ", Extra.said().contains("losing unspent mana"), " ", Purse._mine()); Game.set_table({"phase": 6}); await w(1.5); print("  POOL ", Purse.pool()); ok(int(Game.me.life) == lf - 2, "Yurlok quema %d" % (lf - int(Game.me.life))); clear.call()
	print("FIN"); get_tree().quit()
