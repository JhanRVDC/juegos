extends Node
func _ready():
	await get_tree().create_timer(1).timeout; Lang.use("es"); var m := Motor.new(); add_child(m); print("abre ", await m.open(OS.get_environment("MESA_MOTOR_URL")), " ", await m.login("Prueba")); var used: Array = []
	var pt := Cards.list_decks()
	for i in 12:
		var d := await Cards.rival_deck(3, func(_t): pass, used, 6.0); used.append(d.get("file", "")); if d.is_empty(): print("vacio"); continue
		await Motor.fill(d); var o := await m.ready_deck(d); var lack := m.lack.duplicate()
		await m.make_table("x", [{"ai": false}, {"ai": true}, {"ai": true}]); var ok := await m.sit("Rufo", true, o)
		var n := 0
		for c in o.cards: n += c.amount
		print("RIVAL ", d.get("name", "?"), " cartas ", n, " mando ", o.sideboard.map(func(c): return c.cardName), " faltan ", lack, " -> ", ok, " ", "" if ok else m.error); await m.ask("tableRemove", ["", m.room, m.table_id])
	print("FIN"); get_tree().quit()
