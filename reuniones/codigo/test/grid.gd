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
	var u: Array = lib.filter(func(c): return ty.call(c, "Creature")).slice(0, 3).map(func(c): return c.u) + lib.filter(func(c): return ty.call(c, "Land")).slice(0, 5).map(func(c): return c.u)
	for x in u: Game.move([x], "bf", {"put": true})
	await w(1.5); var b = main.screen.boards[Game.pid]; await shot("g1_auto")
	var mid := func(x): var v = b.cards[x]; return v.get_global_transform() * (v.size / 2)
	var before := {}
	for x in u: before[x] = mid.call(x)
	var a: Vector2 = mid.call(u[4]); await drag(a + Vector2(10, 14), a + Vector2(-330, -20), "g2_arrastre")
	ok(Game.by_hand() and absf(mid.call(u[4]).y - mid.call(u[5]).y) < 1.0, "cae en la misma fila que las demás tierras")
	ok(absf(mid.call(u[4]).x - (a.x - 340)) < 40, "cae donde se suelta: %.0f / %.0f" % [mid.call(u[4]).x, a.x - 340])
	var mv := 0.0
	for x in u: if x != u[4]: mv = maxf(mv, mid.call(x).distance_to(before[x]))
	print("las demás se mueven como mucho ", mv)
	var keep: Array = u.filter(func(x): return x != u[4]).map(func(x): return [Game.find(x)[2].px, Game.find(x)[2].py])
	await drag(mid.call(u[4]), mid.call(u[6]) + Vector2(6, 4))
	var gap := INF
	for x in u: if x != u[4] and absf(mid.call(x).y - mid.call(u[4]).y) < 5: gap = minf(gap, absf(mid.call(x).x - mid.call(u[4]).x))
	ok(gap >= b.hand_size().y * 0.98, "soltada encima de otra, busca hueco: %.0f" % gap)
	ok(keep == u.filter(func(x): return x != u[4]).map(func(x): return [Game.find(x)[2].px, Game.find(x)[2].py]), "las demás no se mueven")
	for x in u.slice(3): Game.tap([x])
	var nw: String = lib.filter(func(c): return ty.call(c, "Land"))[0].u; Game.move([nw], "bf", {"put": true}); await w(.6)
	ok(Game.find(nw)[2].has("px") and is_equal_approx(float(Game.find(nw)[2].py), 1.0), "una tierra nueva entra en su fila"); await shot("g3_giradas")
	main.screen.selection = u.slice(0, 2); var d0: float = Game.find(u[1])[2].px - Game.find(u[0])[2].px
	await drag(mid.call(u[0]), mid.call(u[0]) + Vector2(-200, 0)); ok(absf(Game.find(u[1])[2].px - Game.find(u[0])[2].px - d0) < 0.06, "un grupo conserva su forma"); main.screen.selection = []
	Game.edit([u[0]], func(c): c["px"] = 0.313; c["py"] = 0.21); Game.align(); await w(.4); ok(is_equal_approx(float(Game.find(u[0])[2].py), 0.0) and is_zero_approx(fposmod(Game.find(u[0])[2].px * Game.COLS + 0.0005, 1.0) - 0.0005), "alinear endereza")
	Game.undo(); ok(absf(Game.find(u[0])[2].px - 0.313) < 0.001, "deshacer")
	main.screen.focus_on(Game.others.keys()[0]); await w(.8); await shot("g4_pequena")
	Game.tidy(); await w(.3); ok(not Game.by_hand(), "volver a automática"); print("FIN"); get_tree().quit()
