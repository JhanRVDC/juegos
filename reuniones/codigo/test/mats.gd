extends Node
func w(t): await get_tree().create_timer(t).timeout
func ok(c, t): print("OK   " if c else "FAIL ", t)
func shot(n): await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png(OS.get_environment("MESA_OUT") + "/" + n + ".png")
func _ready():
	await w(1); var main = get_parent()
	for f in DirAccess.get_files_at("user://img"): if f.begins_with("w4_"): DirAccess.remove_absolute("user://img/" + f)
	var base := "http://127.0.0.1:9200/"
	for x in [["mat", "m.png", 3840], ["back", "b.png", 2160], ["mat", "p.jpg", 1000]]:
		var worst := [0.0]; var go := [true]
		var spy := func(): 
			var t := Time.get_ticks_usec()
			while go[0]:
				await get_tree().process_frame
				var n := Time.get_ticks_usec(); worst[0] = maxf(worst[0], (n - t) / 1000.0); t = n
		spy.call()
		var t0 := Time.get_ticks_msec(); var e: String = await Cards.load_web(base + x[1], x[0]); go[0] = false
		var k: String = x[0] + base + x[1]; var tx = Cards.web_tex.get(k)
		ok(e == "" and tx and maxi(tx.get_width(), tx.get_height()) == x[2], "%s: %s en %d ms, fotograma peor %d ms %s" % [x[1], tx.get_size() if tx else "", Time.get_ticks_msec() - t0, worst[0], e])
		Cards.web_tex[x[0] + "https://prueba/" + x[1]] = tx
		var t1 := Time.get_ticks_msec(); Cards.web_tex.erase(k); await Cards.load_web(base + x[1], x[0]); ok(Cards.web_tex.get(k) != null, "guardada: %d ms" % (Time.get_ticks_msec() - t1))
	ok((await Cards.load_web(base + "no.txt", "mat")) != "", "lo que no es imagen avisa")
	if Cards.list_decks().size() < 2:
		for id in ["1Pr-4hpbxEq62ArYb1Y6yg", "6-xqeqeekkeuI8I3tg1yyw"]:
			var meta = await Cards.read_link("moxfield", id); var res = await Cards.resolve_rows(meta.rows, "es", func(_x): pass)
			main._store(main._finish(res, meta))
	var ds := Cards.list_decks(); main.start_solo(ds[0], [{"name": "Rufo", "deck": ds[1]}], 3, 5.0); await w(3); Net.paused = true
	for q in main.screen.get_children(): if q is ColorRect: q.queue_free()
	Game.set_look("mat", "https://prueba/m.png"); Game.set_look("back", "https://prueba/b.png"); Game.set_table({"active": Game.pid, "on": true}); await w(3); await shot("mat4k")
	var t = main.screen; for a in ["tok", "card"]: await Cards.load_web(base + "p.jpg", a); Cards.web_tex[a + "https://prueba/p.jpg"] = Cards.web_tex[a + base + "p.jpg"]
	await Cards.load_web(base + "a.png", "tok"); Cards.web_tex["tokhttps://prueba/a.png"] = Cards.web_tex["tok" + base + "a.png"]
	Game.profile.erase("fichas"); Game.profile.erase("fimg")
	t.token_dialog(); await w(.5); var dl = t.get_child(t.get_child_count() - 1); var es: Array = dl.find_children("*", "LineEdit", true, false).filter(func(e): return not e.get_parent() is SpinBox); 
	for i in [[1, "Dragón de prueba"], [2, "Criatura — Dragón"], [3, "5"], [4, "5"], [5, "Vuela. Siempre que ataque, roba una carta."], [6, "prueba/a.png"]]: es[i[0]].text = i[1]
	await shot("tk0"); var bt: Array = dl.find_children("*", "Button", true, false).filter(func(b): return b.text == "Crear ficha propia"); bt[0].pressed.emit(); await w(.8)
	var c = Game.me.zones.bf[-1]; ok(c.get("im", "") == "https://prueba/a.png" and Game.profile.fichas.size() == 1, "ficha propia con imagen, guardada en el perfil")
	await Game.add_token("", "Tesoro", 3, {"type": "Token Artifact Treasure", "text": "", "p": "", "t": ""}); Game.dress_all(Game.me.zones.bf[-1], ["https://prueba/p.jpg", false], true)
	await Game.add_token("", "Tesoro", 2, {"type": "Token Artifact Treasure", "text": "", "p": "", "t": ""}); ok(Game.me.zones.bf.filter(func(k): return k.n == "Tesoro" and k.get("im", "") != "").size() == 5, "los tesoros nuevos ya salen con tu imagen")
	await Game.add_token("", "Entera", 1, {"type": "Criatura", "text": "", "p": "2", "t": "2"}, ["https://prueba/p.jpg", true])
	ok(Game._clean(c).get("im", "") != "" and JSON.stringify(Game.state(Game.pid)).contains("prueba/a.png"), "viaja a los demás")
	Game.copy_card(c); ok(Game.me.zones.bf[-1].get("im", "") != "", "la copia conserva la imagen")
	await w(1); t.preview(c); await w(.4); await shot("tk1"); t._art_dialog(c); await w(.4); await shot("tk2"); UI.close(t.get_child(t.get_child_count() - 1).find_children("*", "VBoxContainer", true, false)[0])
	t.token_dialog(); await w(.5); await shot("tk3")
	Game.dress_all(c, [], false); await w(.2); ok(not Game.me.zones.bf.any(func(k): return k.n == c.n and k.has("im")), "quitar la imagen")
	print("FIN"); get_tree().quit()
