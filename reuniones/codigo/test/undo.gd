extends "res://test/guar.gd"
func _ready():
	await w(1); main = get_parent(); Lang.use("es"); var l := Cards.list_decks(); var by := func(k): return l.filter(func(d): return d.name.contains(k))[0]
	await main.start_engine(by.call("vampiros"), [{"name": "Ciro", "deck": by.call("ratones")}]); var t = main.screen; RenderingServer.render_loop_enabled = false
	await play(t, 6, 40)
	var mine := func(): return t.ask.get("k", "") == "GAME_SELECT" and t.view.activePlayerId == Game.pid and t.step == "PRECOMBAT_MAIN" and t.view.stack.is_empty()
	for i in 200:
		if mine.call(): break
		if t.ask.get("k", "") == "GAME_SELECT": t._yes(false)
		elif t.ask.get("k", "") == "GAME_TARGET" and t.can.size() > 0: t._uuid(t.can.keys()[0])
		await w(.2)
	await w(1); print("INICIO ", st(t)); var n := 0
	for k in 2:
		var h: Array = t.can.keys().filter(func(u): return t.view.myHand.has(u)); if h.is_empty(): break
		n += 1; print("JUEGA ", t.view.myHand[h[0]].name); t._uuid(h[0]); await w(.5)
		for i in 60:
			if mine.call(): break
			if t.panel != null and is_instance_valid(t.panel):
				var bs: Array = t.panel.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and not b.disabled); if bs.size() > 0: bs[0].pressed.emit()
			elif t.ask.get("k", "") == "GAME_TARGET" and t.can.size() > 0: t._uuid(t.can.keys()[0])
			elif t.ask.get("k", "") == "GAME_PLAY_MANA" and t.can.size() > 0: t._uuid(t.can.keys()[0])
			elif t.ask.size() > 0 and t.btns.get_child_count() > 0: t.btns.get_child(0).pressed.emit()
			await w(.2)
		await w(.6); print("  QUEDA ", st(t))
	for i in n: await t.go_back(); await w(1.2); print("ATRAS ", st(t), " puede ", t.can.size())
	await t.go_back(); await w(.5); RenderingServer.render_loop_enabled = true; await w(.5); await shot("u1"); RenderingServer.render_loop_enabled = false
	for b in t.find_children("*", "Button", true, false): if b.text == "Al principio del turno anterior": b.pressed.emit(); break
	await w(4); print("TURNO ", st(t), " ask ", t.ask.get("k", "")); await play(t, 9, 20); print("SIGUE ", st(t)[0], " avisos ", t.nudges, t.last_logs.slice(-4)); Saves.drop(t.m.table_id); print("FIN"); get_tree().quit()
