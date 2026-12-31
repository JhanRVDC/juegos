extends "res://test/trio.gd"
func shot(k):
	await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png(OS.get_environment("MESA_OUT") + "/" + k + ".png")
var tried := {}; var seen := {}
func paso(t) -> void:
	if t.ask.is_empty(): return
	var k: String = t.ask.k
	if not seen.has(t.msg.text.left(50)): seen[t.msg.text.left(50)] = 1; print("  ", k, " ", t.msg.text.left(110))
	if t.panel != null and is_instance_valid(t.panel):
		var bs: Array = t.panel.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and not b.disabled)
		if bs.size() > 0: bs[0].pressed.emit(); return
	var hand: Array = t.can.keys().filter(func(u): return (t.view.get("myHand", {}).has(u) or Game.me.zones.cmd.any(func(c): return c.u == u)) and not tried.has(u)); hand.shuffle()
	if k == "GAME_SELECT" and hand.size() > 0: tried[hand[0]] = 1; t._uuid(hand[0]); return
	if k == "GAME_SELECT" and t.ask.d.get("options", {}).has("possibleAttackers") and t.picked.is_empty() and t.can.size() > 0 and not tried.has("atk"): tried["atk"] = 1; t._text("special"); return
	if k == "GAME_TARGET" and t.can.size() > 0: t._uuid(t.can.keys().pick_random()); return
	var b: Array = t.btns.get_children()
	if b.size() > 0: b[0].pressed.emit()
func _ready():
	await w(1); var main = get_parent(); Lang.use("es"); var who := OS.get_environment("WHO"); Game.profile.name = who; var host := who == "ana"; Game.pid = "p" + who; Game.profile.pid = Game.pid
	var l := Cards.list_decks(); var by := func(k): return l.filter(func(d): return d.name.contains(k))[0]
	Game.join_room("BQTSPERC"); if host: Game.table.host = Game.pid; Game.table.v = 5
	main.lobby(); Game.set_deck(by.call("vampiros" if host else "zuko")); Game.set_me({"mode": "auto", "ready": true, "name": who})
	if not OS.has_environment("VUELVE"): ok(await until(func(): return Game.others.size() >= 1), "ve al otro")
	if true: pass
	if host: await w(1); Game.add_bot({"name": "Rufo", "deck": by.call("ratones")}, 3)
	if not OS.has_environment("VUELVE"): await until(func(): return Game.others.size() == 2)
	await w(1); await shot("red0_" + who); var t0 := Time.get_ticks_msec()
	if host: main.host_engine()
	while main.kind != "xtable" and Time.get_ticks_msec() - t0 < 100000: await w(.3)
	var t = main.screen; ok(main.kind == "xtable", "entra en la mesa en %d s" % ((Time.get_ticks_msec() - t0) / 1000)); if main.kind != "xtable": print(main.find_children("*", "Label", true, false).slice(-4).map(func(x): return x.text)); get_tree().quit(); return
	var turn := -1; var until_ := Time.get_ticks_msec() + int(OS.get_environment("XT")) * 1000; RenderingServer.render_loop_enabled = false
	await until(func(): return t.view.has("turn"))
	if not host:
		await w(8); t.by_hand.teach({"o": {"op": "ficha", "inventada": true, "nombre": "Gato", "p": 9, "t": 9, "tipos": ["Creature"], "subtipos": ["Cat"], "colores": ["R"], "cuales": ["haste"]}, "art": ["", false], "n": "Gató"}); t.by_hand.order({"op": "ficha", "inventada": true, "nombre": "Gato", "p": 9, "t": 9, "tipos": ["Creature"], "subtipos": ["Cat"], "colores": ["R"], "cuales": ["haste"], "n": 2})
		t.by_hand.order({"op": "vida", "quien": t.view.players.filter(func(p): return p.name == "ana")[0].playerId, "n": -11})
	while Time.get_ticks_msec() < until_ and not t.over:
		await w(.15)
		if int(t.view.get("turn", 0)) != turn: turn = int(t.view.turn); tried = {}; print("TURNO ", turn, " ", t.view.players.map(func(p): return [p.name, p.life, p.battlefield.size()]), " avisos ", t.nudges)
		paso(t)
	RenderingServer.render_loop_enabled = true; await w(1); await shot("red1_" + who); print("OIDO hace ", Time.get_ticks_msec() - t.heard, " up ", t.m.up, " over ", t.over, " ws ", t.m.ws.get_ready_state() if t.m.ws else -1, " logs ", t.last_logs.slice(-6), " botones ", t.btns.get_children().map(func(b): return b.text), " panel ", t.panel, " picked ", t.picked, " espera ", t.m.waits.keys()); print("GATOS ", Game.players().map(func(p): return [Game.pname(p), Game.state(p).life, Game.state(p).zones.bf.filter(func(c): return c.n.begins_with("Gat")).map(func(c): return c.n)]), t.last_logs.filter(func(x): return x.begins_with("A mano"))); print("AL FINAL ask ", t.ask.get("k", ""), " avisos ", t.nudges, " prioridad ", t.view.get("priorityPlayerName"), " paso ", t.step, " msg ", t.msg.text); print("COLORES ", Game.players().map(func(p): return Game.state(p).ci), " cable ", [t.m.cable.n, t.m.cable.expect, t.m.cable.sent.size()] if t.m.cable else ""); if host: await w(4)
	print("FIN"); get_tree().quit()
