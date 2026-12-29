extends Node
var main
func w(t: float): await get_tree().create_timer(t).timeout
func shot(n):
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("MESA_OUT") + "/" + n + ".png")
func ok(c, t): print("OK   " if c else "FAIL ", t)
func _ready():
	main = get_parent(); await w(.5); Game.profile.cards = "es"
	var L := OS.get_environment("LANG2")
	if L != "": Lang.use(L); Game.profile["lang"] = L; main.home(); await w(1)
	main.brew({}); await w(5); await shot("b1_comandante" + L)
	var s = main.screen
	var bad := 0
	for x in ([["Atraxa, Praetors' Voice", 3], ["Krenko, Mob Boss", 2], ["Yarok, the Desecrated", 4], ["Karn, Legacy Reforged", 3], ["Edgar Markov", 5]] if L == "" else [["Atraxa, Praetors' Voice", 3]]):
		var r = await Cards.api("/cards/named?exact=" + x[0].uri_encode()); var k = Cards.add(r); s.bracket = x[1]
		if x[0].begins_with("Atraxa"):
			s.setup(k); await w(6); await shot("b2_estilos" + L)
		var info = await Brew.styles(k)
		print(x[0], " => ", info.styles.map(func(q): return "%s %d" % [Brew.style_name(q.tag), q.n]))
		var st: String = info.styles[0].tag if info.styles.size() > 0 else ""
		var t0 := Time.get_ticks_msec()
		var res = await Brew.build([{"id": k.id, "n": k.n, "q": 1, "cmd": true}], st, x[1], info, [], func(_t): pass)
		if res.has("error"): ok(false, res.error); continue
		var d := {"name": x[0], "cards": res.cards}; var m := Level.measure(d)
		ok(Cards.check(res.cards).is_empty(), "%s: %d cartas, legal y en sus colores %s" % [x[0], Brew._count(res.cards), Cards.check(res.cards)])
		ok(m.b <= x[1], "bracket pedido %d, sale %d. %s" % [x[1], m.b, " ".join(m.why)])
		print("   ", Level.stats_line(m), " en ", (Time.get_ticks_msec() - t0) / 1000, " s")
		print("   ", ", ".join(res.cards.slice(0, 45).map(func(c): return c.n)))
		if x[0].begins_with("Atraxa"):
			s.deck = {"name": "Atraxa, " + Brew.style_name(st), "cards": res.cards, "new": true}; s.style = st; s.info = info; s.edit(); await w(5)
			s.deck["groups"] = ["Mis favoritas"]; s.refresh(); await w(.3)
			var a = s.deck.cards[5]; var c2 = s.deck.cards[9]
			s.drop({"brew": a, "new": false}, "Mis favoritas", {}, false); s.drop({"brew": c2, "new": false}, "Mis favoritas", a, false)
			ok(s.group_of(a) == "Mis favoritas" and s.deck.cards.find(c2) < s.deck.cards.find(a), "mover y ordenar a mano en un grupo propio")
			s._show(a.id, a.n); await w(4); await shot("b3_mazo" + L)
			s._save(); await w(.5); var sv = Cards.list_decks().filter(func(q): return q.name.begins_with("Atraxa"))
			ok(sv.size() == 1 and sv[0].groups == ["Mis favoritas"], "se guarda con sus grupos"); main.brew({}); await w(.5); s = main.screen
	main.explore(); await w(1.5); main.screen.src = 1; main.screen.q.text = "Yarok"; main.screen.look(); await w(5); await shot("b4_visor" + L)
	ok(main.screen.grid.get_child_count() > 5, "visor Archidekt: %d mazos" % main.screen.grid.get_child_count())
	main.home(); await w(3); main._languages(); await w(.5); await shot("b5_idioma" + L)
	if L == "":
		var dk = Cards.list_decks()[0]; var rows: Array = dk.cards.map(func(c): return {"card": Cards.db[c.id], "c": c})
		for l in ["de", "fr", "it"]:
			await Cards.to_language(rows, l); print("cartas en ", l, ": ", rows.filter(func(r): return r.card.lang == l).size(), " de ", rows.size())
		await Cards.to_english(rows); ok(rows.filter(func(r): return r.card.lang != "en").size() < 3, "y de vuelta al inglés")
	for k in Lang.miss: if Combat.rx("[áéíóúñ¿]| (de|la|el|los|las|un|una|que|con|en|por|para|no|tu|se) ").search(k): print("SIN TRADUCIR: ", k)
	print("FIN"); get_tree().quit()
