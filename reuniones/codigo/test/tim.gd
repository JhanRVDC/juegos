extends "res://test/ola.gd"
func _ready():
	await w(1); main = get_parent(); Cards.db.clear()
	for id in ["1Pr-4hpbxEq62ArYb1Y6yg", "6-xqeqeekkeuI8I3tg1yyw", "XxpLSd4lFkuUpcqMSZFubA"]:
		var meta = await Cards.read_link("moxfield", id); var a := Time.get_ticks_msec(); var r = await Cards.resolve_rows(meta.rows, "es", func(_x): pass)
		print("  MAZO ", r.get("cards", []).size(), " cartas, ", r.get("missing", []), " ", r.get("cards", []).filter(func(c): return Cards.db[c.id].lang == "es").size(), " en español: ", (Time.get_ticks_msec() - a) / 1000.0, " s")
	print("FIN"); get_tree().quit()
