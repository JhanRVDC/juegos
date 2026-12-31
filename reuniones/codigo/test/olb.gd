extends "res://test/ola.gd"
func use(c, eff := ""):
	var r := Resolver.new(t); t.add_child(r); await r.run(c, eff if eff != "" else Watch.triggers(c)[0].eff); await w(.6); r.queue_free()
func _ready():
	await w(1); main = get_parent(); await decks(); Lang.use("es"); var ds := Cards.list_decks(); Game.profile["mode"] = "auto"; main.start_solo(ds[0], [{"name": "Rufo", "deck": ds[1]}], 3, 5.0); await w(3); Net.paused = true; t = main.screen; Game.set_me({"kept": Game.me.gid}); shut(); Game.set_table({"active": Game.pid, "on": true}); await turn(5); Net.paused = false
	var foe: String = Game.others.keys()[0]; var bot = (Net.peers.values() if Net.peers is Dictionary else Net.peers).filter(func(b): return b.pid == foe)[0]; bot.busy = true; t._auto_key = Game._turn_key(); Purse.other = true
	var give := func(n: String): var k = Cards.add(await Cards.api("/cards/named?exact=" + n.uri_encode())); var c := {"u": bot._uid(), "s": k.id, "n": k.n, "o": bot.pid, "t": false, "r": 0}; c["r"] = bot.default_row(c); bot.me.zones.bf.append(c); bot._commit(); bot._flush(); await w(.5); return c
	Game.set_table({"phase": 3})
	# desde arriba y desde el cementerio
	var la = await add("Forest", "lib"); Game.move([la.u], "lib", {"index": 0}); la = Game.find(la.u)[2]; ok(not Extra.sees() and Extra.lets(la, "lib") == null, "sin nada, la de arriba no se ve"); var cou = await add("Courser of Kruphix"); await w(.3); ok(Extra.sees() and Extra.lets(la, "lib") != null, "Courser: se ve y se juega la tierra de arriba"); await shot("lb1"); print("  J ", await t.play([la.u])); await w(1); await shot("lb1"); ok(Game.find(la.u)[0] == "bf", "el Bosque de arriba está en %s" % Game.find(la.u)[0]); Game.move([cou.u], "ex")
	shut(); Purse.empty(); var gc = await add("Gravecrawler", "gy"); ok(Extra.lets(gc, "gy") == null, "Gravecrawler sin zombi no"); await add("Diregraf Ghoul"); ok(Extra.lets(gc, "gy") != null, "y con zombi sí"); fund("B", 1); t.play([gc.u]); await w(2); await quiet(); ok(Game.find(gc.u)[0] == "bf", "Gravecrawler vuelve: %s" % Game.find(gc.u)[0])
	shut(); Purse.empty(); var ub = await add("Underworld Breach"); var bo = await add("Lightning Bolt", "gy"); for i in 4: await add("Swamp", "gy")
	print("  WAYS ", Rules.ways(bo, "gy").map(func(x): return [x.k, x.do])); Game.move([ub.u], "ex")
	var sn = await add("Snapcaster Mage"); print("a"); print(Watch.triggers(sn)); print(Resolver.plan(Watch.triggers(sn)[0].eff)); use(sn); await w(.8); await choose("Lightning Bolt"); await w(.6); print("  FBK ", Game.me.get("fbk", []), Rules.ways(bo, "gy").map(func(x): return x.k))
	# niebla, dioses, clases, estación
	shut(); var fog = await add("Fog", "hand"); use(fog, Resolver.spell(fog)); await w(1.5); ok(Game.me.get("fog", "") == Game._turn_key(), "Fog"); ok(bot.me.get("fog", "") == Game._turn_key(), "y al rival también"); Game.me.erase("fog"); bot.me.erase("fog")
	Game.me.zones.bf = Game.me.zones.bf.filter(func(c): return Watch._types(c).contains("Land")); Game._commit(); var th = await add("Heliod, Sun-Crowned"); await w(.2); ok(not Game.is_creature(th), "Heliod no es criatura"); for i in 4: await add("White Knight")
	await w(.2); ok(Game.is_creature(th), "y con devoción sí")
	var cl = await add("Ranger Class"); print("  CLASE ", Resolver.abilities(cl).map(func(x): return [x.cost, x.eff])); use(cl, "@level"); await w(1); ok(int(Game.find(cl.u)[2].get("c", {}).get("nivel", 0)) == 2, "sube a nivel 2"); print("  CLASE ", Resolver.abilities(Game.find(cl.u)[2]).map(func(x): return [x.cost, x.eff]))
	# regenerar y armadura
	var os = await add("Grizzly Bears"); Game.edit([os.u], func(c): c["rg"] = Game._turn_key()); Game.obey({"act": "gy", "u": [os.u]}); ok(Game.find(os.u)[0] == "bf" and Game.find(os.u)[2].t, "se regenera"); var um = await add("Bear Umbra"); Game.attach([um.u], os.u); await w(.2); Game.obey({"act": "gy", "u": [os.u]}); ok(Game.find(os.u)[0] == "bf" and Game.find(um.u)[0] == "gy", "Bear Umbra lo salva"); um = await add("Bear Umbra"); Game.attach([um.u], os.u); await w(.3); print("  PRESTADO ", Watch.triggers(Game.find(os.u)[2]).map(func(q): return q.eff))
	# condiciones
	var ba = await add("Beastmaster Ascension"); await w(.2); ok(Combat.pt(os) == Vector2i(4, 4), "sin contadores %s" % Combat.pt(os)); Game.counter([ba.u], "quest", 7); await w(.2); ok(Combat.pt(os) == Vector2i(9, 9), "Beastmaster %s" % Combat.pt(os)); Game.move([ba.u], "ex")
	var an = await add("Anger", "gy"); ok(not Combat.has(os, "haste"), "Anger sin Montaña"); await add("Mountain"); await w(.2); ok(Combat.has(os, "haste"), "y con Montaña, prisa"); Game.move([an.u], "ex")
	var to = await add("Topiary Stomper"); print("  STOMPER ", Extra.barred(to, "attack"), " tierras ", Game.me.zones.bf.filter(func(c): return Watch._types(c).contains("Land")).size()); var pf = await give.call("Pacifism"); pf["a"] = os.u; bot._commit(); bot._flush(); await w(.5); ok(Extra.barred(Game.find(os.u)[2], "attack") and Extra.barred(Game.find(os.u)[2], "block"), "Pacifism")
	# robar
	shut(); await add("Teferi's Ageless Insight"); var h: int = Game.me.zones.hand.size(); Game.draw_cards(1); ok(Game.me.zones.hand.size() == h + 2, "Teferi: roba 2 (%d)" % (Game.me.zones.hand.size() - h)); var nr = await give.call("Narset, Parter of Veils"); h = Game.me.zones.hand.size(); Game.draw_cards(1); ok(Game.me.zones.hand.size() == h, "Narset: ya no roba"); bot.me.zones.bf.erase(nr); bot._commit(); bot._flush(); await w(.4); Game.me.zones.bf = Game.me.zones.bf.filter(func(c): return not c.n.begins_with("Teferi")); Game._commit()
	# exilio en vez de cementerio
	await give.call("Rest in Peace"); var x1 = await add("Grizzly Bears"); Game.move([x1.u], "gy"); ok(Game.find(x1.u)[0] == "ex", "Rest in Peace: %s" % Game.find(x1.u)[0]); bot.me.zones.bf = []; bot._commit(); bot._flush(); await w(.4)
	# daño doblado
	await add("Twinflame Tyrant"); ok(Extra.boost(Game.pid, foe, 3) == 6, "Twinflame dobla"); await add("Torbran, Thane of Red Fell"); ok(Extra.boost(Game.pid, foe, 3) == 6, "Torbran no suma sin fuente roja"); ok(Extra.boost(Game.pid, foe, 3, bo, false) in [8, 10], "con Rayo sí: %d" % Extra.boost(Game.pid, foe, 3, bo, false))
	# fichas, mazmorra, iniciativa
	shut(); await add("Academy Manufactor"); var n0: int = Game.me.zones.bf.size(); var so = await add("Sol Ring"); use(so, "create a treasure token"); await w(1.5); ok(Game.me.zones.bf.size() == n0 + 4, "Manufactor: %d fichas" % (Game.me.zones.bf.size() - n0 - 1))
	use(so, "take the initiative"); await w(1.5); await shot("lb2"); await quiet(); print("  MAZMORRA ", Game.me.get("dun", {}), Game.me.get("ini", false)); shut()
	# construct, constructo, tipos, ignite
	use(so, "create a construct"); await w(1); await w(.4); print("  CONSTRUCTO ", Combat.pt(Game.me.zones.bf[-1]))
	use(so, "target creature becomes an artifact in addition to its other types until end of turn"); await w(.8); await choose("Diregraf Ghoul"); await choose("White Knight"); await w(.6); ok(Game.me.zones.bf.any(func(c): return str(c.get("aty", "")) == "Artifact" and Watch._types(c).contains("Artifact")), "se vuelve artefacto")
	shut(); var b1 = await give.call("Grizzly Bears"); var gt = await add("Grave Titan"); use(gt, "target creature you control deals damage equal to its power to each other creature and each opponent"); await w(.8); await choose("Grave Titan"); await w(1); ok(bot.find(b1.u)[0] == "gy", "Chandra's Ignition mata al oso: %s" % bot.find(b1.u)[0])
	# el rival revela hasta criatura
	shut(); var pl := Resolver.plan(Resolver.spell(await add("Polymorph", "hand"))); print("  POLYMORPH ", pl.steps.map(func(x): return [x.k, x.m]), pl.rest)
	# cambiar objetivos: Lightning Bolt del rival
	for n in ["Deflecting Swat", "Regrowth", "Cabal Ritual", "Exalted Angel", "Noble Hierarch", "Kiki-Jiki, Mirror Breaker", "Urza's Saga", "Mosswort Bridge", "Seasoned Dungeoneer", "Embercleave", "Dawnsire, Sunstar Dreadnought", "Annihilator"]:
		if n != "Annihilator":
			var k = await add(n, "hand"); print("  ", n, " ", Explain.card(k).filter(func(x): return x[2] != "").map(func(x): return [x[2], x[3].left(60)]))
	await shot("lb3"); print("FIN"); get_tree().quit()
