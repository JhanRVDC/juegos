extends Node
var main
func w(s): await get_tree().create_timer(s).timeout
func shot(k): await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png(OS.get_environment("MESA_OUT") + "/" + k + ".png")
func st(t): return [t.view.turn, t.head.text, t.view.players.map(func(p): return [p.name, p.life, p.handCount, p.libraryCount, p.battlefield.size()]), t.view.get("myHand", {}).values().map(func(c): return c.name)]
func play(t, turn, sec):
	var t0 := Time.get_ticks_msec(); var tried := {}
	while Time.get_ticks_msec() - t0 < sec * 1000 and int(t.view.get("turn", 0)) < turn and not t.over:
		await w(.15)
		if t.ask.is_empty(): continue
		if t.panel != null and is_instance_valid(t.panel):
			var bs: Array = t.panel.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and not b.disabled)
			if bs.size() > 0: bs[0].pressed.emit(); continue
		if t.ask.k == "GAME_TARGET" and t.can.size() > 0: t._uuid(t.can.keys()[0]); continue
		var h: Array = t.can.keys().filter(func(u): return t.view.get("myHand", {}).has(u) and not tried.has(u))
		if t.ask.k == "GAME_SELECT" and h.size() > 0: tried[h[0]] = 1; t._uuid(h[0]); continue
		var b: Array = t.btns.get_children().filter(func(x): return not x.is_queued_for_deletion()); if b.size() > 0: b[0].pressed.emit()
func _ready():
	await w(1); main = get_parent(); Lang.use("es"); for s in Saves.list(): Saves.drop(s.id)
	var l := Cards.list_decks(); var by := func(k): return l.filter(func(d): return d.name.contains(k))[0]
	await main.start_engine(by.call("vampiros"), [{"name": "Quique", "deck": by.call("omnath")}, {"name": "Ciro", "deck": by.call("ratones")}]); var t = main.screen
	RenderingServer.render_loop_enabled = false; await play(t, 7, 40); var was = st(t); print("RONDAS ", t.rounds, " SITIOS ", t.view.players.filter(func(p): return p.playerId != Game.pid).map(func(p): return [p.name, int(t.boards[p.playerId].position.x)])); print("ANTES ", was); print("LISTA ", Saves.list().map(func(s): return [s.turn, s.get("kept", false), s.who]))
	t.save_game(); await w(3); print("PANTALLA ", main.kind, " ", Saves.list().map(func(s): return [s.turn, s.get("kept", false)])); main.home(); RenderingServer.render_loop_enabled = true; await w(1); await shot("g1"); main.saves_dialog(); await w(.5); await shot("g2")
	await main.load_game(Saves.list()[0]); t = main.screen; 
	for i in 40:
		if t.view.has("turn") and t.view.turn > 1: break
		await w(.25)
	await w(1); print("DESPUES ", st(t)); await shot("g3"); RenderingServer.render_loop_enabled = false; await play(t, 10, 20); print("LOGS ", Array(t.log_box.get_parsed_text().split("\n")).filter(func(x): return x.contains("Turno") or x.contains("Sigue"))); print("SIGUE ", st(t).slice(0, 2), t.rounds, " avisos ", t.nudges, " LISTA ", Saves.list().map(func(s): return [s.turn, s.get("kept", false)])); t.over = false; Saves.drop(t.m.table_id); t.leave.emit(); await w(1.5); print("FIN ", Saves.list().size()); get_tree().quit()
