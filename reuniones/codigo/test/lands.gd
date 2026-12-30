extends Node
## Saca lo que el juego calcula para cada tierra, para revisarlo contra su texto.
func _ready():
	Game._blank(); Game.me.gid = "g"; Game.me.ci = ["U", "G"]; Game.table = {"v": 1, "by": "", "host": Game.pid, "on": true, "gid": "g", "order": [Game.pid], "active": Game.pid, "phase": 3, "turn": 5}
	for c in JSON.parse_string(FileAccess.get_file_as_string("/home/claude/trg/lands.json")):
		Cards.db["zz"] = {"n": c.n, "type": c.t, "mana": "", "faces": [{"or": c.o, "text": c.o}]}
		var k := {"s": "zz", "n": c.n, "u": "z", "o": Game.pid, "t": false}; Game.me.zones.bf = [k]; Lands._at = -1; Watch.cache.clear()
		var e := Entry.read(k)
		print("@", int(c.r), "|", c.n, "|", Purse.options(k).map(func(o): return [o.cost, o.get, o.get("life", 0), o.gone]), "|", e, "|", Resolver.abilities(k).map(func(a): return a.cost), "|", c.o.replace("\n", " / "))
	get_tree().quit()
