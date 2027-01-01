extends "res://test/guar.gd"
func _ready():
	await w(1); main = get_parent(); Lang.use("es"); var l := Cards.list_decks(); var by := func(k): return l.filter(func(d): return d.name.contains(k))[0]
	await main.start_engine(by.call("vampiros"), [{"name": "Ciro", "deck": by.call("ratones")}, {"name": "Quique", "deck": by.call("omnath")}, {"name": "Greta", "deck": by.call("zuko")}]); var t = main.screen; RenderingServer.render_loop_enabled = false
	await play(t, 6, 30); var k := 0
	for nm in ["Prueba", "Ciro", "Greta"]: if not t.wounds.has(nm): t.wounds[nm] = {}
	var i := 0
	for c in t.chiefs.values():
		i += 1
		if Game.pname(c.own) != "Prueba": t.wounds["Prueba"][c.u] = [0, 7, 18, 0, 3][i % 5]
		else: t.wounds["Ciro"][c.u] = 12
	t._see(t.view); RenderingServer.render_loop_enabled = true; await w(3); await shot("r1")
	var ids_: Array = t.view.players.filter(func(p): return p.playerId != Game.pid).map(func(p): return p.playerId); t._question("GAME_TARGET", {"message": "Select a player, planeswalker, or battle to attack", "targets": ids_, "flag": true, "options": {}}); await w(.4)
	print("ARRIBA ", t.seats().map(func(p): return [Game.pname(p), int(t.boards[p].position.x)]), " BOTONES ", t.btns.get_children().filter(func(b): return not b.is_queued_for_deletion()).map(func(b): return b.text)); await shot("r2"); Saves.drop(t.m.table_id); print("FIN"); get_tree().quit()
