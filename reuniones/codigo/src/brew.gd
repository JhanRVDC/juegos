class_name Brew
extends RefCounted
## Monta mazos: mira cómo juega la gente a ese comandante, elige lo que pega con
## el estilo y respeta el bracket. Sin internet usa las cartas ya descargadas.

## etiqueta -> [nombre, búsqueda en Scryfall, texto en la carta]
const STYLES := {
	"+1/+1 counters": ["Contadores +1/+1", "o:\"+1/+1 counter\"", "\\+1/\\+1 counter"], "counters matter": ["Contadores", "otag:counters-matter", "counter on|proliferate"],
	"tokens": ["Crear fichas", "otag:repeatable-token-generator", "create .* token|creatures you control get"], "go wide": ["Muchas criaturas", "otag:anthem", "creatures you control get|create .* token"],
	"aristocrats": ["Sacrificar criaturas", "otag:sacrifice-outlet", "sacrifice a|whenever .* dies"], "sacrifice": ["Sacrificar", "otag:sacrifice-outlet", "sacrifice a|whenever .* dies"],
	"graveyard": ["Cementerio", "otag:reanimate", "from your graveyard|into your graveyard"], "reanimator": ["Reanimar", "otag:reanimate", "graveyard to the battlefield"], "self-mill": ["Llenarte el cementerio", "otag:self-mill", "mill|from your graveyard"],
	"mill": ["Moler a los rivales", "otag:mill", "mills?"], "landfall": ["Landfall, tierras que entran", "keyword:landfall", "landfall|additional land|land you control enters"], "lands matter": ["Tierras", "otag:extra-land", "additional land|land card|landfall"], "ramp": ["Mucho maná", "otag:ramp", "add |land card"],
	"etb effects": ["Efectos al entrar", "o:\"when this creature enters\"", "enters"], "blink": ["Entrar y salir (blink)", "otag:blink", "exile .* return|enters"], "triggered abilities": ["Habilidades disparadas", "otag:copy-triggered-ability", "whenever|triggers an additional"],
	"poison": ["Veneno", "(keyword:toxic or keyword:infect or o:proliferate)", "poison|infect|toxic|proliferate"], "proliferate": ["Proliferar", "keyword:proliferate", "proliferate|counter on"], "infect": ["Infectar", "keyword:infect", "infect|toxic|proliferate"],
	"voltron": ["Una criatura enorme (voltron)", "(t:equipment or t:aura)", "equipped creature|enchanted creature|equip"], "equipment": ["Equipos", "t:equipment", "equip"], "auras": ["Auras", "t:aura", "enchant creature|aura"], "enchantress": ["Encantamientos", "o:enchantment t:enchantment", "enchantment"], "enchantments": ["Encantamientos", "t:enchantment", "enchantment"],
	"artifacts": ["Artefactos", "o:artifact", "artifact"], "treasure": ["Tesoros", "o:treasure", "treasure"], "spellslinger": ["Instantáneos y conjuros", "otag:synergy-instant", "instant or sorcery|noncreature spell|magecraft"], "storm": ["Muchos hechizos en un turno", "otag:cost-reducer", "storm|cost .* less|copy"],
	"control": ["Control", "(otag:counterspell or otag:sweeper)", "counter target|destroy|exile target"], "stax": ["Frenar a los rivales", "otag:hatebear", "can't|cost .* more"], "planeswalkers": ["Planeswalkers", "t:planeswalker", "loyalty|planeswalker|proliferate"], "superfriends": ["Planeswalkers", "t:planeswalker", "loyalty|planeswalker|proliferate"],
	"lifegain": ["Ganar vidas", "otag:lifegain", "gain .* life"], "lifedrain": ["Drenar vidas", "otag:drain-life", "loses .* life"], "burn": ["Daño directo", "otag:burn-player", "damage to (each|any|target)"], "aggro": ["Atacar rápido", "(keyword:haste or otag:anthem)", "haste|attacks|creatures you control"], "combat": ["Combate", "otag:extra-combat", "attack|combat"], "extra combats": ["Combates extra", "otag:extra-combat", "additional combat|attacks"],
	"card draw": ["Robar cartas", "otag:draw", "draw"], "wheels": ["Tirar y robar manos", "otag:wheel", "discards|draws? .* cards"], "discard": ["Descarte", "otag:discard", "discard"], "group hug": ["Ayudar a todos", "otag:group-hug", "each player"], "group slug": ["Castigar a todos", "otag:group-slug", "each (opponent|player) loses|damage to each"], "theft": ["Robar cartas a los rivales", "otag:theft", "gain control|you may (play|cast) .* (they|opponent)"], "clones": ["Copias", "otag:clone", "copy of"],
	"dice": ["Dados", "o:\"roll a\"", "roll|die"], "energy": ["Energía", "o:\"{e}\"", "\\{e\\}"], "vehicles": ["Vehículos", "t:vehicle", "vehicle|crew"], "cascade": ["Cascada", "keyword:cascade", "cascade|cast .* without paying"], "flying": ["Voladoras", "keyword:flying t:creature", "flying"], "monarch": ["Monarca", "o:monarch", "monarch"],
	"dragons": ["Dragones", "t:dragon", "dragon"], "elves": ["Elfos", "t:elf", "\\belf|elves"], "goblins": ["Goblins", "t:goblin", "goblin"], "zombies": ["Zombis", "t:zombie", "zombie"], "vampires": ["Vampiros", "t:vampire", "vampire"], "merfolk": ["Tritones", "t:merfolk", "merfolk"], "humans": ["Humanos", "t:human", "human"], "angels": ["Ángeles", "t:angel", "angel"], "wizards": ["Hechiceros", "t:wizard", "wizard"], "elementals": ["Elementales", "t:elemental", "elemental"], "dinosaurs": ["Dinosaurios", "t:dinosaur", "dinosaur"], "slivers": ["Fragmentados", "t:sliver", "sliver"], "phyrexians": ["Pirexianos", "t:phyrexian", "phyrexian"], "spirits": ["Espíritus", "t:spirit", "spirit"], "soldiers": ["Soldados", "t:soldier", "soldier"], "warriors": ["Guerreros", "t:warrior", "warrior"], "demons": ["Demonios", "t:demon", "demon"], "cats": ["Gatos", "t:cat", "\\bcat"], "squirrels": ["Ardillas", "t:squirrel", "squirrel"], "pirates": ["Piratas", "t:pirate", "pirate"], "knights": ["Caballeros", "t:knight", "knight"], "tribal": ["Tribal", "otag:tribal", "of the chosen type|creature type"], "typal": ["Tribal", "otag:tribal", "of the chosen type|creature type"],
}
const LANDS := {"W": "Plains", "U": "Island", "B": "Swamp", "R": "Mountain", "G": "Forest"}

static func style_name(tag: String) -> String:
	return STYLES[tag][0] if STYLES.has(tag) else tag

## Formas de jugar a ese comandante: {styles:[{tag, n}], decks:[...]}
static func styles(cmd: Dictionary) -> Dictionary:
	var count := {}
	var decks: Array = []
	for pg in [1, 2]:
		var r := await Cards._web("https://archidekt.com/api/decks/v3/?deckFormat=3&orderBy=-viewCount&page=%d&commanderName=%s" % [pg, str(cmd.n).uri_encode()])
		if not r.get("json") is Dictionary or not r.json.get("results") is Array:
			break
		for x in r.json.results:
			if int(x.size) < 98 or int(x.size) > 101 or x.get("private", false):
				continue
			var tags: Array = []
			for q in (x.tags if x.get("tags") is Array else []):
				var t := str(q.get("name", "") if q is Dictionary else q).to_lower()
				if STYLES.has(t):
					tags.append(t)
					count[t] = int(count.get(t, 0)) + 1
			decks.append({"id": str(int(x.id)), "tags": tags, "b": int(x.edhBracket) if x.get("edhBracket") != null else 0})
		if r.json.results.size() < 40:
			break
	# lo que dice la propia carta también cuenta
	var o := Combat.text({"s": cmd.id}) + " " + str(cmd.type).to_lower()
	for t in STYLES:
		if t in ["combat", "control", "ramp", "triggered abilities", "etb effects", "aggro", "flying", "tribal", "typal", "card draw", "infect", "stax", "artifacts", "sacrifice", "counters matter"] and int(count.get(t, 0)) == 0:
			continue
		if Combat.rx(STYLES[t][2]).search(o):
			count[t] = int(count.get(t, 0)) + 2
	var l: Array = count.keys()
	l.sort_custom(func(a, b): return count[a] > count[b])
	var out: Array = []
	var names := {}
	for t in l:
		if not names.has(style_name(t)):
			names[style_name(t)] = true
			out.append({"tag": t, "n": decks.filter(func(d): return d.tags.has(t)).size()})
	return {"styles": out.slice(0, 9), "decks": decks}

static func role(k: Dictionary) -> String:
	if str(k.type).split("//")[0].contains("Land"):
		return "land"
	var o := str(k.faces[0].get("or", "")).to_lower()
	if Combat.rx("(destroy|exile) (all|each)|each creature gets -|damage to each creature|all creatures get -").search(o):
		return "wipe"
	if Combat.rx("(destroy|exile) (up to one )?target|counter target|target creature gets -|to its owner's hand|fights?\\b").search(o):
		return "kill"
	if Combat.rx("\\{t\\}: add|search your library for .*(land|forest|plains|island|swamp|mountain)|create .*treasure|add one mana").search(o):
		return "ramp"
	if Combat.rx("draws? (a|two|three|four|x|that many|cards)|look at the top .* put (one|two|that card|them) .*hand").search(o):
		return "draw"
	return "other"

static func fits(k: Dictionary, ci: Array) -> bool:
	return k.leg == "legal" and not k.get("tok", false) and k.ci.all(func(x): return ci.has(x))

## ¿Puede entrar sin pasarse de bracket? picked: nombre -> true
static func allowed(k: Dictionary, b: int, picked: Dictionary) -> bool:
	var L := Level.data()
	var n: String = str(k.n).split(" // ")[0]
	if b < 5 and L.mld.has(n):
		return false
	if b < 4 and str(k.faces[0].get("or", "")).to_lower().contains("extra turn"):
		return false
	if L.gc.has(n):
		var g: int = picked.keys().filter(func(x): return L.gc.has(x)).size()
		var f: int = picked.keys().filter(func(x): return L.fast.has(x)).size()
		if g >= [0, 0, 0, 3, 6, 99][b] or L.fast.has(n) and f >= [0, 0, 0, 0, 3, 99][b]:
			return false
	if b < 4:
		if _pairs.is_empty():
			for p in L.combos:
				for i in 2:
					if not _pairs.has(p[i]):
						_pairs[p[i]] = []
					_pairs[p[i]].append(p[1 - i])
		if _pairs.get(n, []).any(func(x): return picked.has(x)):
			return false
	return true
static var _pairs := {}

static func _add_list(score: Dictionary, q: String, ci: Array, w: float, say: Callable) -> void:
	var id := "id<=" + ("".join(ci).to_lower() if ci.size() > 0 else "c")
	var r := await Cards.api("/cards/search?unique=cards&order=edhrec&q=" + ("%s %s legal:commander -t:basic" % [q, id]).uri_encode())
	var i := 0
	for c in r.get("data", []).slice(0, 70):
		var k := Cards.add(c)
		score[k.n] = float(score.get(k.n, 0.0)) + w * (1.0 - i / 80.0)
		i += 1

## Completa base (cartas ya elegidas) hasta 100. Devuelve {cards, missing} o {error}.
static func build(cmds: Array, style: String, b: int, info: Dictionary, base: Array, say: Callable) -> Dictionary:
	var ci: Array = []
	for c in cmds:
		for x in Cards.db[c.id].ci:
			if not ci.has(x):
				ci.append(x)
	var score := {}
	var st: Array = STYLES.get(style, ["", "", ""])
	# mazos de otra gente con ese comandante, primero los del mismo estilo y nivel
	var l: Array = info.get("decks", []).duplicate()
	for d in l:
		d["w"] = (3.0 if style != "" and d.tags.has(style) else 0.6) + (1.0 if absi(int(d.b) - b) <= 1 and d.b > 0 else 0.0)
	l.sort_custom(func(x, y): return x.w > y.w)
	var read := 0
	var sum := 0.0
	for d in l.slice(0, 11):
		say.call("Mirando cómo lo juega la gente (%d de %d)..." % [read + 1, mini(8, l.size())])
		var m := await Cards.read_link("archidekt", d.id)
		if m.has("error"):
			continue
		read += 1
		sum += d.w
		for r in m.rows:
			if not r.cmd:
				score[r.n] = float(score.get(r.n, 0.0)) + d.w
		if read >= 8:
			break
	if sum > 0:
		for n in score:
			score[n] = score[n] / sum * 10.0
	say.call("Buscando cartas que encajen...")
	if st[1] != "":
		await _add_list(score, st[1], ci, 3.0, say)
	for q in [["otag:ramp", 1.6], ["otag:draw", 1.6], ["otag:removal", 1.6], ["otag:sweeper", 1.0], ["t:land", 1.4], ["-t:land", 0.5]]:
		await _add_list(score, q[0], ci, q[1], say)
	var pool: Array = []
	if score.is_empty():
		# sin internet: lo que haya guardado
		for id in Cards.db:
			var k: Dictionary = Cards.db[id]
			if fits(k, ci) and not k.type.contains("Basic"):
				score[k.n] = 1.0 + randf() * 0.3 + (3.0 if st[2] != "" and Combat.rx(st[2]).search(Combat.text({"s": id})) else 0.0)
		if score.size() < 60:
			return {"error": "Sin internet y con pocas cartas de esos colores guardadas no puedo montarlo. Prueba otro comandante o vuelve a intentarlo con conexión."}
	var names: Array = score.keys()
	names.sort_custom(func(x, y): return score[x] > score[y])
	names = names.slice(0, 340)
	var by := {}
	for id in Cards.db:
		var k: Dictionary = Cards.db[id]
		if not by.has(k.n):
			by[k.n] = k
	var miss: Array = names.filter(func(n): return not by.has(n)).map(func(n): return {"name": str(n).split(" // ")[0]})
	if miss.size() > 0:
		say.call("Leyendo %d cartas..." % miss.size())
		var got := await Cards._collect(miss)
		if not got.has("error"):
			for q in got.values():
				by[q.n] = q
	for n in names:
		if by.has(n):
			var k: Dictionary = by[n]
			var s: float = score[n]
			if st[2] != "" and Combat.rx(st[2]).search((Combat.text({"s": k.id}) + " " + k.type).to_lower()):
				s += 2.2
			pool.append({"k": k, "s": s, "r": role(k)})
	pool.sort_custom(func(x, y): return x.s > y.s)

	var picked := {}
	var cards: Array = []
	var n := {"land": 0, "ramp": 0, "draw": 0, "kill": 0, "wipe": 0, "other": 0}
	for c in cmds + base:
		picked[str(Cards.db[c.id].n).split(" // ")[0]] = true
		cards.append(c)
		if not c.cmd:
			n[role(Cards.db[c.id])] += c.q
	var take := func(p: Dictionary) -> bool:
		var nm: String = str(p.k.n).split(" // ")[0]
		if picked.has(nm) or p.k.type.contains("Basic") or not fits(p.k, ci) or not allowed(p.k, b, picked):
			return false
		picked[nm] = true
		cards.append({"id": p.k.id, "n": p.k.n, "q": 1, "cmd": false})
		n[p.r] += 1
		return true
	var lands: int = [37, 37, 37, 36, 34, 31][b]
	var special: int = mini([8, 11, 17, 23, 27, 29][ci.size()], lands - ci.size() * 2)
	for want in [["land", special], ["ramp", 10], ["draw", 9], ["kill", 8], ["wipe", 2 if b < 5 else 1]]:
		for p in pool:
			if n[want[0]] >= want[1] or _count(cards) >= 100:
				break
			if p.r == want[0]:
				take.call(p)
	for p in pool:
		if _count(cards) >= 100 - maxi(0, lands - n.land):
			break
		if p.r != "land":
			take.call(p)
	basics(cards, ci, by)
	if by.is_empty() or _count(cards) < 100:
		await _basic_cards(cards, ci)
	return {"cards": cards, "missing": []}

static func _count(cards: Array) -> int:
	return cards.reduce(func(a, c): return a + c.q, 0)

## Tierras básicas que faltan hasta 100, según los símbolos de maná del mazo.
static func basics(cards: Array, ci: Array, by := {}) -> void:
	var left := 100 - _count(cards)
	if left <= 0:
		return
	var need := {}
	for x in ci:
		need[x] = 1.0
	for c in cards:
		for m in Combat.rx("\\{([^}]+)\\}").search_all(str(Cards.db.get(c.id, {}).get("mana", ""))):
			for x in m.get_string(1).split("/"):
				if need.has(x):
					need[x] += c.q
	var sum: float = need.values().reduce(func(a, v): return a + v, 0.0)
	var want: Array = []
	var used := 0
	for x in need:
		var q := int(left * need[x] / sum)
		used += q
		want.append([LANDS[x], q])
	if want.is_empty():
		want.append(["Wastes", left])
	else:
		want[0][1] += left - used
	if by.is_empty():
		for id in Cards.db:
			by[Cards.db[id].n] = Cards.db[id]
	for w in want:
		if w[1] <= 0 or not by.has(w[0]):
			continue
		var old: Array = cards.filter(func(c): return Cards.db[c.id].n == w[0])
		if old.size() > 0:
			old[0].q += w[1]
		else:
			cards.append({"id": by[w[0]].id, "n": w[0], "q": w[1], "cmd": false})

static func _basic_cards(cards: Array, ci: Array) -> void:
	var l: Array = ci.map(func(x): return {"name": LANDS[x]})
	if l.is_empty():
		l = [{"name": "Wastes"}]
	await Cards._collect(l)
	basics(cards, ci)
