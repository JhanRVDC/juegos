extends "res://test/purse.gd"
func boxes(): return t.get_children().filter(func(q): return q is ColorRect and not q.is_queued_for_deletion() and q.visible)
func fund(k: String, n: int): Purse._put(Purse.keys() + range(n).map(func(_i): return k))
func shut(): for q in t.get_children(): if q is ColorRect: q.queue_free()
func quiet(x := 6.0):
	while x > 0 and (t.resolving or t._auto_on): await w(.2); x -= .2
	await w(.4)
func _ready():
	await w(1); main = get_parent(); await decks(); Lang.use("es"); var ds := Cards.list_decks(); Game.profile["mode"] = "auto"; main.start_solo(ds[0], [{"name": "Rufo", "deck": ds[1]}], 3, 5.0); await w(3); Net.paused = true; t = main.screen; Game.set_me({"kept": Game.me.gid})
	shut(); Game.set_table({"active": Game.pid, "on": true}); await turn(5); Net.paused = false; var foe: String = Game.others.keys()[0]; var bot = (Net.peers.values() if Net.peers is Dictionary else Net.peers).filter(func(b): return b.pid == foe)[0]; bot.busy = true; t._auto_key = Game._turn_key()
	Purse.other = true
	var give := func(n: String): var k = Cards.add(await Cards.api("/cards/named?exact=" + n.uri_encode())); var c := {"u": bot._uid(), "s": k.id, "n": k.n, "o": bot.pid, "t": false, "r": 0}; c["r"] = bot.default_row(c); bot.me.zones.bf.append(c); bot._commit(); bot._flush(); await w(.5); return c
	# Path: el bot busca su tierra
	var bear = await give.call("Grizzly Bears"); var lands: int = bot.me.zones.bf.filter(func(c): return bot.default_row(c) == 2).size()
	var path = await add("Path to Exile", "hand"); fund("W", 1); t.play([path.u]); await w(1); await pick(0); await w(2.5); ok(bot.find(bear.u).is_empty() or bot.find(bear.u)[0] == "ex", "Path exilia"); ok(bot.me.zones.bf.filter(func(c): return bot.default_row(c) == 2).size() == lands + 1, "y su dueño busca la tierra")
	# prohibiciones
	var ab = await give.call("Grand Abolisher"); var bolt = await add("Lightning Bolt", "hand"); ok(Rules.forbids(Game, bolt, "hand") == "", "en mi turno sí puedo"); Game.set_table({"active": foe}); await w(.2); ok(Rules.forbids(Game, bolt, "hand") != "", "en su turno no: %s" % Rules.forbids(Game, bolt, "hand")); t.play([bolt.u]); await w(.5); await shot("ru1"); await press("Dejarla"); ok(Game.find(bolt.u)[0] == "hand", "se queda en la mano"); Game.set_table({"active": Game.pid}); await turn(6); t._auto_key = Game._turn_key()
	# formas de lanzar
	for q in [["Cyclonic Rift", "overload"], ["Mulldrifter", "evoke"], ["Rite of Replication", "kicker"], ["Force of Will", "alt"], ["Ragavan, Nimble Pilferer", "dash"]]:
		var c = await add(q[0], "hand"); var l := Rules.ways(c, "hand"); ok(l.size() == 2 and l[1].k == q[1], "%s: %s" % [q[0], l.map(func(x): return [x.k, x.label, x.cost, x.extra, x.do])])
	var fl = await add("Faithless Looting", "gy"); ok(Rules.ways(fl, "gy").size() == 1, "retrospectiva %s" % [Rules.ways(fl, "gy")])
	var mul = Game.me.zones.hand.filter(func(c): return c.n == "Mulldrifter")[0]; var h: int = Game.me.zones.hand.size(); fund("U", 5); t.play([mul.u]); await w(.5); await shot("ru2"); await press("Evocar"); await w(1); await quiet(); ok(Game.find(mul.u)[0] == "gy" and Game.me.zones.hand.size() == h + 1, "Mulldrifter evocado: roba 2 y se sacrifica (%d de %d, %s)" % [Game.me.zones.hand.size(), h + 1, Game.find(mul.u)[0]]); Purse.empty()
	# enderezar
	var mv = await add("Mana Vault"); var fo = await add("Forest"); Game.edit([mv.u, fo.u], func(c): c.t = true); Game.untap_all(); ok(Game.find(mv.u)[2].t and not Game.find(fo.u)[2].t, "Mana Vault se queda girada"); Purse.empty(); Game.move([mv.u], "ex")
	ok(Rules.max_hand(Game) == 7, "mano máxima 7"); var rt = await add("Reliquary Tower"); ok(Rules.max_hand(Game) > 90, "con Reliquary Tower, sin límite"); Game.move([rt.u], "ex")
	# peaje
	await give.call("Propaganda"); ok(Rules.toll(Game, foe) == 2, "Propaganda cobra 2"); var at = await add("Grizzly Bears"); t.strike([at.u], foe); await w(.5); await shot("ru3"); ok(await press("No atacar"), "pregunta antes de atacar"); ok(not Game.find(at.u)[2].has("atk"), "no ataca")
	# sagas
	await turn(7); t._auto_key = Game._turn_key(); shut(); var sa = await add("History of Benalia", "hand"); fund("W", 3); t.play([sa.u]); await w(1); await quiet(); var kn := func(): return Game.me.zones.bf.filter(func(c): return c.get("k", false) and c.n.contains("Knight") or c.n.contains("Caballero")).size()
	ok(kn.call() == 1, "saga, capítulo 1: %d caballero" % kn.call()); await turn(8); Game.set_table({"phase": 2}); await w(.3); Game.set_table({"phase": 3}); await w(1); await quiet(); ok(kn.call() == 2, "capítulo 2: %d" % kn.call()); Game.set_table({"turn": 9, "phase": 2}); t._auto_key = Game._turn_key(); await w(.3); Game.set_table({"phase": 3}); await w(1); await quiet(); ok(Game.find(sa.u)[0] == "gy", "capítulo 3 y al cementerio: %s" % Game.find(sa.u)[0])
	# iguales a la vez
	shut(); await turn(10); t._auto_key = Game._turn_key(); for i in 5: await add("Soul Warden")
	var life := int(Game.me.life); var b2 = await add("Grizzly Bears", "hand"); fund("G", 2); t.play([b2.u]); await w(1); await quiet(); ok(int(Game.me.life) == life + 5, "5 Soul Warden de una vez: %d" % (int(Game.me.life) - life))
	for i in 3: await add("Blood Artist")
	var fl0 := int(bot.me.life); var mine := int(Game.me.life); Game.move([b2.u], "gy"); await w(1.2); await shot("ru4"); await press("Rufo"); await quiet(4); await w(1); ok(int(bot.me.life) == fl0 - 3 and int(Game.me.life) == mine + 3, "3 Blood Artist juntos: rival %d, yo %d" % [int(bot.me.life) - fl0, int(Game.me.life) - mine])
	# doblar fichas
	shut(); await add("Doubling Season"); var tk := func(): return Game.me.zones.bf.filter(func(c): return c.get("k", false)).size()
	var n0: int = tk.call(); var gt = await add("Grave Titan", "hand"); fund("B", 6); t.play([gt.u]); await w(1.5); await quiet(); ok(tk.call() == n0 + 4, "Grave Titan con Doubling Season: %d fichas" % (tk.call() - n0)); await add("Parallel Lives"); n0 = tk.call(); gt = await add("Grave Titan", "hand"); fund("B", 6); t.play([gt.u]); await w(1.5); await quiet(); ok(tk.call() == n0 + 8, "y con Parallel Lives: %d" % (tk.call() - n0))
	# copias, fase, ciclo, aura, anillo, emblema
	shut(); Purse.empty(); var cl = await add("Clone", "hand"); fund("U", 4); t.play([cl.u]); await w(1.5); await shot("ru5"); await pick(0); await w(1); await quiet(); ok(Game.find(cl.u)[2].has("was"), "Clone es %s" % Game.find(cl.u)[2].n); Game.move([cl.u], "hand"); ok(Game.find(cl.u)[2].n == "Clone", "al volver a la mano es Clone")
	var nb: int = Game.me.zones.bf.size(); Game.phase_out(Game.me.zones.bf.slice(0, 3).map(func(c): return c.u)); ok(Game.me.zones.bf.size() == nb - 3 and Game.me.ph.size() == 3, "salen 3 de fase"); Game.untap_all(); ok(Game.me.zones.bf.size() == nb and Game.me.ph.is_empty(), "vuelven al enderezar")
	var lr = await add("Lórien Revealed", "hand"); var ac := Resolver.abilities(lr); ok(ac.size() == 1 and ac[0].zone == "hand" and ac[0].eff.contains("island"), "islandcycling %s" % [ac])
	shut(); var au = await add("Rancor", "hand"); fund("G", 1); t.play([au.u]); await w(1); await pick(0); await w(.5); ok(Game.find(au.u)[2].has("a"), "aura anexada")
	shut(); await add("Call of the Ring"); var hr = await add("Birthday Escape", "hand"); fund("U", 1); t.play([hr.u]); await w(1.5); await pick(0); await w(1); ok(int(Game.me.get("ring", 0)) == 1 and Game.me.zones.bf.any(func(c): return c.has("rb")), "el Anillo tienta: nivel %d" % int(Game.me.get("ring", 0))); await shot("ru6")
	shut(); Game.add_token("", "Emblema", 1, {"n": "Emblema", "type": "Emblem", "text": "Whenever you cast a spell, draw a card.", "pt": ""}); await w(.5); ok(Watch.triggers(Game.me.zones.bf[-1]).size() == 1, "emblema con trigger")
	for q in [["Nykthos, Shrine to Nyx", 1], ["Bloom Tender", 1], ["Gaea's Cradle", 1]]:
		var c = await add(q[0]); print("  MANA ", q[0], " ", Purse.options(c))
	var ho = await give.call("Carnage Tyrant"); ok(Rules.sure(Game, foe, ho), "Carnage Tyrant no se contrarresta")
	# ¿tengo con qué responder?
	shut(); var keep = Game.me.zones; Game.me.zones = {"lib": [], "hand": [], "bf": [], "gy": [], "ex": [], "cmd": []}; await add("Forest"); await add("Grizzly Bears", "hand"); ok(not Rules.can_answer(), "Osos y Bosque: nada con qué responder"); await add("Sol Ring"); await add("Lightning Greaves"); await add("Jace Beleren"); ok(not Rules.can_answer(), "maná, equipo y planeswalker tampoco")
	for q in [["Counterspell", "hand"], ["Snapcaster Mage", "hand"], ["Commander's Sphere", "bf"], ["Think Twice", "gy"], ["Boseiju, Who Endures", "hand"]]:
		var c = await add(q[0], q[1]); ok(Rules.can_answer(), "con %s, sí" % q[0]); Game.me.zones[q[1]].erase(c)
	Game.me.zones = keep; Game._commit()
	print("FIN"); get_tree().quit()
