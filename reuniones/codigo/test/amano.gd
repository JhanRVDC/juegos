extends Node
var main; var t
func w(s): await get_tree().create_timer(s).timeout
func shot(k): await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png(OS.get_environment("MESA_OUT") + "/" + k + ".png")
func mine(): return Game.me.zones.bf.map(func(c): return [c.n, c.get("vp"), c.get("c", {}), c.get("t")])
func _ready():
	await w(1); main = get_parent(); Lang.use("es"); var l := Cards.list_decks(); var by := func(k): return l.filter(func(d): return d.name.contains(k))[0]
	await main.start_engine(by.call("vampiros"), [{"name": "Quique", "deck": by.call("omnath")}]); t = main.screen; await w(4)
	for i in 60:
		if t.ask.get("k", "") == "GAME_SELECT" and t.view.activePlayerId == Game.pid and t.step == "PRECOMBAT_MAIN": break
		if t.ask.get("k", "") == "GAME_TARGET": t._uuid(t.can.keys()[0])
		elif not t.ask.is_empty(): t._yes(t.ask.k != "GAME_SELECT" and false)
		await w(.6)
	var B = t.by_hand; print("mano ", Game.me.zones.hand.size(), " puede ", t.can.size())
	var cr: Array = Game.me.zones.hand.filter(func(c): return c.ty.contains("CREATURE")); if cr.is_empty(): cr = Game.me.zones.hand
	t.drop_on_pile("gy", {"uids": [cr[0].u], "zone": "hand"}); await w(1); print("CEM ", Game.me.zones.gy.size())
	t._drop({"uids": [cr[0].u], "zone": "gy"}); await w(1.2); print("MESA ", mine())
	var c = Game.me.zones.bf[-1]; B.card_menu(c, "bf"); await w(.5); await shot("m1"); for q in t.find_children("*", "PopupMenu", true, false): q.hide()
	B.order({"op": "contador", "ids": [c.u], "tipo": "+1/+1", "n": 2}); await w(1); print("CONT ", mine())
	B.player_menu(Game.pid); await w(.5); await shot("m2"); for q in t.find_children("*", "PopupMenu", true, false): q.hide()
	B.tokens(); await w(6); await shot("m3")
	var le: Array = t.find_children("*", "LineEdit", true, false); for e in le: if e.placeholder_text == "Nombre": e.text = "Gato Gordó"
	for b in t.find_children("*", "Button", true, false): if b.text == "Crear ficha propia": b.pressed.emit()
	await w(1.5); print("FICHA ", mine()); B.order(B._from(B._known()[0])); await w(1.5); print("CONOCIDA ", B._from(B._known()[0]), mine())
	var land: Array = Game.me.zones.hand.filter(func(x): return x.ty.contains("LAND")); print("puede ", t.can.size(), " tierra ", land.size() > 0 and t.can.has(land[0].u)); t.drop_on_card(t.hand[0], {"uids": [c.u], "zone": "bf"}); await w(1); print("DEVUELTA ", mine(), " LOG ", t.last_logs.slice(-6)); await shot("m4")
	print("FIN"); get_tree().quit()
