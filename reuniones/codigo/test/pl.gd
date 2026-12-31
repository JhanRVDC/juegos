extends Node
func _ready():
	Lang.use("es")
	for l in FileAccess.get_file_as_string("/tmp/pl.txt").split("\n", false):
		var p := Resolver.plan(l.to_lower()); print("> ", l.left(150)); print("   ", p.steps.map(func(x): return [x.k, x.m[0].left(90)]), "  REST ", p.rest)
	get_tree().quit()
