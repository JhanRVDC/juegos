extends "res://test/ola.gd"
func _ready():
	await w(1); main = get_parent(); await decks(); Lang.use("es"); var ds := Cards.list_decks(); Game.profile["mode"] = "auto"; main.start_solo(ds[0], [{"name": "Rufo", "deck": ds[1]}], 3, 5.0); await w(3); Net.paused = true; t = main.screen; Game.set_me({"kept": Game.me.gid}); shut(); Game.set_table({"active": Game.pid, "on": true})
	var bot = Net.peers.values()[0]; bot.busy = true
	for p in [Game, bot]:
		var l: Array = p.me.zones.lib.filter(func(c): return Game.default_row(c) != 0 or true).slice(0, 30); for c in l: p.me.zones.lib.erase(c); c["r"] = Game.default_row(c); p.me.zones.bf.append(c)
		p._commit(); p._flush()
	await w(2); var c: Dictionary = Game.me.zones.bf[0]; var f := func(n: String, k: int, fn: Callable):
		var a := Time.get_ticks_usec(); for i in k: Extra.fresh(); Aura._frame = -1; fn.call()
		print("  %s: %.2f ms" % [n, (Time.get_ticks_usec() - a) / 1000.0 / k])
	f.call("commit", 5, func(): Game._commit()); f.call("tapete", 3, func(): t.boards[Game.pid].sync()); f.call("refresh", 3, func(): t.refresh())
	f.call("triggers de todo", 3, func(): for q in Game.me.zones.bf: Watch.triggers(q)); f.call("pt de todo", 3, func(): for q in Game.me.zones.bf: Combat.pt(q)); f.call("tipos", 3, func(): for q in Game.me.zones.bf: Watch._types(q))
	f.call("disparar entrada", 3, func(): Watch._fire("enter", Game.pid, {"c": c})); f.call("criaturas", 3, func(): for q in Game.me.zones.bf: Game.is_creature(q)); f.call("fuentes", 3, func(): Purse.sources(c, true)); f.call("sugerir", 2, func(): Purse.suggest(Purse.price(Game.me.zones.hand[0], "hand"), Game.me.zones.hand[0]))
	f.call("aura all", 3, func(): Aura.all()); f.call("bot flush", 3, func(): bot._commit(); bot._flush()); f.call("responder", 2, func(): Rules.can_answer())
	print("FIN"); get_tree().quit()
