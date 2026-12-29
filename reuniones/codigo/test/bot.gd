extends Node
## Solo para pruebas: no se incluye en el programa final.
const DECKS := {
 "ana": ["Atraxa", "Commander\n1 Atraxa, Praetors' Voice (2X2) 190\n\nDeck\n1x Sol Ring (CMR) 472 [Ramp]\n1 Arcane Signet\n1 Command Tower\n1 Evolving Wilds\n1 Swords to Plowshares\n1 Counterspell\n1 Cultivate\n1 Llanowar Elves\n1 Deepglow Skate\n1 Tezzeret's Gambit\n1 Lightning Greaves\n1 Rancor\n1 Delver of Secrets // Insectile Aberration\n1 Fire // Ice\n1 Avenger of Zendikar\n1 Karn Liberated\n1 Contagion Engine\n1 Doubling Season\n1 Wrath of God\n20 Forest\n20 Island\n20 Plains\n20 Swamp"],
 "beto": ["Krenko", "1 Krenko, Mob Boss *CMDR*\n1 Sol Ring\n1 Goblin Chieftain\n1 Goblin Matron\n1 Anillo solar\n1 Impact Tremors\n1 Skirk Prospector\n1 Goblin Warchief\n1 Siege-Gang Commander\n1 Lightning Bolt\n1 Blasphemous Act\n1 Swiftfoot Boots\n88 Mountain"],
 "carla": ["Meren", "1 Sakura-Tribe Elder\n1 Eternal Witness\n1 Sol Ring\n1 Reanimate\n1 Swiftfoot Boots\n1 Grave Titan\n1 Llanowar Elves\n1 Birds of Paradise\n46 Swamp\n45 Forest\n\nSideboard\n1 Meren of Clan Nel Toth"],
 "dani": ["Kiki", "Commander\n1 Edgar Markov\nDeck\n1 Sol Ring\n1 Blood Artist\n1 Vampire Nocturnus\n1 Nopecard de Prueba\n1 Path to Exile\n32 Swamp\n32 Mountain\n31 Plains"]}
var who := OS.get_environment("MESA_TEST")
var out := OS.get_environment("MESA_OUT")
var main: Node
func _ready() -> void:
	main = get_parent()
	if not who in ["ana", "imp"]: RenderingServer.render_loop_enabled = false
	run.call_deferred()
func w(t: float) -> void:
	await get_tree().create_timer(t).timeout
func shot(n: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + n + ".png")
func until(f: Callable, t := 150.0) -> bool:
	while t > 0:
		if f.call(): return true
		await w(0.2)
		t -= 0.2
	print(who, " TIMEOUT")
	return false
func ok(c: bool, t: String) -> void:
	print(("OK   " if c else "FAIL ") + who + " " + t)
func mouse(p: Vector2, btn := 0, down := false, dbl := false, mask := 0) -> void:
	var s := get_viewport().get_screen_transform()
	if btn:
		var e := InputEventMouseButton.new()
		e.button_index = btn; e.pressed = down; e.double_click = dbl
		e.position = s * p; e.global_position = e.position
		e.button_mask = mask
		Input.parse_input_event(e)
	else:
		var e := InputEventMouseMotion.new()
		e.position = s * p; e.global_position = e.position; e.button_mask = mask; e.relative = Vector2(5, 5)
		Input.parse_input_event(e)
	await w(0.06)
func drag(a: Vector2, b: Vector2) -> void:
	await mouse(a); await mouse(a, 1, true, false, 1)
	for i in 8: await mouse(a.lerp(b, (i + 1) / 8.0), 0, false, false, 1)
	await mouse(b, 1, false); await w(0.4)
func click(p: Vector2, b := 1, dbl := false) -> void:
	await mouse(p); await mouse(p, b, true, dbl, 1); await mouse(p, b, false); await w(0.3)
func mid(c: Control) -> Vector2:
	return c.get_global_transform() * (c.size / 2)
func clear_dialogs(t: Node) -> void:
	for c in t.get_children():
		if c is ColorRect and c != t.bar_bg: c.queue_free()
	await w(.2)
func to_hand(n: String) -> String:
	for c in Game.me.zones.lib + Game.me.zones.hand:
		if c.n.begins_with(n):
			Game.move([c.u], "hand", {"quiet": true})
			return c.u
	print("no está ", n); return ""
func run() -> void:
	await w(0.5)
	Game.profile.name = who.capitalize()
	Game.profile.mode = "manual" if who == "carla" else "ayudas"
	if who == "ana":
		main.home(); await w(0.3); await shot("1_portada")
	var r := await Cards.resolve(DECKS[who][1], "es" if who == "ana" else "en", func(_x): pass)
	if r.has("error"): print(who, r); return
	for c in r.cards:
		if c.cmd: print(who, " comandante: ", c.n)
	print(who, " no encontradas: ", r.missing, " avisos: ", Cards.check(r.cards))
	var d := {"name": DECKS[who][0], "cards": r.cards}
	Cards.save_deck(d)
	if who == "ana":
		main.home(); main.deck_editor(d, func(_x): pass); await w(6); await shot("2_mazo")
		main.home()
		await w(.2)
		for c in main.get_children():
			if c is ColorRect: c.queue_free()
		await w(1); await shot("3_portada_mazos")
	var cf := out + "/codigo"
	if who == "ana":
		Game.create_room()
		FileAccess.open(cf, FileAccess.WRITE).store_string(Net.room)
	else:
		await until(func(): return FileAccess.file_exists(cf))
		await w(0.3)
		Game.join_room(FileAccess.get_file_as_string(cf))
	main.lobby()
	Game.set_deck(d)
	await until(func(): return Game.others.size() == 3)
	ok(Game.others.size() == 3, "ve a los otros tres")
	if who == "ana": await w(4); await shot("4_sala")
	Game.set_me({"ready": true})
	if who == "ana":
		await until(func(): return Game.others.values().all(func(o): return o.ready))
		await w(1); Game.start_game()
	await until(func(): return Game.in_game() and Game.table.order.size() == 4 and Game.others.values().all(func(o): return o.gid == Game.table.gid))
	await w(1)
	ok(Game.me.zones.hand.size() == 7 and Game.others.values().all(func(o): return not o.zones.has("hand") and not o.zones.has("lib")), "7 cartas y manos ajenas ocultas")
	await call(who)
	print(who, " FIN"); await w(2); get_tree().quit()
func tb(): return main.screen
func lib_n() -> int: return Game.me.zones.lib.size()
func ana() -> void:
	Game.set_table({"active": Game.pid})
	var el := to_hand("Llanowar"); var fo := to_hand("Forest"); var ra := to_hand("Rancor"); var de := to_hand("Delver"); var de2 := to_hand("Sol Ring")
	await w(6)
	var t = tb(); var b = t.boards[Game.pid]
	await drag(mid(t.hand[fo]), b.global_position + Vector2(700, 40))
	ok(Game.find(fo)[0] == "bf" and Game.find(fo)[2].r == 2, "arrastrar tierra a la mesa")
	await click(mid(t.hand[el]), 1, true)
	await click(mid(t.hand[de]), 1, true)
	await click(mid(t.hand[de2]), 1, true)
	ok(Game.find(el)[0] == "bf", "doble clic juega")
	await click(mid(b.cards[fo]))
	ok(Game.find(fo)[2].t, "clic gira")
	await drag(mid(t.hand[ra]), mid(b.cards[el]))
	ok(Game.find(ra)[0] == "bf" and Game.find(ra)[2].get("a") == el, "aura anexada al soltarla encima")
	Game.edit([de], func(c): c["f"] = 1)
	Game.counter([el], "+1/+1", 2)
	for n in ["Avenger", "Karn", "Contagion", "Forest", "Forest", "Forest", "Island", "Swamp"]:
		Game.move([to_hand(n)], "bf")
	var cm: String = Game.me.zones.cmd[0].u
	Game.move([cm], "bf")
	Game.add_token(Cards.db[Game.find(Game.me.zones.bf.filter(func(c): return c.n.begins_with("Avenger"))[0].u)[2].s].tk[0].id, "Plant", 5)
	Game.set_phase(4)
	var beto := ""
	for p in Game.others:
		if Game.others[p].name == "Beto": beto = p
	Game.attack([cm], beto)
	Game.point(cm, beto)
	await w(7); 
	Game.point(cm, beto)
	await w(.5); await shot("5_mesa")
	await click(mid(b.cards[cm]), 2); await w(.4); await shot("6_menu")
	ok(t.get_children().any(func(c): return c is PopupMenu and c.visible and c.get_item_text(0) == "Enderezar"), "menú de carta girada")
	Input.action_press("ui_cancel"); Input.action_release("ui_cancel")
	for c in t.get_children():
		if c is PopupMenu: c.hide()
	Game.move([cm], "gy")
	Game.set_phase(5); await w(1)
	var bad: Array = Game.me.zones.bf.filter(func(c): return Watch.missed(c.u).size() > 0).map(func(c): return c.n)
	print("ana avisos: ", bad)
	ok(bad.has("Contagion Engine"), "avisa del trigger olvidado")
	var ce: String = Game.me.zones.bf.filter(func(c): return c.n == "Contagion Engine")[0].u
	await mouse(mid(b.cards[ce])); await w(.5); await shot("7_aviso")
	var v = b.cards[ce]
	await click(v.get_global_transform() * v._alert_at())
	print("ana clic ", Watch.missed(ce), " girada ", Game.find(ce)[2].t, " pos ", v._alert_at(), v.size, " raton ", v.get_local_mouse_position())
	ok(Watch.missed(ce).is_empty() and not Game.find(ce)[2].t, "clic en el ! quita el aviso sin girar")
	Game.move([to_hand("Fire")], "gy")
	Game.move([cm], "cmd"); Game.move([cm], "bf")
	ok(Game.me.tax.is_empty(), "el impuesto no se toca solo")
	Game.give(el, beto); var t0 := Time.get_ticks_msec()
	var got := await until(func(): return Game.others[beto].zones.bf.any(func(c): return c.u == el and c.o == Game.pid), 20.0)
	print("TARDA ", Time.get_ticks_msec() - t0, " ms")
	ok(got, "beto controla mi elfo")
	await until(func(): return Game.me.zones.gy.any(func(c): return c.u == el), 25)
	ok(Game.me.zones.gy.any(func(c): return c.u == el), "mi elfo vuelve a mi cementerio")
	var tp: Array = Game.me.zones.lib.slice(0, 3).map(func(c): return c.u); var tot: int = lib_n()
	t.peek(3, false); await w(2); await shot("15_scry"); await clear_dialogs(t)
	Game.peeked(Game.me.zones.lib.slice(0, 3), [tp[0]], false); ok(lib_n() == tot and Game.me.zones.lib[0].u == tp[1] and Game.me.zones.lib[-1].u == tp[0], "scry: una al fondo")
	Game.peeked(Game.me.zones.lib.slice(0, 2), [tp[1]], true); ok(lib_n() == tot - 1 and Game.me.zones.gy[-1].u == tp[1], "surveil: una al cementerio")
	Game.last_mv = 5; var before: int = lib_n(); t.dig("Cascada 5", func(k): return not t._land(k) and int(k.get("cmc", 0)) < 5); await w(1); await shot("17_cascada")
	var lb: Array = t.find_children("*", "Button", true, false).filter(func(q): return q.text == "Lanzarla"); lb[-1].pressed.emit(); await w(.4); ok(lib_n() == before - 1, "cascada lanza una y conserva el resto")
	var p0: Vector2i = Combat.pt(Game.find(cm)[2], []); Game.pump_fixed([cm], 1, 0); Game.pump([cm], 0, 2); Game.counter([cm], "+1/+0", 1)
	ok(Combat.pt(Game.find(cm)[2], []) == p0 + Vector2i(2, 2), "+1/+0 fijo, +0/+2 del turno y contador +1/+0")
	t._pump_ask([cm], true); await w(.3); await clear_dialogs(t); await w(.3); await shot("18_fuerza")
	Game.edit([cm], func(c): c.erase("tp")); ok(Combat.pt(Game.find(cm)[2], []) == p0 + Vector2i(2, 0), "lo fijo se queda al acabar el turno"); Game.counter([cm], "+1/+0", -1)
	var q0: Array = Aura.parse("creatures you control get +1/+1 and have vigilance.")
	ok(q0.size() == 1 and q0[0].p == 1 and q0[0].kw == ["vigilance"] and Aura.parse("other goblins you control get +1/+1 and have haste.")[0].need == ["goblin"] and Aura.parse("other elves you control get +1/+1.")[0].need == ["elf"], "lee himnos")
	ok(Aura.parse("whenever this attacks, creatures you control get +2/+2 until end of turn.").is_empty() and Aura.parse("creatures you control get +2/+2 until end of turn.").is_empty() and Aura.parse("each creature you control gets +1/+1 for each forest you control.").is_empty() and Aura.parse("you have no maximum hand size.").is_empty(), "no lee lo que no dura")
	ok(Aura.parse("equipped creature gets +2/+0 and has shroud and haste.")[0].kw == ["shroud", "haste"] and Aura.parse("creatures your opponents control get -2/-2.")[0].who == "foes", "lee equipos y rivales")
	var src: String = Game.me.zones.bf.filter(func(c): return not Game.is_creature(c))[0].u; var p1: Vector2i = Combat.pt(Game.find(cm)[2])
	var rv: Dictionary = Game.others[beto].zones.bf.filter(Game.is_creature)[0]; var r1: Vector2i = Combat.pt(rv)
	Game.set_fx(src, {"p": 1, "t": 0, "kw": ["trample"], "who": "all", "other": false, "need": []}); await w(.5)
	rv = Game.find_any(rv.u)[1]
	ok(Combat.pt(Game.find(cm)[2]) == p1 + Vector2i(1, 0) and Combat.has(Game.find(cm)[2], "trample") and Combat.pt(rv) == r1 + Vector2i(1, 0) and Combat.has(rv, "trample"), "efecto para toda la mesa, rivales incluidos"); await shot("19_efecto")
	t._fx_dialog(Game.find(src)[2]); await w(.6); await shot("20_efecto_panel"); await clear_dialogs(t)
	Game.grant([cm], 0, 0, ["haste"], false); Game.set_fx(src, {}); await w(.4)
	ok(Combat.pt(Game.find(cm)[2]) == p1 and Combat.has(Game.find(cm)[2], "haste") and not Combat.has(Game.find(cm)[2], "trample"), "al quitarlo se va; la prisa del turno queda")
	Game.edit([cm], func(c): c.erase("tk"))
	var d0: Vector2i = Combat.pt(Game.find(cm)[2]); Game.double_power([cm], true, false); ok(Combat.pt(Game.find(cm)[2]) == Vector2i(d0.x * 2, d0.y), "duplicar solo la fuerza")
	Game.double_power([cm], false, true); ok(Combat.pt(Game.find(cm)[2]) == d0 * 2, "duplicar solo la resistencia"); Game.edit([cm], func(c): c.erase("tp"))
	Game.counter([cm], "+1/+1", 3); Game.counter([cm], "carga", 2); Game.double_counters([cm], "+1/+1"); ok(int(Game.find(cm)[2].c["+1/+1"]) == 6 and int(Game.find(cm)[2].c.carga) == 2, "duplicar un tipo de contador")
	Game.double_counters([cm]); ok(int(Game.find(cm)[2].c["+1/+1"]) == 12 and int(Game.find(cm)[2].c.carga) == 4, "duplicar todos los contadores"); Game.edit([cm], func(c): c.c.erase("+1/+1"); c.c.erase("carga"))
	Game.counter([cm], "aturdimiento", 2); ok(int(Game.find(cm)[2].c.aturdimiento) == 2, "contador de cualquier tipo")
	t.browse(Game.pid, "lib", 0, true); await w(3); await shot("16_tierra"); await clear_dialogs(t)
	t.browse(Game.pid, "lib"); await w(4); await shot("8_buscar"); UI.close(t.browser.root.get_child(0).get_child(0).get_child(0))
	t.token_dialog(); await w(2); await shot("9_fichas")
	for c in t.get_children():
		if c is ColorRect and c != t.bar_bg: c.queue_free()
	t.focus_on(beto); await w(1); ok(t.boards[beto].low and not t.boards[Game.pid].low and t.boards[beto].size.x > 1000, "fijar la mesa de Beto en grande"); await shot("12_beto")
	Game.highlight(Game.others[beto].zones.bf[0].u); await w(.6); await shot("13_brillo")
	t.focus_on(""); await w(.3); ok(t.boards[Game.pid].low, "vuelve a seguir el turno"); t.help(); await w(.5); await shot("10_ayuda")
	for c in t.get_children():
		if c is ColorRect and c != t.bar_bg: c.queue_free()
	var turn0 := int(Game.table.turn)
	Game.pass_turn(); await w(1); ok(t.boards[Game.table.active].low, "la mesa grande pasa al siguiente"); await shot("14_turno_otro")
	t.focus_on(beto); var hc: String = to_hand("Forest"); await w(.8); await drag(mid(t.hand[hc]), mid(t.boards[Game.pid])); ok(Game.find(hc)[0] == "bf", "jugar en tu mesa pequeña"); t.focus_on("")
	await until(func(): return Game.table.active == Game.pid and int(Game.table.turn) > turn0, 120)
	ok(Game.me.zones.bf.any(func(c): return c.t), "nada se endereza solo")
	var l := lib_n(); Game.set_phase(2); ok(lib_n() == l, "nada se roba solo"); await w(3); await shot("11_final"); await w(4)
func beto() -> void:
	for n in ["Krenko", "Goblin Chieftain", "Goblin Warchief", "Impact", "Mountain", "Mountain", "Mountain", "Mountain"]:
		if n == "Krenko": Game.move([Game.me.zones.cmd[0].u], "bf")
		else: Game.move([to_hand(n)], "bf")
	await until(func(): return Game.me.zones.bf.any(func(c): return c.o != Game.pid), 200)
	await w(3)
	for c in Game.me.zones.bf:
		if c.o != Game.pid: Game.move([c.u], "gy"); break
	var u: String = Game.others[Game.table.active].cmds[0].u
	Game.commander_damage(u, 4); ok(int(Game.me.life) == 40, "el daño de comandante no toca las vidas"); Game.set_life(36)
	await turns()
func carla() -> void:
	for n in ["Sakura", "Grave Titan", "Swamp", "Forest", "Swamp"]: Game.move([to_hand(n)], "bf")
	Game.move([to_hand("Reanimate")], "gy")
	Game.tap([Game.me.zones.bf[2].u])
	await w(9)
	# corte de red y vuelta
	var ev := Game.ev_n
	for l in Net.links:
		if l.ws: l.ws.close(); 
	Game.say("esto lo digo sin conexión", true)
	await w(5); ok(Net.online() > 0, "se reconecta")
	await turns()
func dani() -> void:
	for n in ["Blood Artist", "Swamp", "Plains"]: Game.move([to_hand(n)], "bf")
	await until(func(): return Game.log_lines.any(func(l): return l.x.contains("sin conexión")), 90)
	ok(Game.log_lines.any(func(l): return l.x.contains("sin conexión")), "recibe lo dicho durante el corte")
	# cerrar y volver a entrar
	var code := Net.room; var bf: int = Game.me.zones.bf.size(); var h: int = Game.me.zones.hand.size()
	Game._write_save(); Net.leave(); Game._blank(); await w(1); Game.join_room(code); main._route()
	await until(func(): return Game.in_game() and Game.others.size() == 3, 25); await w(1); ok(Game.in_game() and Game.me.zones.bf.size() == bf and Game.me.zones.hand.size() == h and Game.others.size() == 3, "vuelve a la partida tras salir")
	await turns()
func turns() -> void:
	await until(func(): return Game.table.active == Game.pid and Game.table.on, 330)
	var tp: bool = Game.me.zones.bf.any(func(c): return c.t)
	if who == "carla": ok(tp, "manual: no endereza solo")
	Game.set_phase(2); await w(.6); Game.pass_turn()
	await w(14)
