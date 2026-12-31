extends Node
var main; var t; var n := 0; var bad := {}
func w(s): await get_tree().create_timer(s).timeout
func shot(k):
	await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png(OS.get_environment("MESA_OUT") + "/" + k + ".png")
func _ready():
	await w(1); main = get_parent(); Lang.use("es"); var l := Cards.list_decks(); print("mazos ", l.size())
	var by := func(k): return l.filter(func(d): return d.name.contains(k))[0]
	var riv := [{"name": "Quique", "deck": by.call("omnath")}, {"name": "Greta", "deck": by.call("zuko")}, {"name": "Ciro", "deck": by.call("ratones")}]
	var t0 := Time.get_ticks_msec(); print("empieza ", await main.start_engine(by.call("vampiros"), riv, 2, "Nieves"), " ", Time.get_ticks_msec() - t0, " ms"); t = main.screen
	t.speed = 60.0; var hit := 0; var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 80000 and hit < 3:
		await w(.03)
		if t.lines.size() > 0: t.paused = true; hit += 1; await w(.8); print("APUNTA ", t.lines.map(func(q): return [t._target_name(q[1])]), " ", t.stack_box.find_children("*", "Label", true, false).map(func(l): return l.text)); await shot("ap%d" % hit); t.lines.clear(); t.speed = 60.0; t.paused = false; await w(1.5)
	print("FIN"); get_tree().quit()
