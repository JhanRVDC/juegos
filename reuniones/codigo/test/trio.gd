extends Node
func w(x): await get_tree().create_timer(x).timeout
func until(f, s := 40.0) -> bool:
	while s > 0:
		if f.call(): return true
		await w(.2); s -= .2
	return false
func ok(c, s): print("OK   " if c else "FAIL ", OS.get_environment("WHO"), " ", s)
func _ready():
	await w(1); var main = get_parent(); var who := OS.get_environment("WHO"); Game.profile.name = who
	if Cards.list_decks().is_empty():
		var meta = await Cards.read_link("moxfield", "1Pr-4hpbxEq62ArYb1Y6yg"); var r = await Cards.resolve_rows(meta.rows, "es", func(_x): pass); main._store(main._finish(r, meta))
	Game.join_room("TRESPERB"); main.lobby(); var d: Dictionary = Cards.list_decks()[0]; Game.set_deck(d); Game.profile["mode"] = "ayudas"; Game.set_me({"mode": "ayudas", "ready": true, "name": who})
	ok(await until(func(): return Game.others.size() == 2 and Game.others.values().all(func(o): return o.get("ready", false))), "ve a los otros dos, listos")
	if Game.is_host():
		await w(1.5); var b = main.find_children("*", "Button", true, false).filter(func(x): return x.text == "Empezar la partida" or x.text == "Start the game"); print("   botones ", b.map(func(x): return [x.disabled, x.is_visible_in_tree()]), " ", main.find_children("*", "Label", true, false).filter(func(x): return x.text.contains("Sois") or x.text.contains("There are") or x.text.contains("Esperando")).map(func(x): return x.text)); ok(b.size() > 0 and b.any(func(x): return x.visible and not x.disabled), "puede empezar siendo tres"); Game.start_game()
	ok(await until(func(): return Game.in_game() and Game.table.order.size() == 3 and Game.me.zones.hand.size() == 7), "empieza con tres en la mesa")
	for i in 3:
		if await until(func(): return Game.table.active == Game.pid, 25): await w(.5); Game.draw_cards(1); Game.pass_turn(); break
	ok(await until(func(): return int(Game.table.turn) >= 2, 40), "el turno da la vuelta entera"); ok(main.screen.boards.size() == 3, "se ven las tres mesas"); await w(6); print("FIN"); get_tree().quit()
