extends Node
func w(s): await get_tree().create_timer(s).timeout
func _ready():
	await w(1); var main = get_parent(); var l := Cards.list_decks(); var by := func(k): return l.filter(func(d): return d.name.contains(k))[0]
	for f in DirAccess.get_files_at("user://img"): DirAccess.remove_absolute("user://img/" + f)
	Cards.tex.clear(); await main.start_engine(by.call("vampiros"), [{"name": "Quique", "deck": by.call("omnath")}, {"name": "Greta", "deck": by.call("zuko")}, {"name": "Ciro", "deck": by.call("ratones")}]); var t = main.screen; var t0 := Time.get_ticks_msec(); var asked := {}; var first := {}; var got: Array = []; var last := 0
	while Time.get_ticks_msec() - t0 < 45000:
		await get_tree().process_frame; var now := Time.get_ticks_msec()
		for p in Game.players():
			for z in ["bf", "gy", "hand", "cmd"]:
				for c in Game.state(p).get("zones", {}).get(z, []):
					if asked.has(c.u): continue
					var tx = Cards.image(c.s) if c.s != "" else null
					if not first.has(c.u): first[c.u] = now
					if tx: asked[c.u] = 1; got.append(now - int(first[c.u]))
		if now - last > 700: last = now; if not t.ask.is_empty(): (t._uuid(t.can.keys()[0]) if t.ask.k == "GAME_TARGET" and t.can.size() > 0 else t._yes(false))
	got.sort(); print("CARTAS ", got.size(), " mediana ", got[got.size() / 2], " p90 ", got[int(got.size() * .9)], " peor ", got[-1], " cola ", Cards.pending_images(), " en disco ", DirAccess.get_files_at("user://img").size()); print("FIN"); get_tree().quit()
