class_name Level
extends RefCounted
## Mide un mazo: bracket estimado con las reglas de diciembre de 2026 y el porqué.

const NAMES := {1: "Exhibition", 2: "Battlecruiser", 3: "Clash", 4: "High-Power", 5: "Unlimited"}
static var _d := {}

static func data() -> Dictionary:
	if _d.is_empty():
		var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://niveles.json"))
		for k in ["gc", "fast", "mld"]:
			_d[k] = {}
			for n in j[k]:
				_d[k][n] = true
		_d["combos"] = j.combos
	return _d

static func title(b: int) -> String:
	return "Bracket %d, %s" % [b, NAMES[b]]

## {b, why:[...], stats:{...}, set}
static func measure(deck: Dictionary) -> Dictionary:
	var L := data()
	var has := {}
	var gc: Array = []
	var fast: Array = []
	var mld: Array = []
	var extra: Array = []
	var tutors := 0
	var n := {"tierras": 0, "mana": 0, "robo": 0, "quitar": 0, "criaturas": 0}
	var cmc := 0.0
	var spells := 0
	for c in deck.cards:
		var k: Dictionary = Cards.db.get(c.id, {})
		var en: String = str(k.get("n", c.n)).split(" // ")[0]
		var show := Cards.display_name(c.id, c.n).split(" // ")[0]
		has[en] = show
		if L.gc.has(en):
			gc.append(show)
			if L.fast.has(en):
				fast.append(show)
		if L.mld.has(en):
			mld.append(show)
		if k.is_empty():
			continue
		var o := str(k.faces[0].get("or", "")).to_lower()
		var ty: String = k.type
		if ty.contains("Land"):
			n.tierras += c.q
		else:
			cmc += float(k.cmc) * c.q
			spells += c.q
			if o.contains("extra turn"):
				extra.append(show)
			if o.contains("search your library for a card") or o.contains("search your library for an instant") or o.contains("search your library for a creature card") or o.contains("search your library for an artifact") or o.contains("search your library for an enchantment"):
				tutors += 1
			if o.contains("{t}: add") or o.contains("search your library") and o.contains("land") or o.contains("treasure"):
				n.mana += 1
			if o.contains("draw") and not o.contains("draw step"):
				n.robo += 1
			if o.contains("destroy target") or o.contains("exile target") or o.contains("destroy all") or o.contains("exile all") or o.contains("counter target") or o.contains("to its owner's hand"):
				n.quitar += 1
			if ty.contains("Creature"):
				n.criaturas += c.q
	var combos: Array = []
	for p in L.combos:
		if has.has(p[0]) and has.has(p[1]):
			combos.append("%s y %s" % [has[p[0]], has[p[1]]])
	var b := 2
	var why: Array = []
	if gc.size() > 0:
		b = 3
		why.append(("Una carta decisiva (game changer): %s." if gc.size() == 1 else "%d cartas decisivas (game changers): " % gc.size() + "%s.") % ", ".join(gc))
	if fast.size() > 0:
		b = 4
		why.append("Maná rápido: %s." % ", ".join(fast))
	if gc.size() > 3:
		b = 4
	if combos.size() > 0:
		b = maxi(b, 4)
		why.append(("Combo de dos cartas: %s." if combos.size() == 1 else "%d combos de dos cartas: " % combos.size() + "%s.") % "; ".join(combos.slice(0, 4)))
	if extra.size() > 0:
		if extra.size() > 2:
			b = maxi(b, 4)
		why.append("Turnos extra: %s." % ", ".join(extra))
	if gc.size() > 6 or fast.size() > 3:
		b = 5
	if mld.size() > 0:
		b = 5
		why.append("Frena o destruye las tierras: %s." % ", ".join(mld))
	if why.is_empty():
		why.append("No lleva cartas decisivas, combos de dos cartas ni turnos extra. Si es un mazo temático puede ser un 1.")
	n["curva"] = cmc / maxf(1, spells)
	n["tutores"] = tutors
	var est := b
	if int(deck.get("bracket", 0)) > 0:
		b = int(deck.bracket)
	return {"b": b, "est": est, "why": why, "stats": n, "set": int(deck.get("bracket", 0)) > 0}

static func stats_line(m: Dictionary) -> String:
	var s: Dictionary = m.stats
	return "Curva media %s. %d tierras, %d criaturas, %d de maná, %d que roban, %d que quitan o anulan, %d tutores." % [("%.1f" % s.curva).replace(".", ","), s.tierras, s.criaturas, s.mana, s.robo, s.quitar, s.tutores]
