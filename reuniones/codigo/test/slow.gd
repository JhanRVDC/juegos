extends "res://test/purse.gd"
func hand(n): return await add(n, "hand")
func is_t(c) -> bool: return Game.find(c.u)[2].t
func _ready():
	await w(1); main = get_parent(); await decks(); var ds := Cards.list_decks(); Game.profile["mode"] = "ayudas"; main.start_solo(ds[0], [{"name": "Rufo", "deck": ds[1]}], 3, 5.0); await w(3); Net.paused = true; t = main.screen
	Game.set_table({"active": Game.pid, "on": true}); await turn(5); var c
	c = await hand("Simic Guildgate"); t.play([c.u]); ok(is_t(c), "Simic Guildgate entra girada"); ok(pool().is_empty(), "y no da maná")
	c = await hand("Rejuvenating Springs"); t.play([c.u]); ok(is_t(c), "tierra de dos rivales: con uno, girada")
	c = await hand("Botanical Sanctum"); t.play([c.u]); ok(not is_t(c), "rápida con dos tierras: enderezada")
	c = await hand("Botanical Sanctum"); t.play([c.u]); ok(is_t(c), "rápida con tres: girada")
	c = await hand("Hinterland Harbor"); t.play([c.u]); ok(is_t(c), "Hinterland sin bosque ni isla: girada"); await add("Forest"); c = await hand("Hinterland Harbor"); t.play([c.u]); ok(not is_t(c), "con bosque: enderezada")
	c = await hand("Dreamroot Cascade"); t.play([c.u]); ok(not is_t(c), "lenta con más de dos: enderezada")
	c = await hand("Breeding Pool"); var life := int(Game.me.life); t.play([c.u]); await w(.3); await shot("sl1"); await press("Pay 2"); await press("Pagar 2"); ok(int(Game.me.life) == life - 2 and not is_t(c), "shock pagando 2")
	c = await hand("Breeding Pool"); t.play([c.u]); await w(.3); await press("Let it"); await press("Que entre"); ok(is_t(c), "shock sin pagar: girada")
	c = await hand("Grizzly Bears"); t.play([c.u]); ok(not is_t(c), "una criatura normal, enderezada")
	var foe = Net.peers.values()[0]; var au = await add("Authority of the Consuls"); Game.me.zones.bf.erase(au); foe.me.zones.bf.append(au); foe._commit(); await w(.6); c = await hand("Grizzly Bears"); t.play([c.u]); ok(is_t(c), "con Authority of the Consuls rival: girada"); foe.me.zones.bf.erase(au); foe._commit(); await w(.6)
	var cu = await hand("Cultivate"); var isl = await add("Island", "lib"); t.play([cu.u]); Game.move([isl.u], "bf", {"put": true}); ok(is_t(isl), "Cultivate a mano: la tierra entra girada")
	var ev = await add("Evolving Wilds"); isl = await add("Island", "lib"); t.use_ability(ev, Resolver.abilities(ev)[0]); await w(1); Game.move([isl.u], "bf", {"put": true}); ok(is_t(isl), "Evolving Wilds con clic derecho: girada"); t.browser.root.queue_free(); await w(.5)
	var fe = await add("Misty Rainforest"); isl = await add("Island", "lib"); t.use_ability(fe, Resolver.abilities(fe)[0]); await w(1); Game.move([isl.u], "bf", {"put": true}); ok(not is_t(isl), "Misty Rainforest: enderezada"); t.browser.root.queue_free(); await w(.5)
	Game.undo(); Game.set_mode("manual"); c = await hand("Simic Guildgate"); t.play([c.u]); ok(not is_t(c), "en manual no se toca"); Game.profile["mode"] = "ayudas"; print("FIN"); get_tree().quit()
