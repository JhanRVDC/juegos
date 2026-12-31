extends "res://test/purse.gd"
func _ready():
	await w(1); main = get_parent(); await decks(); Lang.use("es"); Game.profile["last"] = Cards.list_decks()[0].name; main.home(); await w(4)
	for i in 5: main.screen.go(i); await w(1.5); await shot("ho%d" % i)
	main.explore(); await w(6); await shot("ho_ex"); main.screen.q.text = "krenko"; main.screen.look(); await w(3); await shot("ho_ex2"); print("GUARDADOS ", Pack.load_all().get("decks", []).size(), " krenko ", main.screen.found.size())
	if main.screen.src == 0 and main.screen.found.size() > 0:
		var m := await Cards.read_link("pack", main.screen.found[0].id); print("MAZO ", m.name, " ", m.rows.reduce(func(a, r): return a + r.q, 0), " cartas"); var res := await Cards.resolve_rows(m.rows, "en", func(_t): pass); print("  leído: ", res.get("error", res.get("cards", []).size()))
	main.home(); var ds := Cards.list_decks(); var riv := []; for i in 5: riv.append({"name": ["Rufo", "Berta", "Tomasa", "Quique", "Nieves"][i], "deck": ds[(i + 1) % ds.size()]})
	Game.profile["mode"] = "ayudas"; main.start_solo(ds[0], riv, 3, .3); await w(3); t = main.screen; ok(Game.table.order.size() == 6, "seis en la mesa"); await w(25); Net.paused = true
	for q in t.get_children(): if q is ColorRect: q.queue_free()
	for n in ["Grizzly Bears", "Clone", "Sol Ring", "Forest", "Forest", "Llanowar Elves"]: await add(n)
	Game.copy_card(Game.me.zones.bf.filter(func(c): return c.n == "Grizzly Bears")[0], 1); Game.become(Game.me.zones.bf.filter(func(c): return c.n == "Clone")[0].u, Game.me.zones.bf.filter(func(c): return c.n == "Llanowar Elves")[0], false)
	Game.add_token("", "Tesoro", 3, {"type": "Token Artifact Treasure", "text": "", "p": "", "t": ""}); t.focus_pid = Game.pid; t.refresh(); await w(4); await shot("ho_seis"); ok(Game.me.zones.bf.filter(func(c): return c.get("cp", false) or c.has("was")).size() == 2, "dos copias marcadas")
	print("FIN"); get_tree().quit()
