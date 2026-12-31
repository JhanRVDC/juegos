extends "res://test/ola.gd"
func _ready():
	await w(1); main = get_parent(); await decks(); Lang.use("es"); var ds := Cards.list_decks(); Game.profile["mode"] = "auto"; main.start_solo(ds[0], [{"name": "Rufo", "deck": ds[1]}, {"name": "Lola", "deck": ds[1]}], 3, 6.0); await w(3); t = main.screen; Game.set_me({"kept": Game.me.gid}); shut()
	for i in 10:
		await w(1); shut()
		if Game.table.active == Game.pid: Game.pass_turn()
	print("  TURNO ", Game.table.turn, " LINEAS ", main.rec.lines.size()); var pid := Game.pid; Game.leave_room(); main.home(); await w(1); var l := Replay.list(); ok(l.size() > 0, "se guarda: %s, %d KB" % [l[0] if l.size() > 0 else "", FileAccess.get_file_as_bytes(Replay.folder() + l[0]).size() / 1024]); print("  A"); main.replays(); print("  B"); await w(.6); print("  C"); await shot("rp0"); print("  D")
	print("  E"); main.watch(Replay.folder() + l[0]); await w(1.5); var v = main.screen; print("  TURNOS ", v.marks.map(func(m): return m[1])); await shot("rp1"); v._go(v.ev.size() - 1); await w(1.5); await shot("rp2"); v._turn(-1); var a: int = v.at; v._turn(-1); ok(v.at < a, "va hacia atrás"); v.speed = 8.0; v._play(true); await w(3); ok(v.at > 0, "avanza solo"); v._play(false); v.close(); await w(1); ok(Game.pid == pid and main.kind != "replay", "al salir todo vuelve a su sitio"); print("FIN"); get_tree().quit()
