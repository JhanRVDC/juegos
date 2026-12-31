extends "res://test/purse.gd"
func _ready():
	await w(1); main = get_parent(); await decks(); Lang.use("es"); Game.profile["last"] = Cards.list_decks()[0].name; main.home(); await w(2); main.screen.go(4); await w(1); await shot("ho4")
	main.explore(); await w(7); await shot("ho_ex"); var x = main.screen; ok(x.src == 0 and x.found.size() >= 1400, "guardados: %d, copia del %s" % [x.found.size(), Pack.day()])
	x.q.text = "krenko"; x.look(); await w(4); ok(x.found.size() > 0, "krenko: %d" % x.found.size()); await shot("ho_ex2"); x.bracket = 3; x.look(); ok(x.found.all(func(d): return d.b == 3), "solo bracket 3: %d" % x.found.size()); x.q.text = ""; x.look(); ok(x.found.size() == 600, "bracket 3 en total: %d" % x.found.size())
	var m := await Cards.read_link("pack", x.found[0].id); var res := await Cards.resolve_rows(m.rows, "en", func(_t): pass); ok(not res.has("error") and res.cards.reduce(func(a, c): return a + c.q, 0) == 100, "se lee entero: %s, %s" % [m.name, res.get("error", "100 cartas")])
	Cards.moxfield = "http://127.0.0.1:1"; x.src = 1; x.pick.select(1); x.bracket = 0; x.q.text = "atraxa"; x.look(); await w(4); ok(x.src == 0 and x.found.size() > 0, "si Moxfield no va, salen los guardados: %s" % x.msg.text); await shot("ho_ex3")
	var d := await Cards.rival_deck(3, func(_t): pass, [], 0.0); ok(d.has("cards"), "rival para la IA: %s" % d.get("name", "nada"))
	Report.games = []; Report.ready = true; var ds := Cards.list_decks(); Game.profile["mode"] = "ayudas"; main.home(); main.start_solo(ds[0], [{"name": "Rufo", "deck": ds[1]}], 3, 5.0); await w(3); Net.paused = true; t = main.screen
	for n in ["Sylvan Library", "Sol Ring", "Animate Dead"]: await add(n)
	Report.look(); Report.by_hand({"n": "Prueba"}, "Whenever x"); print(Report.text()); ok(Report.text().contains("Sylvan Library") and not Report.text().contains("Sol Ring") and not Report.text().contains("Rufo"), "informe")
	print("FIN"); get_tree().quit()
