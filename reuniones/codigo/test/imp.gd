extends "res://test/bot.gd"
func edit_with(link: String, t := 60.0) -> VBoxContainer:
	main.deck_editor({}, func(_d): main.home())
	await w(.3)
	var le: LineEdit = null
	for x in main.find_children("*", "LineEdit", true, false):
		if x.placeholder_text.begins_with("https://mox"): le = x
	le.text = link; le.text_submitted.emit(link)
	return null
func labels() -> String:
	return " | ".join(main.find_children("*", "Label", true, false).map(func(l): return l.text))
func press(t: String) -> bool:
	var l := main.find_children("*", "Button", true, false)
	l.reverse()
	for b in l:
		if b.text == t and b.is_visible_in_tree() and not b.is_queued_for_deletion(): b.pressed.emit(); return true
	print("sin botón ", t); return false
func clear() -> void:
	for c in main.get_children():
		if c is ColorRect: c.queue_free()
	await w(.2)
func run() -> void:
	await w(.5)
	Game.profile.name = "Jhan"; Game.profile.cards = "es"
	main.home()
	for k in [["https://moxfield.com/decks/abcdefghijklmnop?x=1", "moxfield"], ["www.moxfield.com/users/JHAN", "perfil"], ["https://archidekt.com/decks/1/fun_with_fungus", "archidekt"], ["1 Sol Ring", ""], ["1 Fire // Ice\n1 Forest", ""]]:
		ok(Cards.link_kind(k[0])[0] == k[1], "enlace " + k[0].left(40).replace("\n", " "))
	await edit_with("https://moxfield.com/decks/6-xqeqeekkeuI8I3tg1yyw"); await w(.2); await shot("i1_enlace")
	await until(func(): return labels().contains("Pulsa una criatura legendaria"), 60)
	await w(5); await shot("i2_yarok")
	ok(labels().contains("Mazo correcto"), "Yarok: 100 cartas y correcto")
	press("Guardar mazo"); await w(.5)
	await edit_with("https://moxfield.com/users/jhan"); await until(func(): return labels().contains("Mazos de jhan"), 20); await w(.3); await shot("i3_perfil")
	press("Importar"); await until(func(): return labels().contains("4 mazos guardados"), 120); ok(Cards.list_decks().size() == 4, "perfil: 4 mazos, sin repetir Yarok"); 
	for d in Cards.list_decks(): print(d.name, " ", Cards.check(d.cards))
	await clear(); main.home(); await w(4); await shot("i4_mazos")
	for q in [["rhystic", 2], ["obeka", 1], ["jhan", 4], ["sol ring", 2], ["anillo solar", 2], ["patata", 0]]: ok(Cards.search_decks(q[0]).size() == q[1], "buscar %s: %d" % [q[0], Cards.search_decks(q[0]).size()])
	for x in main.find_children("*", "LineEdit", true, false):
		if x.placeholder_text.begins_with("Buscar por"): x.text = "rhystic"; x.text_changed.emit("rhystic")
	await w(.3); await shot("i5_buscar"); main.home()
	await edit_with("https://archidekt.com/decks/1/"); await until(func(): return labels().contains("Pulsa una criatura legendaria"), 60); print(labels().left(400)); ok(labels().contains("Fun With Fungus"), "Archidekt de verdad"); await clear()
	await edit_with("https://moxfield.com/decks/noexiste-noexiste"); await w(2); ok(labels().contains("no existe"), "enlace inexistente: aviso claro"); await clear()
	Cards.moxfield = "http://127.0.0.1:1"
	await edit_with("https://moxfield.com/decks/1Pr-4hpbxEq62ArYb1Y6yg"); await w(3); ok(labels().contains("Si hay fútbol"), "web caída: aviso claro"); await shot("i6_futbol"); await clear()
	await until(func(): return Cards.pending_images() == 0, 200)
	var falta := 0
	for d in Cards.list_decks():
		for c in d.cards:
			if not FileAccess.file_exists("user://img/%s_0_img.jpg" % c.id): falta += 1
	ok(falta == 0, "todas las imágenes guardadas, faltan %d" % falta)
	# tapetes
	Look.open(main); await w(.3)
	for x in [["mat", "https://cards.scryfall.io/art_crop/front/c/0/c08a2da8-3ce7-4e0d-0000-000000000000.jpg", ""], ["mat", "https://scryfall.com/card/tsp/227/thelon-of-havenwood", ""], ["back", "https://cards.scryfall.io/art_crop/front/9/2/92b0be6d-9183-4938-b7a1-ae7f04ba78a0.jpg", ""], ["mat", "https://api.scryfall.com/sets", "ninguna"], ["mat", "https://noexiste.invalid/a.png", "No he podido"]]:
		var e: String = await Cards.load_web(x[1], x[0]); print(x[1].left(50), " => ", e)
		if e == "": Game.set_look(x[0], x[1])
	await clear(); Look.open(main); await w(1); await shot("i7_tapetes")
	ok(Game._read(Cards.base + "perfil.json").mats.size() == Game.profile.mats.size() and Game.profile.backs.size() == 1, "tapetes y reversos guardados en el perfil")
	# cuentas
	var a1: String = Game.account; var p1: String = Game.pid; var nd: int = Cards.list_decks().size()
	Game.profile.name = "Jhan"; Game.set_deck(Cards.list_decks()[0])
	Game.create_account("Marta"); ok(Cards.list_decks().is_empty() and Game.pid != p1 and Game.profile.get("mats", []).is_empty(), "la cuenta nueva empieza vacía")
	await clear(); main.home(); await w(1); await shot("i8_vacia")
	Game.create_account("Rober"); Game.open_account(a1)
	ok(Cards.list_decks().size() == nd and Game.pid == p1 and Game.profile.name == "Jhan" and Game.profile.backs.size() == 1, "al volver a mi cuenta sigue todo")
	main.people(); await w(1.5); await shot("i9_cuentas")
	var mt = Game.accounts().filter(func(x): return x.name == "Rober")[0]
	Game.delete_account(mt.id); ok(Game.accounts().size() == 2 and Cards.list_decks().size() == nd, "borrar una no toca las demás")
	main.home(); await w(2); await shot("i10_portada")
	print("FIN"); get_tree().quit()
