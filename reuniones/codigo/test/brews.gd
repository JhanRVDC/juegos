extends Node
func _ready():
	await get_tree().create_timer(.5).timeout
	Game.profile.cards = "en"; var main = get_parent()
	var list := ["Atraxa, Praetors' Voice", "Krenko, Mob Boss", "Edgar Markov", "Meren of Clan Nel Toth", "Talrand, Sky Summoner", "Light-Paws, Emperor's Voice", "Chulane, Teller of Tales", "Omnath, Locus of Creation", "The Ur-Dragon", "Muldrotha, the Gravetide", "Kess, Dissident Mage", "Giada, Font of Hope", "Prosper, Tome-Bound", "Lathril, Blade of the Elves", "Winota, Joiner of Forces", "Karn, Legacy Reforged", "Yuriko, the Tiger's Shadow", "Syr Konrad, the Grim", "Sythis, Harvest's Hand", "Isshin, Two Heavens as One"]
	var from := int(OS.get_environment("FROM")); var bad := 0; var made := []
	for i in range(from, mini(from + 5, list.size())):
		var k = Cards.add(await Cards.api("/cards/named?exact=" + list[i].uri_encode())); var info = await Brew.styles(k)
		var b: int = 1 + i % 5; var st: String = info.styles[i % mini(3, info.styles.size())].tag if info.styles.size() > 0 else ""
		var res = await Brew.build([{"id": k.id, "n": k.n, "q": 1, "cmd": true}], st, b, info, [], func(_t): pass)
		if res.has("error"): print("FAIL ", list[i], res.error); continue
		var m := Level.measure({"cards": res.cards}); var ck := Cards.check(res.cards); var s: Dictionary = m.stats
		var on: int = res.cards.filter(func(c): return st != "" and Combat.rx(Brew.STYLES[st][2]).search((Combat.text({"s": c.id}) + " " + Cards.db[c.id].type).to_lower())).size()
		var good: bool = ck.is_empty() and m.b <= b and s.tierras >= 30 and s.tierras <= 40 and s.mana >= 6 and s.robo >= 6 and s.quitar >= 5 and s.curva < 4.6
		print("OK   " if good else "FAIL ", list[i], " | ", Brew.style_name(st), " | pedido ", b, " sale ", m.b, " | del estilo: ", on, " | ", Level.stats_line(m), " ", ck)
		made.append({"name": list[i], "deck": {"name": list[i], "cards": res.cards}, "b": b})
	# ahora que jueguen: el mazo creado contra uno público del mismo bracket
	var won := 0; var played := 0
	for x in made:
		for g in 2:
			var riv: Dictionary = await Cards.rival_deck(x.b, func(_t): pass, [])
			if riv.is_empty(): continue
			main.start_solo(Cards.list_decks()[0] if Cards.list_decks().size() > 0 else x.deck, [{"name": "Creado", "deck": x.deck}, {"name": "Publico", "deck": riv}], x.b, 0.02)
			var t0 := Time.get_ticks_msec(); var out := false
			while Time.get_ticks_msec() - t0 < 60000:
				await get_tree().process_frame
				if main.kind != "table" or not Game.in_game(): continue
				if not out: out = true; Game.concede()
				var alive: Array = Game.others.keys().filter(func(p): return not Game.others[p].dead)
				if Game.others.size() == 2 and alive.size() < 2:
					played += 1
					if alive.size() == 1 and Game.others[alive[0]].name == "Creado": won += 1
					break
			Game.leave_room(); main.home(); await get_tree().create_timer(.2).timeout
	print("PARTIDAS: el creado gana ", won, " de ", played); print("FIN"); get_tree().quit()
