extends Node
## Mide qué triggers, conjuros y habilidades entiende el juego, con cartas de Scryfall.
func left(p: Dictionary) -> String: return " # ".join(p.rest)
func plan(e: String) -> Dictionary:
	if not e.contains("•"): return Resolver.plan(e)
	var r := {"steps": [], "rest": []}
	for o in Array(e.split("•")).slice(1):
		var p := Resolver.plan(o.get_slice(" — ", o.count(" — "))); r.steps += p.steps; r.rest += p.rest
		if p.steps.is_empty(): r.rest.append(o)
	return r
func _cien():
	for c in JSON.parse_string(FileAccess.get_file_as_string("/home/claude/trg/" + OS.get_environment("CIEN"))):
		Cards.db["zz"] = {"n": c.n, "type": c.t, "faces": [{"or": c.o, "text": c.o}]}; var k := {"s": "zz", "n": c.n, "u": "z"}; Watch.cache.clear(); var done := {}
		print("### ", c.n)
		for q in Watch.triggers(k):
			var p := plan(q.eff); done[q.i] = 1
			print("  T ", "OK " if p.rest.is_empty() and p.steps.size() else "MAL", "" if q.evs.size() else " (no salta solo)", " ", c.o.split("\n")[q.i].left(330), "\n        => ", p.steps.map(func(x): return x.k), " falta ", p.rest)
		for a in Resolver.abilities(k):
			if a.eff == "equip": continue
			var p := plan(a.eff); print("  A ", "OK " if p.rest.is_empty() and p.steps.size() else "MAL", " ", a.cost, ": ", a.eff.left(300), "\n        => ", p.steps.map(func(x): return x.k), " falta ", p.rest)
		var i := -1
		for l in c.o.split("\n"):
			i += 1
			if not done.has(i) and not l.contains(": ") and l.length() > 40: print("  -      ", l.left(300))
	get_tree().quit()
func _ready():
	if OS.has_environment("CIEN"): _cien(); return
	var out := {"trig": [], "spell": [], "perm": []}; var D := "/home/claude/trg/"
	for c in JSON.parse_string(FileAccess.get_file_as_string(D + "trig.json")):
		var t = Watch.parse(c.o, c.n); var i := 0
		for l in c.o.split("\n"):
			if RegEx.create_from_string("^([^.(]{1,40} — )?(When|Whenever|At) ").search(l):
				var h = t.filter(func(x): return x.i == i)
				if h.is_empty(): out.trig.append([c.n, c.r, "no", l, "", []])
				else:
					var p = plan(h[0].eff); out.trig.append([c.n, c.r, "eff" if p.steps.is_empty() or p.rest.size() else "ok", h[0].eff, left(p), p.steps.map(func(x): return x.k)])
			i += 1
	Cards.db["zz"] = {"n": "", "type": "", "faces": [{"or": "", "text": ""}]}
	for f in ["spell", "perm"]:
		for c in JSON.parse_string(FileAccess.get_file_as_string(D + f + ".json")):
			Cards.db.zz = {"n": c.n, "type": c.t, "faces": [{"or": c.o, "text": c.o}]}; var k := {"s": "zz", "n": c.n, "u": "z"}
			if f == "spell":
				var p = plan(Resolver.spell(k)); out.spell.append([c.n, c.r, "eff" if p.steps.is_empty() or p.rest.size() else "ok", Resolver.spell(k), left(p), p.steps.map(func(x): return x.k)])
			else:
				for a in Resolver.abilities(k):
					if a.eff == "equip" or a.eff.begins_with("add "): continue
					var p = plan(a.eff); out.perm.append([c.n, c.r, "eff" if p.steps.is_empty() or p.rest.size() else "ok", a.cost + ": " + a.eff, left(p), p.steps.map(func(x): return x.k)])
	Cards.db.erase("zz"); FileAccess.open(D + "res.json", FileAccess.WRITE).store_string(JSON.stringify(out)); print("FIN"); get_tree().quit()
