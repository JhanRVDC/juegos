extends Node
## Qué parte de los ataques de la IA va contra el jugador, comparado con lo que tocaría por reparto.
func _ready():
	await get_tree().create_timer(1).timeout; var main = get_parent(); var dl := Cards.list_decks(); var got := 0; var all := 0; var fair := 0.0; var out := 0; var games := 0; var t_end := Time.get_ticks_msec() + 170000
	seed(7)
	while Time.get_ticks_msec() < t_end:
		dl.shuffle(); main.start_solo(dl[0], range(3).map(func(i): return {"name": ["Rufo", "Berta", "Lope"][i], "deck": dl[(i + 1) % dl.size()]}), 3, 0.03); var t0 := Time.get_ticks_msec(); var seen := 0; var played := {}; games += 1; var first := false
		while Time.get_ticks_msec() - t0 < 40000:
			await get_tree().process_frame
			if main.kind != "table" or not Game.in_game(): continue
			var t = main.screen
			for q in t.find_children("*", "Button", true, false):
				if q.is_visible_in_tree() and not q.disabled and (q.text in ["Resolver el combate", "Resolve combat", "No me afecta, o ya lo hago yo", "Doesn't affect me, or I'll do it myself"] or q.text.begins_with("Perder")): q.pressed.emit()
			while seen < Game.log_lines.size():
				var l = Game.log_lines[seen]; seen += 1
				if l.p != Game.pid and l.x.begins_with("ataca a "):
					var alive: int = 1 + Game.others.values().filter(func(x): return not x.dead).size()
					all += 1; fair += 1.0 / maxf(1, alive - 1); got += 1 if l.x.begins_with("ataca a " + Game.me.name) else 0
			if Game.me.dead:
				out += 1 if Game.others.values().filter(func(x): return x.dead).is_empty() else 0
				break
			if Game.others.values().all(func(x): return x.dead): break
			var k := Game._turn_key()
			if Game.table.active == Game.pid and not played.has(k):
				# un jugador normal: tierra, lo que pueda, y ataca con la mitad
				played[k] = true; Game.untap_all(); Game.draw_cards(1); Game.set_phase(3); var lands: int = Game.me.zones.bf.filter(func(c): return Cards.is_type(c.s, "Land")).size()
				for h in Game.me.zones.hand.duplicate():
					if Cards.is_type(h.s, "Land"): Game.move([h.u], "bf"); lands += 1; break
				var mana: int = lands + Game.me.zones.bf.filter(func(c): return Combat.text(c).contains(": add") and not Cards.is_type(c.s, "Land")).size()
				var hs: Array = Game.me.zones.hand.filter(func(c): return Game.default_row(c) != 2); hs.sort_custom(func(a, b): return Cards.db[a.s].cmc > Cards.db[b.s].cmc)
				for h in hs:
					if Cards.db[h.s].cmc <= mana and not Cards.is_type(h.s, "Instant"): mana -= int(Cards.db[h.s].cmc); Game.move([h.u], "gy" if Cards.is_type(h.s, "Sorcery") else "bf")
				Game.set_phase(6); Game.pass_turn()
		Game.leave_room(); main.home(); await get_tree().create_timer(.2).timeout
	print("AGRESION partidas ", games, " ataques ", all, " al jugador ", got, " = ", snappedf(float(got) / maxf(1, all), 0.01), " reparto justo ", snappedf(fair / maxf(1, all), 0.01), " primero en caer ", out); print("FIN"); get_tree().quit()
