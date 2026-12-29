extends Node
var last := Vector2.ZERO
func w(t): await get_tree().create_timer(t).timeout
func ok(c, t): print("OK   " if c else "FAIL ", t)
func shot(n): await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png(OS.get_environment("MESA_OUT") + "/" + n + ".png")
func mouse(p: Vector2, btn := 0, down := false, mask := 0):
	var s := get_viewport().get_screen_transform(); var e
	if btn: e = InputEventMouseButton.new(); e.button_index = btn; e.pressed = down
	else: e = InputEventMouseMotion.new(); e.relative = s * p - last
	last = s * p; Input.warp_mouse(s * p); e.position = s * p; e.global_position = s * p; e.button_mask = mask; Input.parse_input_event(e); await w(.06)
func drag(a: Vector2, b: Vector2, look := ""):
	await mouse(a); await mouse(a, 1, true, 1)
	for i in 6: await mouse(a.lerp(b, (i + 1) / 6.0), 0, false, 1)
	if look != "": await w(.3); await shot(look)
	await mouse(b, 1, false); await w(.5)
func _ready():
	await w(1); var main = get_parent(); 
	if Cards.list_decks().size() < 2:
		for id in ["1Pr-4hpbxEq62ArYb1Y6yg", "6-xqeqeekkeuI8I3tg1yyw"]:
			var meta = await Cards.read_link("moxfield", id); var res = await Cards.resolve_rows(meta.rows, "es", func(_x): pass)
			main._store(main._finish(res, meta))
	var ds := Cards.list_decks(); main.start_solo(ds[0], [{"name": "Rufo", "deck": ds[1]}], 3, 5.0); await w(3); Net.paused = true
	for q in main.screen.get_children(): if q is ColorRect: q.queue_free()
	Game.set_table({"active": Game.pid, "on": true}); await w(1)
	var lib: Array = Game.me.zones.lib
	var ty := func(c, t): return Cards.db.get(c.s, {}).get("type", "").contains(t)
	var u: Array = lib.filter(func(c): return Game.default_row(c) == 0).slice(0, 3).map(func(c): return c.u) + lib.filter(func(c): return Game.default_row(c) == 2 and lib.filter(func(k): return k.n == c.n)[0].u == c.u).slice(0, 5).map(func(c): return c.u)
	for x in u: Game.move([x], "bf", {"put": true})
	await w(1.5); var b = main.screen.boards[Game.pid]; await shot("g1_auto")
	var mid := func(x): var v = b.cards[x]; return v.get_global_transform() * (v.size / 2)
	var before := {}
	for x in u: before[x] = mid.call(x)
	var a: Vector2 = mid.call(u[4]); await drag(a + Vector2(10, 14), a + Vector2(-330, -14), "g2_arrastre")
	ok(Game.by_hand() and absf(mid.call(u[4]).y - mid.call(u[5]).y) < 1.0, "soltada 28 px más arriba, queda a la misma altura")
	ok(absf(mid.call(u[4]).x - (a.x - 340)) < 3, "y en el sitio exacto donde se suelta: %.0f / %.0f" % [mid.call(u[4]).x, a.x - 340])
	var mv := 0.0
	for x in u: if x != u[4]: mv = maxf(mv, mid.call(x).distance_to(before[x]))
	ok(mv < 1.5, "las demás no se mueven: %.1f px" % mv)
	await drag(mid.call(u[0]), mid.call(u[0]) + Vector2(-263, 71)); ok(mid.call(u[0]).distance_to(before[u[0]] + Vector2(-263, 71)) < 3, "lejos de otras, libre del todo")
	await drag(mid.call(u[4]), mid.call(u[6]) + Vector2(-20, 5)); ok(absf(mid.call(u[4]).x - mid.call(u[6]).x + 20) < 13 and absf(mid.call(u[4]).y - mid.call(u[6]).y) < 1, "se puede montar encima de otra")
	await drag(mid.call(u[4]), mid.call(u[3]) + Vector2(-b.hand_size().y - 14, 9)); var gx: float = mid.call(u[3]).x - mid.call(u[4]).x
	ok(absf(gx - b.hand_size().y - 6) < 2 and absf(mid.call(u[4]).y - mid.call(u[3]).y) < 1, "casi al lado, se pega con hueco para girar: %.0f" % gx)
	await drag(mid.call(u[1]), mid.call(u[2]) + Vector2(b.hand_size().x + 12, 12)); ok(absf(mid.call(u[1]).y - mid.call(u[2]).y) < 1, "dos criaturas seguidas a la misma altura")
	for x in u.slice(3): Game.tap([x])
	var nw: String = lib.filter(func(c): return Game.default_row(c) == 2)[0].u; Game.move([nw], "bf", {"put": true}); await w(.6)
	ok(absf(mid.call(nw).y - mid.call(u[5]).y) < 1, "una tierra nueva entra a la altura de las otras"); await shot("g3_giradas")
	main.screen.selection = [u[0], u[1]]; var d0: Vector2 = mid.call(u[1]) - mid.call(u[0])
	await drag(mid.call(u[0]), mid.call(u[0]) + Vector2(60, 8)); ok((mid.call(u[1]) - mid.call(u[0])).distance_to(d0) < 3, "un grupo conserva su forma"); main.screen.selection = []
	Game.edit([u[5]], func(c): c["py"] = float(c.py) - 0.1); Game.align(b.places()); await w(.5); ok(absf(mid.call(u[5]).y - mid.call(u[6]).y) < 1, "alinear endereza")
	await shot("g5_alineada"); Game.undo(); await w(.4); ok(absf(mid.call(u[5]).y - mid.call(u[6]).y) > 5, "deshacer")
	main.screen.focus_on(Game.others.keys()[0]); await w(.8); await shot("g4_pequena")
	Game.tidy(); await w(.3); ok(not Game.by_hand(), "volver a automática"); print("FIN"); get_tree().quit()
