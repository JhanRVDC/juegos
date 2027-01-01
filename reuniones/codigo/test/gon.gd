extends "res://test/guar.gd"
func say(a): print(Time.get_ticks_msec() / 1000, " ", who, " ", a)
var who := ""
func table(sec):
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < sec * 1000:
		if main.kind == "xtable" and main.screen.view.has("turn") and (main.screen.view.players[0].libraryCount < 99 or not main.screen.ask.is_empty()): return main.screen
		await w(.2)
	return null
func _ready():
	await w(1); main = get_parent(); Lang.use("es"); who = OS.get_environment("WHO"); var host := who == "ana"; Game.profile.name = who; Game.pid = "p" + who; Game.profile.pid = Game.pid
	for s in Saves.list(): Saves.drop(s.id)
	RenderingServer.render_loop_enabled = false
	var l := Cards.list_decks(); var by := func(k): return l.filter(func(d): return d.name.contains(k))[0]
	Game.join_room("BQTSPERC"); if host: Game.table.host = Game.pid; Game.table.v = 5
	main.lobby(); Game.set_deck(by.call("vampiros" if host else "zuko")); Game.set_me({"mode": "auto", "ready": true, "name": who})
	while Game.others.size() < 1: await w(.3)
	await w(1.5); if host: main.host_engine()
	var t = await table(40); say("dentro %s" % (t != null)); await play(t, 5, 30)
	if host: say("GUARDA %s" % [st(t)]); t.save_game()
	while main.kind == "xtable": await w(.2)
	await w(2.5); say("fuera: %s, guardadas %d" % [main.kind, Saves.list().size()])
	if host: main.resume = Saves.list()[0]; RenderingServer.render_loop_enabled = true; main.lobby(); await w(1); await shot("g4"); RenderingServer.render_loop_enabled = false; main.load_game(main.resume)
	t = await table(40); say("CARGADA %s" % [st(t) if t else "no"]); await play(t, 8, 25); say("sigue turno %s" % t.view.turn)
	if host: t.save_game()
	while main.kind == "xtable": await w(.2)
	if not host: Game.leave_room(); main.home(); say("se va"); await w(26); Game.join_room("BQTSPERC"); main.lobby(); say("vuelve")
	else: await w(6); main.load_game(Saves.list()[0]); 
	t = await table(45); say("CON SITIO %s" % [st(t) if t else "no"]); await play(t, 30, 22 if host else 10); say("ACABA turno %s avisos %d sitios %s" % [t.view.turn, t.nudges, main.hub.sitters.size() if main.hub else "-"]); say("LOG %s" % [t.last_logs.slice(-5)]); await w(1); print("FIN"); get_tree().quit()
