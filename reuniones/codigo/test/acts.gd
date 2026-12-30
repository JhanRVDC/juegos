extends Node
var main; var t
func w(x): await get_tree().create_timer(x).timeout
func ok(c, s): print("OK   " if c else "FAIL ", s)
func shot(n): await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png(OS.get_environment("MESA_OUT") + "/" + n + ".png")
func add(n: String) -> Dictionary:
	var k = Cards.add(await Cards.api("/cards/named?exact=" + n.uri_encode())); Game._uid()
	var c := {"u": Game._uid(), "s": k.id, "n": k.n, "o": Game.pid, "t": false}; c["r"] = Game.default_row(c); Game.me.zones.bf.append(c); Game._commit(); await w(.15); return c
func press(txt: String):
	for b in t.find_children("*", "Button", true, false):
		if b.text == txt and b.is_visible_in_tree(): b.pressed.emit(); await w(.4); return true
	return false
func pick(n := 0):
	# primera carta del panel de elegir
	for d in t.get_children():
		if d is ColorRect and not d.is_queued_for_deletion():
			var l: Array = d.find_children("*", "HFlowContainer", true, false)
			if l.size() > 0 and l[0].get_child_count() > n: l[0].get_child(n).pressed.emit(); await w(.4); return true
	return false
func res(c: Dictionary, i := 0):
	var q: Array = Watch.triggers(c); if q.size() <= i: print("FAIL sin trigger ", c.n); return
	t.resolve_trigger(c, {"u": c.u, "i": q[i].i}); await w(.6); await press("No han pagado"); await press("They didn't pay"); await w(.8)
func _ready():
	await w(1); main = get_parent()
	if Cards.list_decks().size() < 2:
		for id in ["1Pr-4hpbxEq62ArYb1Y6yg", "6-xqeqeekkeuI8I3tg1yyw"]:
			var meta = await Cards.read_link("moxfield", id); var r = await Cards.resolve_rows(meta.rows, "es", func(_x): pass); main._store(main._finish(r, meta))
	var ds := Cards.list_decks(); main.start_solo(ds[0], [{"name": "Rufo", "deck": ds[1]}, {"name": "Lope", "deck": ds[0]}], 3, 5.0); await w(3); Net.paused = true; t = main.screen
	for q in t.get_children(): if q is ColorRect and q != t.bar_bg: q.queue_free()
	Game.set_table({"active": Game.pid, "on": true}); await w(.6); var foe: String = Game.others.keys()[0]
	# triggers
	var h: int = Game.me.zones.hand.size(); var lf: int = Game.me.life
	await res(await add("Phyrexian Arena")); ok(Game.me.zones.hand.size() == h + 1 and Game.me.life == lf - 1, "Phyrexian Arena: roba 1 y pierde 1")
	var f0: Array = Game.others.values().map(func(x): return int(x.life)); lf = Game.me.life
	await res(await add("Blood Artist")); await press(Game.pname(foe)); await w(.8)
	ok(int(Game.others[foe].life) == f0[0] - 1 and Game.me.life == lf + 1, "Blood Artist: eliges rival, pierde 1 y ganas 1")
	var bm = await add("Bident of Thassa"); await add("Grizzly Bears")
	var gm = await add("Avenger of Zendikar"); await res(gm, 1); var pl: int = Game.me.zones.bf.filter(func(c): return c.get("k", false)).size(); print("   plantas ", pl)
	var ss = await add("Sun Titan"); Game.move([Game.me.zones.lib.filter(func(c): return Cards.db.get(c.s, {}).get("type", "").contains("Land"))[0].u], "gy"); await w(.2)
	var gy: int = Game.me.zones.gy.size(); await res(ss); await pick(); ok(Game.me.zones.gy.size() == gy - 1, "Sun Titan: eliges carta del cementerio y vuelve")
	var rav = await add("Ravenous Chupacabra")
	var tgt: Array = Net.peers[foe].me.zones.lib.filter(func(c): return Game.default_row(c) == 0); Net.peers[foe].move([tgt[0].u], "bf", {"put": true}); await w(.8)
	await res(rav); await pick(0); await w(.8); ok(Net.peers[foe].find(tgt[0].u)[0] == "gy", "Ravenous Chupacabra: destruye la criatura elegida")
	var tith = await add("Smothering Tithe"); for i in 5: await res(tith)
	ok(Game.me.zones.bf.filter(func(c): return c.n in ["Treasure", "Tesoro"]).size() == 5, "Smothering Tithe: cinco tesoros")
	# aviso que sale solo y se resuelve desde el menú
	Game.profile.mode = "ayudas"; Game.set_me({"mode": "ayudas"}); Watch.reset(); await w(.2); var ar: Dictionary = Game.me.zones.bf.filter(func(c): return c.n == "Phyrexian Arena")[0]
	Watch.pend.append({"u": ar.u, "i": Watch.triggers(ar)[0].i, "kinds": ["draw"], "missed": true, "stamp": "", "from": Game.pid, "phase": true, "born": "phase", "need": 1, "times": 2}); Watch.updated.emit(); await w(.3)
	var it: Array = t._trigger_items(ar); print("   menú: ", it[0][0]); h = Game.me.zones.hand.size(); it[0][1].call(); await w(1.2); ok(Game.me.zones.hand.size() == h + 2 and Watch.missed(ar.u).is_empty(), "resolver desde el menú: dos veces, y se quita el aviso")
	var odd = await add("Sylvan Library"); t._carry(odd, "haz una cosa que no existe.", "Texto de la carta"); await w(.5); ok(t.get_children().any(func(c): return c is ColorRect and c.visible and c != t.bar_bg and not c.is_queued_for_deletion()), "el que no entiende lo enseña"); await press("Cerrar")
	# montones
	var b = t.boards[Game.pid]; for i in 3: await res(tith)
	await Game.add_token(Game.me.zones.bf.filter(func(c): return c.n in ["Treasure", "Tesoro"])[0].s, "Treasure", 12); await w(.8)
	var tr: Array = Game.me.zones.bf.filter(func(c): return c.n == "Treasure" ); var hp: Array = b.pile_of.get(tr[0].u, []); ok(hp.size() == tr.size() and hp.size() >= 20, "20 tesoros hacen un montón: %d de %d" % [hp.size(), tr.size()]); await shot("a1_montones")
	var wide := 0.0; for x in hp: wide = maxf(wide, absf(b.cards[x].position.x - b.cards[hp[0]].position.x))
	ok(wide < 110, "y ocupan poco: %.0f px" % wide)
	Game.tap(hp.slice(-3)); await w(.5); ok(b.pile_of[hp[-1]].size() == 3 and b.pile_of[hp[0]].size() == hp.size() - 3, "girar tres las separa")
	Game.put_at(hp, Vector2(.2, .5), hp[0], b.places()); await w(.6); ok(b.pile_of[hp[0]].size() == hp.size() - 3, "el montón se mueve entero a mano"); await shot("a2_montones_mano")
	await res(tith); var last: Dictionary = Game.me.zones.bf[-1]; ok(b.pile_of[last.u].size() == hp.size() - 2, "un tesoro nuevo entra en el montón")
	# transformar
	var big = await add("Darksteel Ingot"); var land: Dictionary = Game.me.zones.bf.filter(func(c): return Cards.db.get(c.s, {}).get("type", "").contains("Land"))[0]
	Game.set_fx(big.u, {"p": 0, "t": 0, "kw": ["haste"], "who": "mine", "other": false, "need": [], "what": "treasure", "as": "creature", "bp": 3, "bt": 3, "mv": false, "when": "mine"}); await w(.5)
	ok(Game.is_creature(Game.find(hp[0])[2]) and Combat.pt(Game.find(hp[0])[2]) == Vector2i(3, 3) and Combat.has(Game.find(hp[0])[2], "haste") and not Game.is_creature(land), "tesoros convertidos en criaturas 3/3 con prisa"); await shot("a3_tesoros")
	print("   cartel: ", b.cards[hp[0]].data.t)
	Game.set_table({"active": foe}); await w(.5); ok(not Game.is_creature(Game.find(hp[0])[2]), "solo en mi turno: en el del rival dejan de serlo"); Game.set_table({"active": Game.pid}); await w(.4)
	Game.set_fx(big.u, {"p": 0, "t": 0, "kw": [], "who": "mine", "other": false, "need": [], "what": "land", "as": "creature", "bp": 1, "bt": 1, "mv": false, "when": ""}); await w(.4); ok(Game.is_creature(Game.find(land.u)[2]) and not Game.is_creature(Game.find(hp[0])[2]), "tierras convertidas en criaturas")
	ok(Aura.parse("lands you control are 1/1 creatures that are still lands.")[0].what == "land" and Aura.parse("during your turn, artifacts you control are 4/4 creatures with flying.")[0].get("when") == "mine", "lo lee del texto")
	t._fx_dialog(Game.find(big.u)[2]); await w(.6); await shot("a4_panel"); print("FIN"); get_tree().quit()
