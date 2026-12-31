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
	Game.set_table({"phase": 3}); await w(.8); t._auto_key = Game._turn_key(); var bv = t.boards[Game.pid]; var at := Vector2(500, 150)
	var sw = await add("Swamp"); var dr = await add("Dark Ritual", "hand"); bv.drop_at(at, {"uids": [dr.u], "zone": "hand"}); await w(2.5); ok(int(Purse.pool().get("B", 0)) == 3 and Game.find(dr.u)[0] == "gy" and Game.find(sw.u)[2].t, "Dark Ritual arrastrada: %s, en %s" % [Purse.pool(), Game.find(dr.u)[0]])
	clear.call(); Purse.empty(); Game._commit(); var be = await add("Grizzly Bears"); fund("G", 1); var ra = await add("Rancor", "hand"); t._onto = be.u; await bv.drop_at(at, {"uids": [ra.u], "zone": "hand"}); await w(1.5); ok(str(Game.find(ra.u)[2].get("a", "")) == be.u, "Rancor soltada sobre los osos: %s" % Game.find(ra.u)[2].get("a", ""))
	fund("G", 2); var b2 = await add("Grizzly Bears", "hand"); await bv.drop_at(at, {"uids": [b2.u], "zone": "hand"}); await w(1.5); ok(Game.find(b2.u)[0] == "bf" and Game.me.get("stack", []).is_empty(), "criatura arrastrada: %s" % Game.find(b2.u)[0])
	var fo = await add("Forest", "hand"); await bv.drop_at(at, {"uids": [fo.u], "zone": "hand"}); await w(1); ok(Game.find(fo.u)[0] == "bf" and Game.find(fo.u)[2].r == 2, "tierra arrastrada")
	var bo = await add("Lightning Bolt", "hand"); fund("R", 1); bv.drop_at(at, {"uids": [bo.u], "zone": "hand"}); await w(1.5); await press("Rufo"); await w(1.5); ok(int(bot.me.life) == 37 and Game.find(bo.u)[0] == "gy", "Rayo arrastrado: %d" % int(bot.me.life))
	for n in ["Lightning Bolt", "Forest", "Craterhoof Behemoth", "Grizzly Bears", "Rancor", "Plains", "Sol Ring", "Swords to Plowshares", "Damnation"]: await add(n, "hand")
	await w(.5); var nm := func(): return Game.me.zones.hand.map(func(c): return c.n)
	print("  ANTES ", nm.call()); t.sort_btn.pressed.emit(); await w(.8); print("  COSTE ", nm.call()); await shot("mano"); var hh: Array = nm.call(); ok(hh.find("Forest") < hh.find("Rancor") and hh.find("Rancor") < hh.find("Grizzly Bears") and hh[-1] == "Craterhoof Behemoth", "ordena por coste")
	Game.profile["hsort"] = "type"; t._sort_hand(); print("  TIPO ", nm.call()); Game.profile["hsort"] = "color"; t._sort_hand(); print("  COLOR ", nm.call())
	Game.profile["hsort"] = "cost"; Game.profile["hauto"] = true; await add("Island", "hand"); await w(.5); hh = nm.call(); print("  SOLA ", hh); ok(hh.find("Island") < 6, "se ordena sola al llegar una carta"); t._sort_menu(); await w(.5); await shot("mano2")
	Game.profile.erase("hsort"); Game.profile.erase("hauto"); Game.save_profile()
	clear.call(); var so = await add("Sorin, Vengeful Bloodlord"); await w(.5); Game.counter([so.u], "lealtad", 4 - int(Game.find(so.u)[2].get("c", {}).get("lealtad", 0))); var l0 := int(bot.me.life); var m0 := int(Game.me.life)
	Game.counter([so.u], "lealtad", 2); use(Game.find(so.u)[2], "~ deals 1 damage to target player or planeswalker."); await w(1); await shot("sorin"); await press("Rufo"); await w(1.2); ok(int(bot.me.life) == l0 - 1 and int(Game.me.life) == m0 + 1 and int(Game.find(so.u)[2].c.lealtad) == 6, "Sorin +2: rival %d>%d, yo %d>%d, lealtad %s" % [l0, int(bot.me.life), m0, int(Game.me.life), Game.find(so.u)[2].c])
	var b3 = await add("Lightning Bolt", "hand"); fund("R", 1); t.play([b3.u]); await w(1.2); await press("A una criatura o planeswalker..."); await w(.8); await choose("Sorin, Vengeful Bloodlord"); await w(1.2); ok(int(Game.find(so.u)[2].c.lealtad) == 3, "Rayo a Sorin le quita 3: %s" % Game.find(so.u)[2].c)
	var ch = Game.me.zones.cmd[0]; var cu: String = ch.u; Game.move([cu], "bf", {"cast": true}); await w(1); Game.move([cu], "gy", {"sac": true}); await w(1); await shot("chief"); await press("Siempre a la zona de mando"); await w(.8); ok(Game.find(cu)[0] == "cmd", "comandante sacrificado: %s, veces %s" % [Game.find(cu)[0], Game.me.get("cc", {})])
	Game.move([cu], "bf", {"cast": true}); await w(1); Game.move([cu], "ex"); await w(1.2); ok(Game.find(cu)[0] == "cmd", "exiliado, va solo: %s" % Game.find(cu)[0])
	Game.move([cu], "bf", {"cast": true}); await w(1); Game.move([cu], "ex"); Game.move([cu], "bf", {"put": true}); await w(1.2); ok(Game.find(cu)[0] == "bf", "parpadeo: se queda en %s" % Game.find(cu)[0])
	var bc: Dictionary = bot.me.zones.cmd[0]; bot.move([bc.u], "bf", {"cast": true}); await w(.5); bot.move([bc.u], "gy"); await w(.5); ok(bot.me.zones.cmd.any(func(c): return c.u == bc.u), "el de la IA vuelve a su zona")
	Game.counter([so.u], "lealtad", -9); await w(1); ok(Game.find(so.u)[0] == "gy", "Sorin sin lealtad: %s" % Game.find(so.u)[0])
	print("FIN"); get_tree().quit()
