extends Node
func _ready():
	Lang.use("es"); var l: Array = JSON.parse_string(FileAccess.get_file_as_string("/tmp/vamp.json")); await get_tree().process_frame
	for c in l:
		var k := Cards.add(c); print("## ", k.n)
		for x in Explain.card({"s": k.id, "n": k.n, "u": "1"}):
			if x[2] != "": print("  [", x[2], "] ", str(x[0]).left(170), "  → ", str(x[1]).left(200), ("   FALTA: " + str(x[3]).left(120)) if x[3] != "" else "")
	get_tree().quit()
