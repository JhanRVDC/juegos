extends Node
## Repasa todas las cartas de los mazos públicos: qué líneas hace el juego y cuáles no.
func _ready():
	Lang.use("es"); var o := []
	for c in JSON.parse_string(FileAccess.get_file_as_string("/home/claude/trg/mazos.json")):
		var fs: Array = c.f if c.get("f", []) is Array and c.get("f", []).size() > 0 else [[c.n, c.o]]
		var ty: PackedStringArray = str(c.t).split(" // ")
		for i in fs.size():
			Cards.db["zz"] = {"n": fs[i][0], "type": ty[mini(i, ty.size() - 1)], "faces": [{"or": fs[i][1], "text": fs[i][1]}]}; Watch.cache.clear()
			print("C ", fs[i][0], " ", Time.get_ticks_msec())
			for r in Explain.card({"s": "zz", "n": fs[i][0], "u": "z", "k": true}):
				if r[2] != "": o.append([int(c.r), fs[i][0], r[2], r[0] if r[0] != "Qué hace" else fs[i][1].replace("\n", " / "), r[3], " | ".join(r[1])])
	FileAccess.open("/tmp/a2.json", FileAccess.WRITE).store_string(JSON.stringify(o)); print("FIN ", o.size()); get_tree().quit()
