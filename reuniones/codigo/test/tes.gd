extends Node
var main; var t
func _ready():
	Lang.now = "es"
	var seen := {}; var raw := 0
	for l in FileAccess.get_file_as_string("/tmp/logs.txt").split("\n"):
		var t: String = load("res://src/xtable.gd")._flat(l)
		if t == "": continue
		var r := XEs.log(t); var k := r.get_slice(" ", 1) + r.get_slice(" ", 2) if r.length() else ""
		if r == t: raw += 1; print("== ", t.left(150))
		elif not seen.has(k) and r != "": seen[k] = 1; print(r.left(150))
	print("sin traducir ", raw)
	for q in ["a basic land card","another target creature you control","creature or planeswalker you control","nonland permanent card","artifact or enchantment","creature card from your graveyard","up to two target creatures","any target","player","instant or sorcery card from your graveyard","nontoken creature","creature with flying","creature you don't control","legendary creature","a land you control","target creature an opponent controls","cards from your graveyard","noncreature spell","Vampire you control","creature token","permanent an opponent controls","opponent","a creature with power 4 or greater","spell or ability"]:
		print(q, " → ", XEs.what(q))
	get_tree().quit()
