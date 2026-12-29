extends Node
## Prueba de comportamiento: yo contra un rival simulado
var opp := "prival"
var bad := 0
func c(n: String) -> Dictionary:
	for id in Cards.db:
		if Cards.db[id].n == n: return {"u": Game._uid(), "s": id, "n": n, "o": Game.pid, "t": false}
	print("falta ", n); return {}
func start(bf: Array, hand := [], active := "") -> void:
	Game._blank(); Net.join("TESTTEST", Game.pid) if Net.room == "" else null
	Game.me.mode = "ayudas"; Game.me.gid = "g"
	for n in bf:
		var k := c(n); k["r"] = Game.default_row(k); Game.me.zones.bf.append(k)
	for n in hand: Game.me.zones.hand.append(c(n))
	for i in 20: Game.me.zones.lib.append(c("Forest"))
	Game.others = {opp: {"pid": opp, "name": "Rival", "life": 40, "dead": false, "gid": "g", "zones": {"bf": [], "gy": [], "ex": [], "cmd": []}}}
	Game.last_seen[opp] = Game.now()
	Game.table = {"v": 1, "by": "", "host": Game.pid, "on": true, "gid": "g", "order": [Game.pid, opp], "active": active if active else Game.pid, "phase": 0, "turn": 1}
	Watch.reset(); Watch.table_moved()
func al() -> Array:
	var o := []
	for z in ["bf", "gy"]:
		for k in Game.me.zones[z]:
			if Watch.missed(k.u).size(): o.append(k.n)
	return o
func u(n: String) -> String:
	for z in Game.me.zones:
		for k in Game.me.zones[z]:
			if k.n == n: return k.u
	return ""
func eq(a, b, t: String) -> void:
	if a != b: bad += 1
	print("OK   " if a == b else "FAIL ", t, "" if a == b else " -> %s" % [a])
func _ready() -> void:
	var names := ["Forest", "Phyrexian Arena", "Rhystic Study", "Impact Tremors", "Llanowar Elves", "Solemn Simulacrum", "Mulldrifter", "Beast Whisperer", "Avenger of Zendikar", "Soul Warden", "Blood Artist", "Toski, Bearer of Secrets", "Sheoldred, the Apocalypse", "Consecrated Sphinx", "Welcoming Vampire", "Adeline, Resplendent Cathar", "Braids, Arisen Nightmare", "Lightning Bolt", "Rancor", "Grizzly Bears", "Mayhem Devil", "Edgar Markov", "Bloodghast", "The Eldest Reborn", "Felidar Sovereign", "Monastery Swiftspear", "Howling Mine", "Aurelia, the Warleader", "Loyal Apprentice", "Treasure Map", "Archfiend of Ifnir", "Blossoming Sands", "Vampire Nighthawk", "Smothering Tithe", "Helm of the Host", "Puresteel Paladin", "Lightning Greaves", "Oath of Jace", "Obeka, Splitter of Seconds", "Yarok, the Desecrated", "Mr. House, President and CEO", "Paradox Haze", "Wizard Class", "Court of Ambition", "Torpor Orb", "Scute Swarm", "Ancient Copper Dragon", "Reckless Fireweaver"]
	var r := await Cards._collect(names.map(func(n): return {"name": n}))
	print(r.size(), " cartas")
	start(["Phyrexian Arena"]); Game.set_phase(1); eq(al(), [], "Arena: en el mantenimiento aún no avisa")
	Game.set_phase(2); eq(al(), ["Phyrexian Arena"], "Arena: olvidada, avisa al salir del mantenimiento")
	Game.draw_cards(1); eq(al(), ["Phyrexian Arena"], "Arena: el robo normal no la da por hecha")
	Game.draw_cards(1); eq(al(), [], "Arena: el segundo robo quita el aviso")
	start(["Phyrexian Arena"]); Game.set_phase(1); Game.draw_cards(1); Game.set_phase(2); Game.draw_cards(1); Game.set_phase(3); eq(al(), [], "Arena: bien hecha, sin aviso")
	start(["Phyrexian Arena"]); Game.draw_cards(1); Game.set_phase(3); eq(al(), ["Phyrexian Arena"], "Arena: salta a principal con un solo robo, avisa")
	start(["Phyrexian Arena"]); Game.draw_cards(2); Game.set_phase(3); eq(al(), [], "Arena: salta a principal con dos robos, sin aviso")
	start(["Phyrexian Arena"]); Game.set_phase(3); Game.set_phase(5); eq(al(), ["Phyrexian Arena"], "el aviso dura el turno")
	Game.pass_turn(); eq(al(), [], "y se va al pasar turno")
	start([], ["Mulldrifter", "Llanowar Elves"]); Game.set_phase(3); Game.move([u("Mulldrifter")], "bf"); eq(al(), [], "Mulldrifter: recién entrado no avisa")
	Game.move([u("Llanowar Elves")], "bf"); eq(al(), ["Mulldrifter"], "Mulldrifter: sigues jugando sin robar, avisa")
	Watch.dismiss(u("Mulldrifter")); eq(al(), [], "quitar el aviso")
	start([], ["Mulldrifter", "Llanowar Elves"]); Game.set_phase(3); Game.draw_cards(1); Game.move([u("Mulldrifter")], "bf"); Game.draw_cards(2); Game.move([u("Llanowar Elves")], "bf"); eq(al(), [], "Mulldrifter: robas, sin aviso")
	start(["Impact Tremors"], ["Llanowar Elves"]); Game.set_phase(3); Game.move([u("Llanowar Elves")], "bf"); Watch.happened(opp, {"e": "life", "n": -1}); Game.set_phase(4); eq(al(), [], "Impact Tremors: el rival baja vida, sin aviso")
	start(["Impact Tremors"], ["Llanowar Elves"]); Game.set_phase(3); Game.move([u("Llanowar Elves")], "bf"); Game.set_phase(4); eq(al(), ["Impact Tremors"], "Impact Tremors: nadie baja vida, avisa")
	Game.undo(); eq(al(), [], "deshacer no deja avisos sueltos")
	start(["Rhystic Study"], [], opp); Watch.happened(opp, {"e": "cast", "cards": [c("Llanowar Elves")]}); eq(al(), [], "Rhystic: aún a tiempo")
	Watch.happened(opp, {"e": "cast", "cards": [c("Lightning Bolt")]}); eq(al(), ["Rhystic Study"], "Rhystic: el rival sigue, avisa")
	start(["Rhystic Study"], [], opp); Watch.happened(opp, {"e": "cast", "cards": [c("Llanowar Elves")]}); Game.draw_cards(1); Watch.happened(opp, {"e": "cast", "cards": [c("Lightning Bolt")]}); Game.draw_cards(1); Game._merge_table(Game.table.merged({"v": 9, "phase": 4}, true)); eq(al(), [], "Rhystic: robas las dos, sin aviso")
	start(["Beast Whisperer"], ["Lightning Bolt", "Llanowar Elves", "Forest"]); Game.set_phase(3); Game.draw_cards(1); Game.move([u("Lightning Bolt")], "gy", {"spell": true, "quiet": true}); Game.sig({"e": "cast", "cards": [c("Lightning Bolt")]}); Game.set_phase(4); eq(al(), [], "Beast Whisperer: un instantáneo no la dispara")
	Game.move([u("Llanowar Elves")], "bf"); Game.set_phase(5); eq(al(), ["Beast Whisperer"], "Beast Whisperer: criatura sin robar, avisa")
	start(["Avenger of Zendikar"], ["Forest"]); Game.set_phase(3); Game.move([u("Forest")], "bf"); Game.counter([u("Avenger of Zendikar")], "+1/+1", 1); Game.set_phase(4); eq(al(), [], "landfall hecho, sin aviso")
	start(["Solemn Simulacrum"]); Game.set_phase(3); Game.move([u("Solemn Simulacrum")], "gy"); Game.set_phase(4); eq(al(), ["Solemn Simulacrum"], "Solemn muere sin robar: avisa en el cementerio")
	start(["Toski, Bearer of Secrets", "Grizzly Bears"]); Game.set_phase(4); Game.attack([u("Grizzly Bears")], opp); Watch.happened(opp, {"e": "life", "n": -2}); Game.set_phase(5); eq(al(), ["Toski, Bearer of Secrets"], "Toski: daño de combate sin robar, avisa")
	start(["Toski, Bearer of Secrets", "Grizzly Bears"]); Game.set_phase(4); Game.attack([u("Grizzly Bears")], opp); Game.set_phase(5); eq(al(), [], "Toski: bloqueada, sin aviso")
	start(["Braids, Arisen Nightmare"]); Game.set_phase(5); Game.pass_turn(); eq(al(), ["Braids, Arisen Nightmare"], "paso final saltado: avisa durante el turno siguiente")
	start(["Soul Warden"], [], opp); Watch.happened(opp, {"e": "enter", "cards": [c("Grizzly Bears")]}); Game._merge_table(Game.table.merged({"v": 9, "phase": 4}, true)); eq(al(), ["Soul Warden"], "Soul Warden: entra criatura rival, avisa")
	Game.set_life(41); eq(al(), [], "Soul Warden: ganas vida, se quita")
	start(["Adeline, Resplendent Cathar"]); Game.set_phase(4); Game.attack([u("Adeline, Resplendent Cathar")], opp); Game.add_token("", "Humano", 1, {"type": "Criatura", "p": "1", "t": "1"}); Game.set_phase(5); eq(al(), [], "Adeline: creas la ficha, sin aviso")
	# --- interacciones
	start(["Blood Artist", "Grizzly Bears", "Llanowar Elves"]); Game.set_phase(3); Game.move([u("Blood Artist"), u("Grizzly Bears"), u("Llanowar Elves")], "gy"); Game.set_phase(4); eq(al(), ["Blood Artist"], "barrido: Blood Artist muere con los demás y aun así avisa")
	start(["Adeline, Resplendent Cathar", "Grizzly Bears"]); Game.set_phase(4); Game.attack([u("Adeline, Resplendent Cathar")], opp); Game.attack([u("Grizzly Bears")], opp); eq(al(), [], "atacar de uno en uno no da un aviso falso")
	Game.set_phase(5); eq(al(), ["Adeline, Resplendent Cathar"], "y si no creas la ficha, avisa")
	start([], ["Mulldrifter"]); Game.set_phase(3); Game.move([u("Mulldrifter")], "bf"); Game.draw_cards(1); Game.draw_cards(1); Game.draw_cards(1); Game.set_phase(4); eq(al(), [], "Mulldrifter: robar de una en una vale")
	start([], ["Mulldrifter"]); Game.set_phase(2); Game.draw_cards(1); Game.set_phase(3); Game.move([u("Mulldrifter")], "bf"); Game.draw_cards(1); Game.set_phase(4); eq(al(), ["Mulldrifter"], "Mulldrifter: robas solo una de dos, avisa")
	start(["Mayhem Devil", "Grizzly Bears"]); Game.set_phase(3); Game.move([u("Grizzly Bears")], "gy", {"sac": true}); Game.set_phase(4); eq(al(), ["Mayhem Devil"], "sacrificar dispara Mayhem Devil")
	start(["Mayhem Devil", "Grizzly Bears"]); Game.set_phase(3); Game.move([u("Grizzly Bears")], "gy"); Game.set_phase(4); eq(al(), [], "morir sin sacrificio, no")
	start(["Mayhem Devil"]); Game.set_phase(3); Watch.happened(opp, {"e": "sac", "cards": [c("Grizzly Bears")]}); Game.set_phase(4); eq(al(), ["Mayhem Devil"], "el rival sacrifica, también")
	start([], ["Vampire Nighthawk"]); var ed := c("Edgar Markov"); ed["cm"] = true; Game.me.zones.cmd.append(ed); Game.set_phase(3); Game.move([u("Vampire Nighthawk")], "bf"); Game.set_phase(4); eq(Watch.missed(ed.u).size(), 1, "eminencia: Edgar avisa desde la zona de mando")
	start([], ["Forest"]); Game.me.zones.gy.append(c("Bloodghast")); Game.set_phase(3); Game.move([u("Forest")], "bf"); Game.set_phase(4); eq(al(), ["Bloodghast"], "Bloodghast avisa desde el cementerio")
	start(["Bloodghast"], ["Forest"]); Game.set_phase(3); Game.move([u("Forest")], "bf"); Game.set_phase(4); eq(al(), [], "Bloodghast en mesa no avisa")
	start(["The Eldest Reborn"]); Game.set_phase(3); Game.set_phase(4); eq(al(), ["The Eldest Reborn"], "saga: se olvida el capítulo")
	start(["The Eldest Reborn"]); Game.set_phase(3); Game.counter([u("The Eldest Reborn")], "capítulo", 1); Game.set_phase(4); eq(al(), [], "saga: capítulo puesto")
	start(["Felidar Sovereign"]); Game.me.life = 30; Game.set_phase(1); Game.set_phase(2); eq(al(), [], "Felidar Sovereign: con 30 vidas no avisa")
	start(["Felidar Sovereign"]); Game.me.life = 41; Game.set_phase(1); Game.set_phase(2); eq(al(), ["Felidar Sovereign"], "Felidar Sovereign: con 41 vidas ganas, avisa")
	start(["Monastery Swiftspear"], ["Lightning Bolt"]); Game.set_phase(3); Game.sig({"e": "cast", "cards": [c("Lightning Bolt")]}); Game.set_phase(4); eq(al(), ["Monastery Swiftspear"], "destreza olvidada")
	start(["Monastery Swiftspear"]); Game.set_phase(3); Game.sig({"e": "cast", "cards": [c("Lightning Bolt")]}); Game.pump([u("Monastery Swiftspear")], 1, 1); Game.set_phase(4); eq(al(), [], "destreza puesta"); eq(Watch.power(Game.find(u("Monastery Swiftspear"))[2]), 2, "fuerza 2 este turno")
	Game.pass_turn(); eq(Watch.power(Game.find(u("Monastery Swiftspear"))[2]), 1, "y vuelve a 1 al pasar")
	start(["Howling Mine"], [], opp); Game._merge_table(Game.table.merged({"v": 9, "phase": 4}, true)); eq(al(), [], "Howling Mine: el robo es del rival, no te avisa")
	start(["Loyal Apprentice"]); Game.set_phase(4); Game.set_phase(5); eq(al(), [], "Loyal Apprentice: sin comandante en mesa no avisa")
	start(["Grizzly Bears", "Helm of the Host"]); Game.set_phase(4); Game.add_token("", "x", 1, {"type": "Criatura", "p": "1", "t": "1"}); Game.attack([u("Grizzly Bears")], opp); Game.set_phase(5); eq(al(), [], "combate normal"); Game.set_phase(4); Game.set_phase(5); eq(al(), ["Helm of the Host"], "combate extra: vuelve a disparar")
	start([]); Game.me.monarch = true; Game.set_phase(5); Game.pass_turn(); eq(Watch.missed(Watch.MONARCH).size(), 1, "monarca sin robar")
	start([]); Game.me.monarch = true; Game.set_phase(6); Game.draw_cards(2); Game.pass_turn(); eq(Watch.missed(Watch.MONARCH).size(), 0, "monarca robado")
	start(["Smothering Tithe"], [], opp); Game._merge_table(Game.table.merged({"v": 9, "phase": 2}, true)); Watch.happened(opp, {"e": "draw", "n": 1}); Game._merge_table(Game.table.merged({"v": 10, "phase": 3}, true)); eq(al(), ["Smothering Tithe"], "Smothering Tithe: el rival roba y no haces nada")
	start(["Puresteel Paladin"], ["Lightning Greaves"]); Game.set_phase(3); Game.attach([u("Lightning Greaves")], u("Puresteel Paladin")); Game.set_phase(4); eq(al(), ["Puresteel Paladin"], "equipo soltado encima también cuenta como entrar")
	start(["Archfiend of Ifnir"], ["Grizzly Bears"]); Game.set_phase(3); Game.cycle(u("Grizzly Bears")); Game.set_phase(4); eq(al(), ["Archfiend of Ifnir"], "ciclar")
	# --- mazos de jhan
	start(["Yarok, the Desecrated"], ["Mulldrifter"]); Game.set_phase(3); Game.move([u("Mulldrifter")], "bf"); Game.draw_cards(2); Game.set_phase(4); eq(al(), ["Mulldrifter"], "Yarok: Mulldrifter son cuatro cartas, robas dos y avisa")
	start(["Yarok, the Desecrated"], ["Mulldrifter"]); Game.set_phase(3); Game.move([u("Mulldrifter")], "bf"); Game.draw_cards(2); Game.draw_cards(2); Game.set_phase(4); eq(al(), [], "Yarok: robas las cuatro")
	start(["Torpor Orb"], ["Mulldrifter"]); Game.set_phase(3); Game.move([u("Mulldrifter")], "bf"); Game.set_phase(4); eq(al(), [], "Torpor Orb: no hay trigger")
	start(["Obeka, Splitter of Seconds", "Phyrexian Arena"]); Game.set_phase(1); Game.draw_cards(1); Game.set_phase(2); Game.draw_cards(1); Game.set_phase(3); Game.set_phase(4); Game.attack([u("Obeka, Splitter of Seconds")], opp); Watch.happened(opp, {"e": "life", "n": -2}); Game.set_phase(5); eq(al(), ["Obeka, Splitter of Seconds"], "Obeka pega y olvidas los mantenimientos")
	Game.set_phase(1); eq(al(), [], "Obeka: haces el mantenimiento extra"); Game.set_phase(1); eq(al(), ["Phyrexian Arena"], "Arena vuelve a dispararse y la olvidas")
	Game.draw_cards(1); eq(al(), [], "la haces tarde y se quita"); Game.draw_cards(1); Game.set_phase(5); eq(al(), [], "segundo mantenimiento bien hecho")
	Game.set_phase(6); eq(al(), [], "seguir desde ahí no repite fases")
	start(["Mr. House, President and CEO"]); Game.set_phase(3); Game.sig({"e": "roll", "v": [3], "s": 6}); Game.set_phase(4); eq(al(), [], "Mr. House: un 3 no hace nada")
	Game.sig({"e": "roll", "v": [2, 5], "s": 6}); Game.set_phase(5); eq(al(), ["Mr. House, President and CEO"], "Mr. House: un 5 sin hacer robot, avisa")
	start(["Paradox Haze"]); Game.set_phase(1); Game.set_phase(2); eq(al(), ["Paradox Haze"], "Paradox Haze olvidado")
	start(["Paradox Haze"]); Game.set_phase(1); Game.set_phase(1); Game.set_phase(2); eq(al(), [], "Paradox Haze hecho")
	start(["Wizard Class"]); Game.set_phase(3); Game.find(u("Wizard Class"))[2]["c"] = {"nivel": 1}; Game.counter([u("Wizard Class")], "nivel", 1); Game.set_phase(4); eq(al(), ["Wizard Class"], "Wizard Class a nivel 2 sin robar")
	start(["Phyrexian Arena"]); Game.toggle_mode(); Game.set_phase(3); eq(al(), [], "mesa manual: nunca avisa")
	var life: int = Game.me.life
	eq([Game.me.zones.hand.size(), life], [0, 40], "nada roba ni cambia vidas solo")
	await fuzz()
	print("FALLOS ", bad); Net.room = ""; get_tree().quit()

func fuzz() -> void:
	var pop: Array = JSON.parse_string(FileAccess.get_file_as_string("/home/claude/t/" + OS.get_environment("POP"))).map(func(q): return q.n)
	var got := await Cards._collect(pop.map(func(n): return {"name": n}))
	var ids: Array = got.values().map(func(q): return q.n)
	print("azar con ", ids.size(), " cartas")
	var acts := 0; var alerts := 0
	for g in 60:
		seed(g + 1)
		var h := []
		for i in 25: h.append(ids.pick_random())
		start(h.slice(0, 8), h.slice(8))
		var own := func() -> int:
			var n := 0
			for z in Game.me.zones: n += Game.me.zones[z].filter(func(q): return not q.get("k", false)).size()
			return n
		var tot: int = own.call()
		for k in 120:
			acts += 1
			var all: Array = []
			for z in Game.me.zones:
				if z != "lib": all.append_array(Game.me.zones[z].map(func(q): return q.u))
			var bf: Array = Game.me.zones.bf.map(func(q): return q.u)
			var x: String = all.pick_random()
			var y: String = bf.pick_random() if bf.size() else x
			match randi() % 20:
				0, 1, 2: Game.set_phase(int(Game.table.phase) + 1) if Game.table.active == Game.pid else Game._merge_table(Game.table.merged({"v": int(Game.table.v) + 1, "phase": mini(6, int(Game.table.phase) + 1)}, true))
				3: if Game.table.active == Game.pid: Game.pass_turn()
				4: Game._merge_table(Game.table.merged({"v": int(Game.table.v) + 1, "active": Game.pid, "phase": 0, "turn": int(Game.table.turn) + 1}, true))
				5, 6, 7: if Game.me.zones.hand.size(): Game.move([Game.me.zones.hand.pick_random().u], "bf", {"cast": true})
				8: Game.move([x], ["bf", "hand", "lib", "gy", "ex", "cmd"].pick_random(), {"bottom": randi() % 2 == 0})
				9: Game.move(bf.slice(0, randi() % 5), "gy", {"sac": randi() % 2 == 0})
				10: Game.draw_cards(randi() % 3 + 1)
				11: Game.attach([x], y)
				12: Game.counter([y], ["+1/+1", "-1/-1", "carga"].pick_random(), [1, -1].pick_random())
				13: if bf.size(): Game.attack([y], opp)
				14: Watch.happened(opp, {"e": ["cast", "enter", "dies", "sac", "togy"].pick_random(), "cards": [c(ids.pick_random())]})
				15: Watch.happened(opp, {"e": "life", "n": [-3, 2].pick_random()})
				16: Game.undo()
				17: if bf.size() and Game.find(y).size(): Game.copy_card(Game.find(y)[2], randi() % 3 + 1)
				18: if bf.size(): Game.tap([y])
				19: Game.move([x], "bf", {"fd": true, "row": 0}); Game.pump([y], 1, 1)
			if own.call() != tot: bad += 1; print("FAIL se pierde una carta, partida ", g, " paso ", k); break
			for p in Watch.pend:
				if p.missed: alerts += 1; Watch.text_of(p)
			for p in [Game.pid]: Game.public_state()
	print("azar: ", acts, " acciones, media de avisos a la vista ", snappedf(alerts / float(acts), 0.1))
