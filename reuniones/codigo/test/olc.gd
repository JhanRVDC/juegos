extends "res://test/ola.gd"
func use(c, eff := ""):
	var r := Resolver.new(t); t.add_child(r); await r.run(c, eff if eff != "" else Watch.triggers(c)[0].eff); await w(.6); r.queue_free()
func _ready():
	await w(1); main = get_parent(); await decks(); Lang.use("es"); var ds := Cards.list_decks(); Game.profile["mode"] = "auto"; main.start_solo(ds[0], [{"name": "Rufo", "deck": ds[1]}], 3, 5.0); await w(3); Net.paused = true; t = main.screen; Game.set_me({"kept": Game.me.gid}); shut(); Game.set_table({"active": Game.pid, "on": true}); await turn(5); Net.paused = false
	var foe: String = Game.others.keys()[0]; var bot = (Net.peers.values() if Net.peers is Dictionary else Net.peers).filter(func(b): return b.pid == foe)[0]; bot.busy = true; t._auto_key = Game._turn_key(); Purse.other = true
	var give := func(n: String): var k = Cards.add(await Cards.api("/cards/named?exact=" + n.uri_encode())); var c := {"u": bot._uid(), "s": k.id, "n": k.n, "o": bot.pid, "t": false, "r": 0}; c["r"] = bot.default_row(c); bot.me.zones.bf.append(c); bot._commit(); bot._flush(); await w(.5); return c
	Game.set_table({"phase": 3})
	# precio encarecido, Defense Grid
	var bolt = await add("Lightning Bolt", "hand"); var bear = await add("Grizzly Bears", "hand"); var p0: int = Purse.price(bolt, "hand").gen; var th = await give.call("Thalia, Guardian of Thraben"); ok(Purse.price(bolt, "hand").gen == p0 + 1 and Purse.price(bear, "hand").gen == 1, "Thalia encarece el Rayo y no los Osos"); await give.call("Defense Grid"); ok(Purse.price(bolt, "hand").gen == p0 + 1, "Defense Grid en mi turno no"); bot.me.zones.bf = []; bot._commit(); bot._flush(); await w(.4)
	# echo y mantenimiento acumulativo
	var ka = await add("Karmic Guide"); print("  ECHO ", Watch.triggers(ka).map(func(q): return q.eff)); use(ka, "@echo"); await w(.8); await shot("lc1"); await shot("lc1"); await press("No: se sacrifica"); await w(.8); ok(Game.find(ka.u)[0] == "gy", "Karmic Guide sin pagar: %s" % Game.find(ka.u)[0])
	shut(); var gl = await add("Glacial Chasm"); var lf := int(Game.me.life); use(gl, "@cumul"); await w(.8); await press("Pagar"); await w(.8); ok(int(Game.me.life) == lf - 2 and Game.find(gl.u)[0] == "bf", "Glacial Chasm paga %d" % (lf - int(Game.me.life))); Game.move([gl.u], "ex")
	# Oráculo
	shut(); var lib: Array = Game.me.zones.lib; Game.me.zones.lib = lib.slice(0, 1); var ora = await add("Thassa's Oracle"); use(ora); await w(1.2); await shot("lc2"); print("  ORACULO ", boxes().size()); await press("Ya está"); await w(1); await shot("lc3"); Game.me.zones.lib = lib; Game._commit(); shut()
	# Dauthi
	shut(); var dv = await add("Dauthi Voidwalker"); var fb = await give.call("Grizzly Bears"); ok(Extra.void_by(bot), "el bot ve al Dauthi"); print("  A EXILIO ", Extra.to_exile(bot))
	# prestar habilidad con comillas
	var os = await add("Grizzly Bears"); use(dv, "target creature you control gains \"when this creature dies, draw a card.\" until end of turn"); await w(.8); await choose("Grizzly Bears"); await w(.6); print("  PRESTADA ", Watch.triggers(Game.find(os.u)[2]).map(func(q): return q.eff))
	# quitar indestructible
	await give.call("Darksteel Colossus"); await w(.3); use(dv, "permanents your opponents control lose hexproof and indestructible until end of turn"); await w(1); ok(bot.me.zones.bf.any(func(c): return c.n.begins_with("Darksteel") and not Combat.has(c, "indestructible")), "pierde indestructible")
	# no atacar, y Crawlspace
	shut(); await give.call("Crawlspace"); var a3: Array = []; for i in 3: a3.append((await add("Grizzly Bears")).u)
	t.strike(a3, foe); await w(.6); ok(Game.me.zones.bf.filter(func(c): return c.has("atk")).size() == 2, "Crawlspace: atacan %d" % Game.me.zones.bf.filter(func(c): return c.has("atk")).size()); Game.edit(a3, func(c): c.erase("atk"); c.t = false); Game.set_table({"phase": 3})
	Game.obey({"act": "noatk", "you": ""}); t.strike(a3, foe); await w(.5); ok(not Game.me.zones.bf.any(func(c): return c.has("atk")), "Orim's Chant: nadie ataca"); Game.me.erase("noatk"); var wall = await add("Wall of Omens"); t.strike([wall.u], foe); await w(.4); ok(not Game.find(wall.u)[2].has("atk"), "un defensor no ataca")
	# intercambio
	shut(); bot.me.zones.bf = []; bot._commit(); bot._flush(); await w(.4); var gd = await add("Gilded Drake"); await give.call("Serra Angel"); use(gd); await w(1); await choose("Serra Angel"); await w(1.5); ok(Game.me.zones.bf.any(func(c): return c.n == "Serra Angel") and bot.me.zones.bf.any(func(c): return c.n == "Gilded Drake"), "Gilded Drake se cambia por el Ángel")
	# contadores
	shut(); var c1 = await add("Grizzly Bears"); Game.counter([c1.u], "+1/+1", 3); use(c1, "move all counters from ~ onto target creature"); await w(.8); await choose("Wall of Omens"); await w(.6); ok(int(Game.find(wall.u)[2].get("c", {}).get("+1/+1", 0)) == 3, "mueve 3 contadores: %s" % [Game.find(wall.u)[2].get("c", {})])
	# Forbidden Orchard
	shut(); var fo = await add("Forbidden Orchard"); Watch.pend.clear(); Purse.tapped(Game.find(fo.u)[2]); await w(1); await shot("lc4"); print("  ORCHARD ", Watch.pend.size(), " ", bot.me.zones.bf.map(func(c): return c.n)); shut()
	# aniquilador
	var kz = await add("Kozilek, Butcher of Truth"); print("  KOZI ", Watch.triggers(kz).map(func(q): return q.eff))
	var tip = await add("Trouble in Pairs"); print("  TIP ", Watch.triggers(tip).map(func(q): return [q.evs, q.eff])); var sr = await add("Sram, Senior Edificer"); print("  SRAM ", Watch.triggers(sr).map(func(q): return [q.evs[0].f.types, q.evs[0].f.sub, q.eff]))
	# Blightsteel
	var bl = await add("Blightsteel Colossus"); Game.move([bl.u], "gy"); ok(Game.find(bl.u)[0] == "lib", "Blightsteel a %s" % Game.find(bl.u)[0])
	# comandante con mejora, otras condiciones
	var bp = await add("Bastion Protector"); Game.edit([c1.u], func(c): c["cm"] = true); await w(.2); ok(Combat.pt(Game.find(c1.u)[2]) == Vector2i(4, 4), "Bastion Protector: %s" % Combat.pt(Game.find(c1.u)[2])); Game.edit([c1.u], func(c): c.erase("cm"))
	# equipo que da myriad / prowess
	var ws = await add("Wizard's Staff"); Game.attach([ws.u], c1.u); await w(.2); print("  STAFF ", Watch.triggers(Game.find(c1.u)[2]).map(func(q): return q.eff))
	# "a no ser que"
	for n in ["Chart a Course", "Anthropological Mission", "Gifts Ungiven", "Exhume", "Winds of Abandon", "Mount Doom", "Fire Covenant", "Torment of Hailfire"]:
		var k = await add(n, "hand"); print("  ", n, " ", Explain.card(k).filter(func(x): return x[2] != "").map(func(x): return [x[2], x[3].left(70)]))
	await shot("lc5"); print("FIN"); get_tree().quit()
