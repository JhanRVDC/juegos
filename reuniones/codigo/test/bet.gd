extends Node
var main
func w(s): await get_tree().create_timer(s).timeout
func shot(k): await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png(OS.get_environment("MESA_OUT") + "/" + k + ".png")
func _ready():
	await w(1); main = get_parent(); Lang.use("es"); main.home(); await w(1); main.screen.go(5); await w(1); await shot("b1")
	var t0 := Time.get_ticks_msec(); var a: Array = [""]; var e := "" if Motor.installed() else await Motor.install(func(t, k): if t.left(18) != a[0]: a[0] = t.left(18); print("  ", t, " ", k))
	print("INSTALA '", e, "' ", (Time.get_ticks_msec() - t0) / 1000, " s ", Motor.installed(), " ", Motor.home()); main.screen.go(5); await w(.5); await shot("b2")
	if not DirAccess.dir_exists_absolute(Motor.dir() + "/runtime_win"): OS.execute("bash", ["-c", "mv '%s/runtime' '%s/runtime_win'; ln -s /home/claude/pm/bin/x/Playmat/runtime '%s/runtime'" % [Motor.dir(), Motor.dir(), Motor.dir()]]); print("  javaw ", FileAccess.file_exists(Motor.dir() + "/runtime_win/bin/javaw.exe"))
	main.solo_dialog(false, true); await w(1); await shot("b3")
	for o in main.find_children("*", "OptionButton", true, false): if o.item_count == 2: o.select(1)
	for b in main.find_children("*", "Button", true, false): if b.text == "Empezar" and b.is_visible_in_tree(): b.pressed.emit(); break
	t0 = Time.get_ticks_msec()
	while main.kind != "xtable" and Time.get_ticks_msec() - t0 < 200000: await w(.5)
	await w(5); print("PARTIDA ", main.kind, " ", (Time.get_ticks_msec() - t0) / 1000, " s ", main.screen.ask.get("k", "") if main.kind == "xtable" else ""); await shot("b4")
	if main.kind == "xtable":
		var t = main.screen; t._yes(false); await w(8); await shot("b5"); print("LOOK ", await t.m.ask("lookupCards", [[{"cardName": "Missy", "setCode": "", "cardNumber": "", "amount": 1}, {"cardName": "The War Doctor", "setCode": "", "cardNumber": "", "amount": 1}]])); t.leave.emit(); await w(3); print("SALE ", main.kind)
	print("INFORME ", Motor.diary().length()); print("FIN"); get_tree().quit()
