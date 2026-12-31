extends Node
var main; var t; var n := 0; var bad := {}
func w(s): await get_tree().create_timer(s).timeout
func shot(k):
	await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png(OS.get_environment("MESA_OUT") + "/" + k + ".png")
func _ready():
	await w(1); main = get_parent(); Lang.use("es"); var l := Cards.list_decks(); print("mazos ", l.size())
	var by := func(k): return l.filter(func(d): return d.name.contains(k))[0]
	var riv := [{"name": "Quique", "deck": by.call("omnath")}, {"name": "Greta", "deck": by.call("zuko")}, {"name": "Ciro", "deck": by.call("ratones")}]
	var t0 := Time.get_ticks_msec(); print("empieza ", await main.start_engine(by.call("vampiros"), riv), " ", Time.get_ticks_msec() - t0, " ms"); t = main.screen
	await w(6); await shot("x0"); print("ASK ", t.ask.get("k", ""), " ", t.msg.text); var seen := {}; var turn := -1; var tried := {}
	Game.profile["hsort"] = "color"
	var until := Time.get_ticks_msec() + int(OS.get_environment("XT") if OS.has_environment("XT") else "120") * 1000
	while Time.get_ticks_msec() < until and not t.over:
		await w(.12)
		if int(t.view.get("turn", 0)) != turn:
			turn = int(t.view.turn); tried = {}; print("TURNO ", turn, " ", t.view.players.map(func(p): return [p.name, p.life, p.battlefield.size()])); if turn in [4, 9, 14, 20, 26]: await w(.5); await shot("x%d" % turn)
		if t.ask.is_empty(): continue
		var k: String = t.ask.k; var key: String = k + "|" + (t.msg.text if t.panel == null else "panel")
		if not seen.has(key.left(60)): seen[key.left(60)] = 1; print("  ", k, " ", t.msg.text.left(120), " ", t.btns.get_children().filter(func(b): return not b.is_queued_for_deletion()).map(func(b): return b.text), " puede ", t.can.size()); if n < 40 and k != "GAME_SELECT" or key.contains("bloqu") or key.contains("atac"): n += 1; await w(.3); await shot("q%d" % n)
		if t.ask.is_empty(): continue
		if t.panel != null and is_instance_valid(t.panel):
			var bs: Array = t.panel.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and not b.disabled)
			if bs.size() > 0: bs[0].pressed.emit(); continue
		var hand: Array = t.can.keys().filter(func(u): return (t.view.get("myHand", {}).has(u) or Game.me.zones.cmd.any(func(c): return c.u == u)) and not tried.has(u))
		if k == "GAME_SELECT" and hand.size() > 0: hand.shuffle(); tried[hand[0]] = 1; t._uuid(hand[0]); continue
		if k == "GAME_SELECT" and t.ask.d.get("options", {}).has("possibleAttackers") and t.picked.is_empty() and t.can.size() > 0 and not tried.has("atk"): tried["atk"] = 1; t._text("special"); continue
		if k == "GAME_TARGET" and t.can.size() > 0: t._uuid(t.can.keys()[randi() % t.can.size()]); continue
		var b: Array = t.btns.get_children().filter(func(x): return not x.is_queued_for_deletion())
		if b.size() > 0: b[0].pressed.emit()
	await w(1); var hh: Array = Game.me.zones.hand.map(func(c): return c.n); print("MANO ", hh)
	if hh.size() > 2: t._hand_to(Game.me.zones.hand[0].u, Game.me.zones.hand[2].u); await w(.4); print("MANO ", Game.me.zones.hand.map(func(c): return c.n))
	if Game.me.zones.bf.size() > 0: t.boards[Game.pid].drop_at(Vector2(700, 60), {"uids": [Game.me.zones.bf[0].u], "zone": "bf"}); await w(.6); print("PIN ", t.pins)
	t._note("prueba"); await shot("xfin2"); main.rec.save(); print("REPS ", Replay.list().slice(0, 2), " ", main.rec.lines.size()); print("MANA ", t.view.players.map(func(p): return p.get("manaPool")))
	await shot("xfin"); print("FINAL ask ", t.ask.get("k", ""), " avisos ", t.nudges, " prioridad ", t.view.get("priorityPlayerName"), " paso ", t.step, " panel ", t.panel); print("LOG ", t.last_logs.slice(-25)); print("sin foto ", t.wanted.keys().filter(func(q): return not t.ids.has(q)).slice(0, 20)); t.leave.emit(); await w(2.5); main.watch(Replay.folder() + Replay.list()[0]); await w(3); var rv = main.screen; print("MARCAS ", rv.marks.size(), " ", rv.ev.size()); rv.slider.value = rv.slider.max_value * .8; await w(2); await shot("xrep"); print("FIN"); get_tree().quit()
