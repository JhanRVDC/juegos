extends Node
var main; var t; var said: Array = []
func w(x): await get_tree().create_timer(x).timeout
func ok(c, s): print("OK   " if c else "FAIL ", s)
func shot(n): await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png(OS.get_environment("MESA_OUT") + "/" + n + ".png")
func add(n: String, z := "bf") -> Dictionary:
	var k = Cards.add(await Cards.api("/cards/named?exact=" + n.uri_encode())); var c := {"u": Game._uid(), "s": k.id, "n": k.n, "o": Game.pid, "t": false}
	c["r"] = Game.default_row(c); Game.me.zones[z].append(c); Game._commit(); await w(.12); return Game.find(c.u)[2]
func decks():
	if Cards.list_decks().size() < 2:
		for id in ["1Pr-4hpbxEq62ArYb1Y6yg", "6-xqeqeekkeuI8I3tg1yyw"]:
			var meta = await Cards.read_link("moxfield", id); var r = await Cards.resolve_rows(meta.rows, "es", func(_x): pass); main._store(main._finish(r, meta))
func pool() -> Dictionary: return Purse.pool()
func debt() -> int: return ManaView.lacking(Game.me)
func warned() -> Array: var l := said.duplicate(); said.clear(); return l
func turn(n: int, p := ""): Game.set_table({"turn": n, "active": p if p else Game.pid, "phase": 3}); await w(.05)
func press(txt: String):
	for b in t.find_children("*", "Button", true, false):
		if b.text.contains(txt) and b.is_visible_in_tree(): b.pressed.emit(); await w(.3); return true
	return false
func pick(n := 0):
	for d in t.get_children():
		if d is ColorRect and not d.is_queued_for_deletion():
			var l: Array = d.find_children("*", "HFlowContainer", true, false)
			if l.size() > 0 and l[0].get_child_count() > n: l[0].get_child(n).pressed.emit(); await w(.3); return true
	return false
func _ready():
	await w(1); main = get_parent(); await decks(); var ds := Cards.list_decks(); Game.profile["mode"] = "ayudas"; main.start_solo(ds[0], [{"name": "Rufo", "deck": ds[1]}], 3, 5.0); await w(3); Net.paused = true; t = main.screen
	for q in t.get_children(): if q is ColorRect: q.queue_free()
	Game.logged.connect(func(l): if l.get("w", false): said.append(l.x))
	Game.set_table({"active": Game.pid, "on": true}); await turn(5); var foe: String = Game.others.keys()[0]
	var fo: Array = []; for i in 4: fo.append(await add("Forest"))
	Game.tap([fo[0].u]); Game.tap([fo[1].u]); ok(pool() == {"G": 2}, "girar dos bosques: %s" % pool())
	var bear = await add("Grizzly Bears", "hand"); t.play([bear.u]); ok(pool().is_empty() and debt() == 0, "Osos pagados: queda %s" % pool())
	bear = await add("Grizzly Bears", "hand"); t.play([bear.u]); ok(debt() == 2, "lanzar antes de girar: debe %d" % debt()); await w(.2); await shot("pu1")
	Game.tap([fo[2].u]); Game.tap([fo[3].u]); ok(debt() == 0 and pool().is_empty(), "al girar después se paga"); ok(warned().is_empty(), "sin avisos hasta aquí")
	Game.tap([fo[3].u]); ok(warned().size() == 1, "enderezar una tierra ya gastada avisa"); 
	Game.undo(); Game.undo()
	await turn(6); Game.untap_all(); warned(); Game.tap([fo[0].u]); Game.tap([fo[0].u]); ok(pool().is_empty() and warned().is_empty(), "girar por error y enderezar no avisa")
	var bolt = await add("Lightning Bolt", "hand"); Game.tap([fo[0].u]); t.play([bolt.u]); ok(debt() == 1 and pool() == {"G": 1}, "un bosque no paga un rayo: debe %d" % debt())
	Purse.since[Purse.owed()[0].id] = Game.now() - 30; Purse.tick(); ok(warned().size() == 1 and debt() == 0, "pasado el tiempo avisa a la mesa"); await w(.3); await shot("pu2")
	await turn(7); ok(pool().is_empty(), "al cambiar de turno se vacía"); Game.untap_all(); ok(warned().is_empty(), "enderezar en tu turno, bien"); Game.tap([fo[0].u]); Game.untap_all(); ok(warned().size() == 1, "enderezar dos veces avisa")
	var l1 = await add("Island", "hand"); var l2 = await add("Island", "hand"); t.play([l1.u]); ok(warned().is_empty(), "una tierra"); t.play([l2.u]); ok(warned().size() == 1, "dos tierras avisa")
	await turn(8); Game.untap_all(); warned(); await add("Exploration"); l1 = await add("Island", "hand"); l2 = await add("Island", "hand"); t.play([l1.u]); t.play([l2.u]); ok(warned().is_empty(), "con Exploration, dos tierras bien")
	await turn(8, foe); bear = await add("Grizzly Bears", "hand"); t.play([bear.u]); ok(warned().size() == 1, "criatura en turno ajeno avisa"); Game.me["owe"] = []; bolt = await add("Lightning Bolt", "hand"); t.play([bolt.u]); ok(warned().is_empty(), "un instantáneo no"); Game.me["owe"] = []
	await turn(9); var ring = await add("Sol Ring"); var tower = await add("Command Tower"); var dual = await add("Breeding Pool"); var sig = await add("Simic Signet")
	Game.tap([ring.u]); ok(pool() == {"C": 2}, "Sol Ring %s" % pool()); Game.tap([sig.u]); ok(pool().get("C") == 1 and pool().get("G") == 1 and pool().get("U") == 1, "sello: %s" % pool())
	Game.tap([dual.u]); Game.tap([tower.u]); ok(ManaView.count(pool(), "any") == 2, "dual y torre: %s" % pool()); Purse.empty()
	Game.tap([dual.u]); Game.tap([dual.u]); warned(); Game.tap([l1.u]); var cou = await add("Growth Spiral", "hand"); t.play([cou.u]); ok(debt() == 0, "dual + isla pagan {G}{U}: debe %d" % debt())
	await Game.add_token("", "Tesoro", 1, {"type": "Token Artifact Treasure", "text": "", "p": "", "t": ""}); Purse.empty(); Game.move([Game.me.zones.bf[-1].u], "gy", {"sac": true}); ok(pool() == {"WUBRG": 1}, "sacrificar un tesoro da maná"); Purse.empty()
	Purse.add("R", 1); Purse.add("R", 1); Purse.add("R", -1); ok(pool() == {"R": 1}, "a mano"); Purse.empty()
	var cmd = Game.me.zones.cmd[0]; var tx := int(Game.me.tax.get(cmd.u, 0)); t.play([cmd.u]); ok(int(Game.me.tax.get(cmd.u, 0)) == tx and Game.me.cc[cmd.u] == 1, "comandante: contado sin tocar el impuesto"); Game.me["owe"] = []; warned()
	var om = await add("Omniscience"); bear = await add("Craterhoof Behemoth", "hand"); t.play([bear.u]); ok(debt() == 0, "con Omniscience no se debe nada"); Game.move([om.u], "ex")
	# efectos
	await turn(10); Game.untap_all(); Game.me["owe"] = []; warned(); var h: int
	var div = await add("Divination", "hand"); h = Game.me.zones.hand.size(); var it: Array = t._effect_items(div, "hand"); it[0][1].call(); await w(1); ok(Game.me.zones.hand.size() == h + 1 and Game.find(div.u)[0] == "gy", "Divination: %s" % [it[0][0]])
	Game.me["owe"] = []; var life := int(Game.me.life); var heal = await add("Angel's Mercy", "hand"); t._effect_items(heal, "hand")[0][1].call(); await w(1); ok(int(Game.me.life) == life + 7, "gana 7 vidas"); Game.me["owe"] = []
	var se = await add("Commander's Sphere"); var ab: Array = Resolver.abilities(se); h = Game.me.zones.hand.size(); ok(ab.size() == 1, "Esfera: %s" % [ab]); t.use_ability(se, ab[0]); await w(1); ok(Game.me.zones.hand.size() == h + 1 and Game.find(se.u)[0] == "gy", "sacrificar y robar")
	var ja = await add("Jace Beleren"); Game._loyalty(ja); Game.edit([ja.u], func(c): c["c"] = {"lealtad": 3}); ab = Resolver.abilities(ja); ok(ab.size() == 3, "Jace %d habilidades" % ab.size()); h = Game.me.zones.hand.size(); t.use_ability(ja, ab[0]); await w(1); ok(int(Game.find(ja.u)[2].c.lealtad) == 5 and Game.me.zones.hand.size() == h + 1, "Jace +2 y roba")
	t.use_ability(Game.find(ja.u)[2], ab[2]); await w(.6); ok(int(Game.find(ja.u)[2].c.lealtad) == 5, "sin lealtad para la última, no deja")
	var bo = await add("Bonesplitter"); ab = Resolver.abilities(bo); ok(ab.size() == 1 and ab[0].eff == "equip", "equipar"); t.use_ability(bo, ab[0]); await w(.7); await shot("pu3"); await pick(0); await press("Listo"); await w(.4); ok(Game.find(bo.u)[2].get("a", "") != "" and debt() == 1, "equipada y debe 1")
	Game.me["owe"] = []; for n in ["Cultivate", "Swords to Plowshares", "Cyclonic Rift", "Cryptic Command", "Blasphemous Act", "Night's Whisper"]: var c = await add(n, "hand"); var p := Resolver.plan(Resolver.spell(c)); print("  ", n, ": ", p.steps.map(func(s): return s.k), " | ", p.rest)
	var ae = await add("Sheoldred, the Apocalypse"); t.choose_trigger(ae); await w(.4); await shot("pu5"); life = int(Game.me.life); await press("you gain 2 life"); await w(1); ok(int(Game.me.life) == life + 2, "dos triggers: se elige")
	var r2 := Resolver.new(t); t.add_child(r2); h = Game.me.zones.hand.size(); life = int(Game.me.life)
	r2.run(ae, "you gain 3 life or draw a card"); await w(.4); await shot("pu6"); ok(await press("draw a card"), "esto o lo otro pregunta"); await w(.6); ok(Game.me.zones.hand.size() == h + 1 and int(Game.me.life) == life, "y solo hace lo elegido")
	r2.run(ae, "choose one or both — • you gain 3 life. • draw a card."); await w(.4); await press("gain 3"); await w(.6); await press("draw a card"); await w(.6); ok(Game.me.zones.hand.size() == h + 2 and int(Game.me.life) == life + 3, "una o las dos")
	r2.run(ae, "choose one or both — • you gain 3 life. • draw a card."); await w(.4); await press("gain 3"); await w(.6); await press("Ya está"); await press("Done"); await w(.5); ok(int(Game.me.life) == life + 6 and Game.me.zones.hand.size() == h + 2, "o solo una")
	bear = await add("Grizzly Bears"); Game.counter([bear.u], "+1/+1", 1); Game.set_base([bear.u], 7, 4, true); ok(Combat.pt(Game.find(bear.u)[2]) == Vector2i(8, 5), "base 7/4 con contador: %s" % Combat.pt(Game.find(bear.u)[2])); Game.set_base([bear.u], 0, 1, false); ok(Combat.pt(Game.find(bear.u)[2]) == Vector2i(1, 2), "base 0/1 fija"); Game.set_base([bear.u], 9, 9, true); await turn(11); ok(Combat.pt(Game.find(bear.u)[2]) == Vector2i(1, 2), "la del turno se quita y queda la fija"); t._base_dialog([bear.u]); await w(.3); await shot("pu7"); await press("Cerrar"); await press("Close")
	t.card_menu.call(boardcard(ja.u)); await w(.5); await shot("pu4")
	print("AVISOS ", warned()); print("FIN"); get_tree().quit()
func boardcard(u): return t.boards[Game.pid].cards[u]
