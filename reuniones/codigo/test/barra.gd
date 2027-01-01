extends Node
func w(s): await get_tree().create_timer(s).timeout
func shot(k): await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png(OS.get_environment("MESA_OUT") + "/" + k + ".png")
func _ready():
	await w(1); var main = get_parent(); var l := Cards.list_decks(); var by := func(k): return l.filter(func(d): return d.name.contains(k))[0]
	main.start_engine(by.call("vampiros"), [{"name": "Quique", "deck": by.call("omnath")}, {"name": "Ciro", "deck": by.call("ratones")}]); while main.kind != "xtable": await w(.1)
	var t = main.screen; var worst := 0.0; var t0 := Time.get_ticks_msec(); var seen := {}
	while Time.get_ticks_msec() - t0 < 14000:
		await get_tree().process_frame
		if t.bar.visible and not t.bar.is_queued_for_deletion(): worst = maxf(worst, t.bar.size.y); if not seen.has(t.msg.text): seen[t.msg.text] = t.bar.size.y
		if Time.get_ticks_msec() - t0 > 5000 and t.ask.get("k", "") == "GAME_TARGET": t._uuid(t.can.keys()[0])
	print("PEOR ", worst, " ", seen); await shot("bar1")
	t._bar("Una pregunta larguísima de las que a veces manda el motor, con el texto entero de la habilidad: cuando esta criatura entre, puedes sacrificar otra criatura; si lo haces, cada rival pierde dos vidas y tú robas una carta. ¿Lo haces?", [["Sí", func(): pass, true], ["No", func(): pass]]); await w(.5); print("LARGA ", t.bar.size); await shot("bar2"); var ch := {"message": "Choose a creature type", "keyChoices": {}}
	for k in ["Ally (me)", "Vampire (me)", "Knight (me, opponent)", "Cleric", "Soldier", "Wizard", "Zombie", "Bear", "Elf", "Cat"]: ch.keyChoices[k.get_slice(" ", 0)] = k
	t._choice("", ch); await w(.5); await shot("bar3"); print("TIPOS ", t.find_children("*", "HFlowContainer", true, false)[0].get_children().map(func(b): return b.text)); print("LOG ", t.log_box.get_parsed_text().left(300)); print("FIN"); get_tree().quit()
