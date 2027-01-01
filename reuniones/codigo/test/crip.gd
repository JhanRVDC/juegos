extends "res://test/guar.gd"
func _ready():
	await w(1); main = get_parent(); Lang.use("es"); var l := Cards.list_decks(); var by := func(k): return l.filter(func(d): return d.name.contains(k))[0]
	await main.start_engine(by.call("vampiros"), [{"name": "Ciro", "deck": by.call("ratones")}]); var t = main.screen; RenderingServer.render_loop_enabled = false
	for i in 200:
		if t.ask.get("k", "") == "GAME_SELECT" and t.view.activePlayerId == Game.pid and t.step == "PRECOMBAT_MAIN" and t.view.stack.is_empty(): break
		if t.ask.get("k", "") == "GAME_TARGET" and t.can.size() > 0: t._uuid(t.can.keys()[0])
		elif not t.ask.is_empty(): t._yes(false)
		await w(.2)
	t.m.tell("cheatShow", [t.m.game, "", Game.pid]); await w(1.5)
	if t.ask.size() > 0 and t.ask.k == "GAME_CHOOSE_CHOICE":
		var ch: Dictionary = t.ask.d.choice; var kc: Dictionary = ch.get("keyChoices", {}); for k in kc: if str(kc[k]).contains("cripta"): t._text(k); break
	await w(2); print("MESA ", mine_()); RenderingServer.render_loop_enabled = true; await w(.6); await shot("c1")
	var c: Dictionary = Game.me.zones.bf.filter(func(x): return x.n == "Crowded Crypt")[0]; t._uuid(c.u); await w(1); print("PREG ", t.ask.get("k", ""), " ", t.ask.get("d", {}).get("choices", {}))
	if t.ask.get("k", "") == "GAME_CHOOSE_ABILITY": for k in t.ask.d.choices: if str(t.ask.d.choices[k]).contains("Sacrifice"): t._uuid(k); break
	await w(4); print("TRAS PAGAR ", t.ask.get("k", ""), " ", mine_(), t.last_logs.slice(-3)); var b: BoardView = t.boards[Game.pid]
	var two: Array = Game.me.zones.bf.filter(func(x): return not x.ty.contains("LAND")); if two.size() > 1: b.drop_at(b.goal[two[1].u], {"uids": [two[0].u], "zone": "bf"}); await w(.5); print("MONTON ", b.pile_of[two[0].u].size())
	b.drop_at(Vector2(b.size.x - 90, 110), {"uids": [Game.me.zones.bf[0].u], "zone": "bf"}); await w(.6); print("PUNTO ", t.stack_box.mouse_filter, t.pins); await shot("c2"); Saves.drop(t.m.table_id); print("FIN"); get_tree().quit()
func mine_(): return Game.me.zones.bf.map(func(c): return [c.n, c.t, c.get("mk", "")])
