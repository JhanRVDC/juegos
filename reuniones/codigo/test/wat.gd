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
	await w(9); await shot("w0"); print("MIRA ", t.view.get("turn"), " cola ", t.line.size(), " ", t.m.game); t.speed = 60.0
	for i in 7: await w(6); print("  turno ", t.view.get("turn"), " cola ", t.line.size(), " ", t.view.players.map(func(p): return [p.name, p.life, p.battlefield.size()]))
	print("FICHAS ", t.faces); print("HERIDAS ", t.wounds, " ", t.chiefs.values().map(func(c): return [c.n, c.s != ""])); await shot("w1"); t.paused = true; var a = t.view.get("turn"); await w(3); print("PAUSA ", a == t.view.get("turn")); t.leave.emit(); await w(2); print("FIN ", main.kind); get_tree().quit()
