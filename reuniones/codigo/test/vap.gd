extends "res://test/ola.gd"
func use(c, eff := ""):
	var r := Resolver.new(t); t.add_child(r); await r.run(c, eff if eff != "" else Watch.triggers(c)[0].eff); await w(.6); r.queue_free()
func hitcard(n):
	for v in t.find_children("*", "", true, false):
		if v is CardView and v.is_visible_in_tree() and str(v.data.get("n", "")).begins_with(n) and v.get_parent() != t.hand_box and v.zone != "bf" and v.zone != "hand":
			print("  VISTA ", v.zone); var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = true; e.position = Vector2(20, 20); v.gui_input.emit(e); v._gui_input(e) if v.has_method("_gui_input") else null; e = e.duplicate(); e.pressed = false; v._gui_input(e) if v.has_method("_gui_input") else null; break
func choose(name: String):
	# pulsa en el panel la carta con ese nombre
	for d in t.get_children():
		if d is ColorRect and not d.is_queued_for_deletion():
			for v in d.find_children("*", "Control", true, false): if v is CardView and v.data.get("n", "") == name and v.get_parent() is Button: v.get_parent().pressed.emit(); await w(.25); return true
	print("   (no sale ", name, ")"); return false
func _ready():
	await w(1); main = get_parent(); await decks(); Lang.use("es"); var ds := Cards.list_decks(); Game.profile["mode"] = "auto"; main.start_solo(ds[0], [{"name": "Rufo", "deck": ds[1]}], 3, 5.0); await w(3); Net.paused = true; t = main.screen; Game.set_me({"kept": Game.me.gid}); shut(); Game.set_table({"active": Game.pid, "on": true}); await turn(5); Net.paused = false
	var foe: String = Game.others.keys()[0]; var bot = (Net.peers.values() if Net.peers is Dictionary else Net.peers).filter(func(b): return b.pid == foe)[0]; bot.busy = true; t._auto_key = Game._turn_key(); Purse.other = true
	var give := func(n: String): var k = Cards.add(await Cards.api("/cards/named?exact=" + n.uri_encode())); var c := {"u": bot._uid(), "s": k.id, "n": k.n, "o": bot.pid, "t": false, "r": 0}; c["r"] = bot.default_row(c); bot.me.zones.bf.append(c); bot._commit(); bot._flush(); await w(.5); return c
	Game.set_table({"phase": 3})
	Game.me.zones.bf.clear(); var clear := func(): Game.me.zones.bf.clear(); Watch.pend.clear(); shut(); Purse.empty(); Game._commit()
	Game.set_table({"phase": 3}); await w(.8); t._auto_key = Game._turn_key(); var vamps := func(): return Game.me.zones.bf.filter(func(c): return c.get("k", false) and Watch._types(c).contains("Vampire")).size()
	var cl = await add("Clavileño, First of the Blessed"); var dm = await add("Martyr of Dusk"); var m2 = await add("Legion Lieutenant"); Game.edit([dm.u], func(c): c["atp"] = "Demon"); await w(.5)
	t.strike([dm.u], foe); await w(1.5); ok(is_instance_valid(t._more_box) and Watch.pend.is_empty(), "espera a más atacantes"); await shot("va0"); t.strike([m2.u], foe); await w(.6); Game.set_phase(5); await w(1.5); await choose("Legion Lieutenant"); await w(4)
	ok(str(Game.find(m2.u)[2].get("atp", "")).contains("Demon") and Game.find(m2.u)[2].has("gq") and not Game.find(cl.u)[2].has("gq"), "Clavileño marca al segundo atacante: %s" % Game.find(m2.u)[2]); ok(int(Game.table.phase) == 5, "y luego sigue a la fase %s" % Game.table.phase)
	clear.call(); await turn(6); Game.set_table({"phase": 3}); await w(.8); t._auto_key = Game._turn_key(); cl = await add("Clavileño, First of the Blessed"); dm = await add("Martyr of Dusk"); Game.edit([dm.u], func(c): c["atp"] = "Demon"); await w(.4); t.strike([dm.u], foe); await w(1); Watch.declared(); await w(2); ok(not Game.find(cl.u)[2].has("gq"), "sin objetivo no se lo pone a sí mismo")
	clear.call(); await turn(8); Game.set_table({"phase": 3}); await w(.8); t._auto_key = Game._turn_key()
	var cc = await add("Charismatic Conqueror"); await w(.5)
	var enter := func(n):
		var k = Cards.add(await Cards.api("/cards/named?exact=" + n.uri_encode())); var c := {"u": bot._uid(), "s": k.id, "n": k.n, "o": bot.pid, "t": false}; bot.me.zones.hand.append(c); bot.move([c.u], "bf", {"cast": true}); return c.u
	print("  BOT ve ", bot.others[Game.pid].zones.bf.map(func(c): return [c.n, Combat.pt(c).x]), " vida ", bot.me.life); var b1 = await enter.call("Grizzly Bears"); await w(4); print("  LOG ", Game.log_lines.slice(-6).map(func(l): return l.x), " ", Game.me.zones.bf.map(func(c): return c.n)); ok(bot.find(b1)[2].t and vamps.call() == 0, "sin amenaza el rival gira los osos: girada %s, vampiros %d" % [bot.find(b1)[2].t, vamps.call()])
	for n in ["Craterhoof Behemoth", "Ghalta, Primal Hunger"]: await add(n)
	await w(.5); var b2 = await enter.call("Grizzly Bears"); await w(4); ok(not bot.find(b2)[2].t and vamps.call() == 1, "amenazado no la gira y sale vampiro: girada %s, vampiros %d" % [bot.find(b2)[2].t, vamps.call()])
	var b3 = await enter.call("Sol Ring"); await w(4); ok(vamps.call() == 2, "artefacto sin girar: %d" % vamps.call()); await enter.call("Forest"); await w(3); ok(vamps.call() == 2, "una tierra no lo hace saltar: %d" % vamps.call()); await shot("va1")
	var pv = await add("Patron of the Vein"); await w(.5); Game.tell(foe, {"act": "gy", "u": [b1]}); await w(3); ok(bot.me.zones.ex.any(func(c): return c.u == b1) and int(Game.find(pv.u)[2].get("c", {}).get("+1/+1", 0)) == 1, "Patron exilia la muerta y pone contadores: %s" % Game.find(pv.u)[2].get("c", {}))
	var ow = await add("Olivia's Wrath", "hand"); var mb = await add("Grizzly Bears"); Purse.empty(); fund("B", 5); t.play([ow.u]); await w(3.5); ok(Game.find(mb.u)[0] == "gy" and bot.find(b2)[0] in ["gy", "ex"] and Game.find(cc.u)[0] == "bf", "Olivia's Wrath: osos %s, los suyos %s, vampiro %s" % [Game.find(mb.u)[0], bot.find(b2)[0], Game.find(cc.u)[0]])
	clear.call(); var cr = await add("Crossway Troublemakers"); var v2 = await add("Martyr of Dusk"); Game.edit([v2.u], func(c): c["atk"] = foe); await w(.4); ok(Combat.has(Game.find(v2.u)[2], "lifelink") and Combat.has(Game.find(v2.u)[2], "deathtouch") and not Combat.has(Game.find(cr.u)[2], "lifelink"), "Crossway solo a los que atacan")
	clear.call(); var am = await add("Amalia Benavides Aguirre"); var ot = await add("Grizzly Bears"); Game.obey({"act": "life", "n": 1}); await w(2.5); for x in ["Dejarla arriba", "Al cementerio"]: await press(x)
	await w(1); ok(Game.find(ot.u)[0] == "bf", "Amalia sin 20 de fuerza no destruye"); Game.counter([am.u], "+1/+1", 20 - Combat.pt(Game.find(am.u)[2]).x); print("  fuerza ", Combat.pt(Game.find(am.u)[2])); use(Game.find(am.u)[2], "destroy all other creatures if its power is exactly 20."); await w(1.5); ok(Game.find(ot.u)[0] == "gy", "Amalia con 20 destruye las demás: %s" % Game.find(ot.u)[0])
	clear.call(); var so = await add("Sorin, Vengeful Bloodlord"); var dg = await add("Grizzly Bears", "gy"); await w(.5); print("  acts ", Resolver.abilities(Game.find(so.u)[2])); await add("Craterhoof Behemoth", "gy"); Resolver.spent_x = [so.u, 2]; var sr := Resolver.new(t); t.add_child(sr); sr.run(Game.find(so.u)[2], "return target creature card with mana value x from your graveyard to the battlefield. that creature is a vampire in addition to its other types."); await w(1); await shot("va2"); print("  BOTONES ", boxes()); ok(not await choose("Craterhoof Behemoth"), "la de coste 8 no sale con X=2"); await choose("Grizzly Bears"); await w(2); print("  osos ", Game.find(dg.u)); ok(Game.me.zones.bf.any(func(c): return c.n == "Grizzly Bears" and Watch._types(c).contains("Vampire")), "Sorin -X devuelve los osos como vampiro")
	clear.call(); var kd = await add("Kindred Dominance", "hand"); var ka = await add("Martyr of Dusk"); var kb = await add("Grizzly Bears"); Purse.empty(); fund("B", 7); t.play([kd.u]); await w(2); await shot("va3"); await press("Vampire"); await press("Vampiro"); await w(2); ok(Game.find(kb.u)[0] == "gy" and Game.find(ka.u)[0] == "bf", "Kindred Dominance: osos %s, vampiro %s" % [Game.find(kb.u)[0], Game.find(ka.u)[0]])
	clear.call(); var ti = await add("Smothering Tithe"); await w(.5); bot.draw_cards(1); await w(5); print("  TITHE2 ", Game.me.zones.bf.map(func(c): return c.n), " ", Game.log_lines.slice(-3).map(func(l): return l.x)); await shot("va4")
	print("FIN"); get_tree().quit()
