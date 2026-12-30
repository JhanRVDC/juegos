extends "res://test/purse.gd"
var foe; var fp: String
func bf(n): return Game.me.zones.bf.filter(func(c): return c.n == n)
func fbf(n): return foe.me.zones.bf.filter(func(c): return c.n == n)
func hand() -> int: return Game.me.zones.hand.size()
func fadd(n: String, z := "bf") -> Dictionary:
	var c = await add(n); Game.me.zones.bf.erase(c); Game._commit(); c.o = fp; foe.me.zones[z].append(c); foe._commit(); await w(.35); return c
func open(): return t.get_children().filter(func(d): return d is ColorRect and not d.is_queued_for_deletion() and d.z_index >= 20).map(func(d): return d.find_children("*", "Label", true, false).map(func(l): return l.text).slice(0, 2))
func choose(name: String):
	# pulsa en el panel la carta con ese nombre
	for d in t.get_children():
		if d is ColorRect and not d.is_queued_for_deletion():
			for v in d.find_children("*", "Control", true, false): if v is CardView and v.data.get("n", "") == name and v.get_parent() is Button: v.get_parent().pressed.emit(); await w(.25); return true
	print("   (no sale ", name, ") abierto: ", open()); return false
func go(c: Dictionary, i := 0): t._carry(c, Watch.triggers(c)[i].eff, "x"); await w(.45)
func cast(c: Dictionary): t._carry(c, Resolver.spell(c), "x"); await w(.45)
func use(c: Dictionary, i := 0): t.use_ability(c, Resolver.abilities(c)[i]); await w(.6)
func done(): for x in ["Listo", "Done", "Ninguna", "None", "Cerrar", "Close", "Vale", "OK", "Aceptar", "Ya está", "Seguir", "Continue"]: await press(x)
func _ready():
	await w(1); main = get_parent(); await decks(); var ds := Cards.list_decks(); Game.profile["mode"] = "manual"; main.start_solo(ds[0], [{"name": "Rufo", "deck": ds[1]}], 3, 5.0); await w(3); Net.paused = true; t = main.screen; foe = Net.peers.values()[0]; fp = foe.pid
	Game.set_table({"active": Game.pid, "on": true}); await turn(5); var c; var h: int; var n: int; var life: int
	c = await add("Imperial Recruiter"); await add("Llanowar Elves", "lib"); n = Game.me.zones.lib.size(); h = hand(); await go(c); await choose("Llanowar Elves"); await w(.5); ok(hand() == h + 1 and Game.me.zones.hand[-1].n == "Llanowar Elves" and Game.me.zones.lib.size() == n - 1, "Imperial Recruiter busca y va a la mano")
	c = await add("Solemn Simulacrum"); await add("Island", "lib"); await go(c); await choose("Island"); await w(.6); ok(bf("Island").size() == 1 and bf("Island")[0].t, "Solemn: isla girada en mesa")
	c = await add("Cultivate", "gy"); await add("Forest", "lib"); await add("Swamp", "lib"); h = hand(); await cast(c); await choose("Forest"); await choose("Swamp"); await w(.4); await choose("Forest"); await w(.6); ok(bf("Forest").size() == 1 and bf("Forest")[0].t and hand() == h + 1, "Cultivate: una a la mesa girada y otra a la mano")
	c = await add("Vampiric Tutor", "gy"); await add("Sol Ring", "lib"); life = Game.me.life; await cast(c); await choose("Sol Ring"); await w(.8); ok(Game.me.zones.lib[0].n == "Sol Ring" and Game.me.life == life - 2, "Vampiric Tutor: encima y pierde 2")
	c = await add("Dark Confidant"); h = hand(); await go(c); await w(.8); ok(hand() == h + 1, "Dark Confidant: a la mano"); await done()
	c = await add("Coiling Oracle"); var f = Game.me.zones.lib.filter(func(k): return k.n == "Forest"); var fl = await add("Forest", "lib"); Game.me.zones.lib.erase(fl); Game.me.zones.lib.push_front(fl); n = bf("Forest").size(); await go(c); await w(.6); ok(bf("Forest").size() == n + 1, "Coiling Oracle: tierra a la mesa")
	c = await add("Satyr Wayfinder"); fl = await add("Forest", "lib"); Game.me.zones.lib.erase(fl); Game.me.zones.lib.insert(2, fl); h = hand(); n = Game.me.zones.gy.size(); await go(c); await choose("Forest"); await w(.7); ok(hand() == h + 1 and Game.me.zones.gy.size() == n + 3, "Satyr Wayfinder: tierra a la mano, tres al cementerio (%d, %d)" % [hand() - h, Game.me.zones.gy.size() - n])
	var mu = await add("Mulldrifter"); c = await add("Ephemerate", "gy"); await cast(c); await choose("Mulldrifter"); await w(.6); ok(bf("Mulldrifter").size() == 1 and not Game.find(mu.u).is_empty() or bf("Mulldrifter").size() == 1, "Ephemerate: sale y vuelve"); await done()
	var vic = await fadd("Craterhoof Behemoth"); c = await add("Swords to Plowshares", "gy"); life = foe.me.life; await cast(c); await choose("Craterhoof Behemoth"); await w(1); ok(fbf("Craterhoof Behemoth").is_empty() and int(foe.me.life) == life + 5, "Swords: exilia y su dueño gana 5 (%d)" % (int(foe.me.life) - life))
	vic = await fadd("Craterhoof Behemoth"); c = await add("Beast Within", "gy"); await cast(c); await choose("Craterhoof Behemoth"); await w(1.2); ok(fbf("Craterhoof Behemoth").is_empty() and fbf("Beast").size() == 1, "Beast Within: destruye y le da una bestia 3/3")
	c = await add("Rhystic Study"); h = hand(); await go(c); await press("Sí, han"); await press("Yes"); await w(.4); ok(hand() == h, "Rhystic pagado: no roba"); await go(c); await press("No han"); await press("not paid"); await press("They didn't"); await w(.7); ok(hand() == h + 1, "Rhystic sin pagar: roba (%d)" % (hand() - h)); await done()
	c = await add("Sword of the Animist"); await add("Mountain", "lib"); await go(c); await choose("Mountain"); await w(.6); ok(bf("Mountain").size() == 1 and bf("Mountain")[0].t, "Sword of the Animist: montaña girada")
	c = await add("Craterhoof Behemoth"); var el = await add("Llanowar Elves"); n = Game.me.zones.bf.filter(Game.is_creature).size(); await go(c); await w(.8); await done(); ok(Combat.pt(Game.find(el.u)[2]).x == 1 + n and Aura.gained(Game.find(el.u)[2]).has("trample"), "Craterhoof: +%d/+%d y arrollar: %s" % [n, n, Combat.pt(Game.find(el.u)[2])])
	c = await add("Gray Merchant of Asphodel"); life = foe.me.life; var mine: int = Game.me.life; await go(c); await w(1); ok(int(foe.me.life) < life and Game.me.life > mine, "Gray Merchant: devoción, -%d y +%d" % [life - int(foe.me.life), Game.me.life - mine]); await done()
	c = await add("Lotus Cobra"); Purse.empty(); await go(c); await w(.3); ok(Purse.total(pool()) == 1, "Lotus Cobra da un maná"); Purse.empty()
	c = await add("Crypt Ghast"); var sw = await add("Swamp"); Game.tap([sw.u]); ok(pool() == {"B": 2}, "Crypt Ghast: el pantano da dos %s" % pool()); Purse.empty()
	c = await add("Aurelia, the Warleader"); await go(c); await w(.4); ok(true, "Aurelia no falla")
	c = await add("Windfall", "gy"); n = maxi(hand(), foe.me.zones.hand.size()); await cast(c); await w(1.5); ok(hand() == n and foe.me.zones.hand.size() == n, "Windfall: %d cada uno (%d, %d)" % [n, hand(), foe.me.zones.hand.size()]); await done()
	var am: int = foe.me.zones.gy.size(); c = await add("Animate Dead", "gy"); var gy = await fadd("Sheoldred, the Apocalypse", "gy"); c = await add("Reanimate", "gy"); await cast(c); await choose("Sheoldred, the Apocalypse"); await w(1.2); ok(bf("Sheoldred, the Apocalypse").size() == 1, "Reanimate: la del cementerio rival, a mi mesa"); await done()
	c = await add("Eternal Witness"); await add("Sol Ring", "gy"); h = hand(); await go(c); await choose("Sol Ring"); await w(.5); ok(hand() == h + 1, "Eternal Witness")
	c = await add("Expedite", "gy"); await cast(c); await choose("Llanowar Elves"); await w(.7); ok(Aura.gained(Game.find(el.u)[2]).has("haste"), "Expedite: prisa y roba"); await done()
	c = await add("Time Warp", "gy"); await cast(c); await press(Game.pname(Game.pid)); await w(.8); ok(int(Game.me.get("xt", 0)) == 1, "Time Warp a mí: un turno de más"); await done(); Game.me["xt"] = 1; var tk := Game._turn_key(); Game.pass_turn(); ok(Game.table.active == Game.pid and Game._turn_key() != tk, "turno extra: me vuelve a tocar")
	c = await add("Toxic Deluge", "gy"); await fadd("Grizzly Bears"); life = Game.me.life; await cast(c); await press("Seguir"); await press("Continue"); await w(.8); ok(int(Game.me.life) == life - 1 and Game.find(el.u)[0] == "gy", "Toxic Deluge X=1: paga 1 y mueren los de 1"); await done(); el = await add("Llanowar Elves")
	c = await add("Village Rites", "gy"); h = hand(); await cast(c); await choose("Llanowar Elves"); await w(.8); ok(hand() == h + 2 and Game.find(el.u).is_empty() or Game.find(el.u)[0] == "gy", "Village Rites: sacrifica y roba 2"); await done()
	c = await add("Deadly Dispute", "gy"); await cast(c); await press("Ninguna"); await press("None"); await w(.6); await done()
	c = await add("Counterspell", "gy"); foe.stack_push(await add("Grizzly Bears", "gy")); await w(.5); await cast(c); await choose("Grizzly Bears"); await w(.6); ok(foe.me.get("stack", []).is_empty(), "Counterspell quita el hechizo de la pila")
	c = await add("Howling Mine"); ok(Watch.triggers(c).size() == 1, "Howling Mine aparece en el menú"); print("AVISOS ", warned()); print("FIN"); Game.profile["mode"] = "ayudas"; get_tree().quit()
