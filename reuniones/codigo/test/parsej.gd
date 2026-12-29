extends Node
func _ready():
	var W = Watch
	var ok = 0; var no: Array = []; var nk: Array = []
	for c in JSON.parse_string(FileAccess.get_file_as_string("/home/claude/t/pop.json.jhan")):
		var t = W.parse(c.o, c.n)
		var i = 0
		for l in c.o.split("\n"):
			if RegEx.create_from_string("^([^.(]{1,40} — )?(When|Whenever|At) ").search(l):
				var hit = t.filter(func(x): return x.i == i)
				if hit.size(): ok += 1
				else: no.append(c.n + " | " + l.left(170))
			i += 1
	print("RECONOCIDOS ", ok, " NO ", no.size())
	for n in no: print("NO  ", n)
	get_tree().quit()
