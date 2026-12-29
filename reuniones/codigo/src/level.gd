class_name Level
extends RefCounted
## Mide un mazo: bracket estimado con las reglas de diciembre de 2026 y el porqué.

const NAMES := {1: "Exhibition", 2: "Battlecruiser", 3: "Clash", 4: "High-Power", 5: "Unlimited"}
static var _d := {}

static func data() -> Dictionary:
	if _d.is_empty():
		var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://niveles.json"))
		for k in ["gc", "fast", "mld", "comunes"]:
			_d[k] = {}
			for n in j[k]:
				_d[k][n] = true
		_d["combos"] = j.combos
		_d["m"] = j.modelo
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
	var out := {"b": b, "est": est, "why": why, "stats": n, "set": int(deck.get("bracket", 0)) > 0}
	out.merge(fine(deck))
	return out

static func stats_line(m: Dictionary) -> String:
	var s: Dictionary = m.stats
	return "Curva media %s. %d tierras, %d criaturas, %d de maná, %d que roban, %d que quitan o anulan, %d tutores." % [("%.1f" % s.curva).replace(".", ","), s.tierras, s.criaturas, s.mana, s.robo, s.quitar, s.tutores]

# ---------------------------------------------------------------- nivel fino
# De 1 a 10, ajustado con 1385 mazos públicos de Archidekt repartidos por bracket.
# Dos medidas mezcladas: lo que separa unos brackets de otros y lo bien montado que está.

const AXES := [["velocidad", "Velocidad"], ["constancia", "Constancia"], ["sinergia", "Sinergia"], ["interaccion", "Interacción"], ["remate", "Remate"]]
static var _seen := {}

static func _by(v: float, t: Array) -> float:
	return t[mini(int(v), t.size() - 1)]

static func _hit(o: String, p: String) -> bool:
	return Combat.rx(p).search(o) != null

const LANDS := "search your library for[^.\\n]*(land|forest|plains|island|swamp|mountain)"

## Lo que cuenta una carta por su texto. Se guarda, que es siempre lo mismo.
static func _card(k: Dictionary) -> Dictionary:
	if _seen.has(k.id):
		return _seen[k.id]
	var o := ""
	for f in k.faces:
		o += str(f.get("or", "")).to_lower() + "\n"
	var ty: String = k.type.split(" // ")[0]
	var v := float(k.cmc)
	var e := {"land": ty.contains("Land") and not ty.contains("Creature"), "v": v}
	if e.land:
		e["slow"] = _hit(o, "enters( the battlefield)? tapped(?! unless)") and not o.contains("you may pay") and not o.contains("if you don't")
	else:
		var land := _hit(o, LANDS)
		if _hit(o, "\\{t\\}[^\\n.]*: add|\\badd (\\{|one mana|two mana|three mana|x mana|an amount)|create (a|two|three|x|that many)[^.\\n]* treasure|" + LANDS + "[^.\\n]*battlefield"):
			e["rampa"] = _by(v, [3.0, 2.2, 1.4, 0.7, 0.35, 0.2])
		if _hit(o, "draws? (a|two|three|four|five|six|seven|x|that many|cards)"):
			e["robo"] = _by(v, [1.8, 1.6, 1.3, 1.1, 0.8, 0.6])
		if not land and _hit(o, "search your library for (a|an|up to \\w+)( [\\w-]+){0,4} cards?"):
			e["tutor"] = _by(v, [2.4, 2.2, 1.8, 1.2, 0.9, 0.6])
		if _hit(o, "(destroy|exile) target|to its owner.s hand|deals? [\\dx]+ damage to (any target|target creature)|target (player|opponent) sacrifices"):
			e["quitar"] = _by(v, [1.8, 1.6, 1.3, 0.9, 0.6, 0.35])
		if o.contains("counter target"):
			e["contra"] = _by(v, [2.0, 1.8, 1.4, 1.0, 0.6, 0.4])
		if _hit(o, "rather than pay|without paying its mana cost, if|if you control a commander, you may cast"):
			e["gratis"] = 1.0
		if _hit(o, "(destroy|exile) (all|each)|all creatures get -"):
			e["barrer"] = 1.0
		if o.contains("extra turn"):
			e["turnos"] = 1.0
		if _hit(o, "opponents can.t|cost \\{\\d\\} more|don.t untap|can.t cast more than one|players can.t"):
			e["frenos"] = 0.7
		# sinergia: qué temas aprovecha y cuáles alimenta
		var t := ty.split("—")[0].strip_edges().to_lower() + "\n" + o
		var uses: Array = []
		var feeds: Array = []
		for x in data().m.temas:
			uses.append(1 if _hit(o, x[1]) else 0)
			feeds.append(1 if _hit(t, x[2]) else 0)
		e["uses"] = uses
		e["feeds"] = feeds
		e["o"] = o
		e["sub"] = Array(ty.split("—")[1].strip_edges().to_lower().split(" ", false)) if ty.contains("—") and ty.contains("Creature") else []
	_seen[k.id] = e
	return e

## Medidas en bruto y ya acotadas, en el orden del modelo.
static func traits(deck: Dictionary) -> Dictionary:
	var L := data()
	var r := {"tierras": 0.0, "giradas": 0.0, "rampa": 0.0, "rapido": 0.0, "curva": 0.0, "gordas": 0.0, "robo": 0.0, "tutor": 0.0, "quitar": 0.0,
		"contra": 0.0, "gratis": 0.0, "barrer": 0.0, "combos": 0.0, "gc": 0.0, "turnos": 0.0, "frenos": 0.0, "baratas": 0.0}
	var has := {}
	var sp := 0
	var rare := 0.0
	for c in deck.cards:
		var k: Dictionary = Cards.db.get(c.id, {})
		if k.is_empty():
			continue
		var en: String = str(k.n).split(" // ")[0]
		has[en] = float(k.cmc)
		if not str(k.type).begins_with("Basic") and not (int(k.rk) in range(1, 8001) if int(k.get("rk", 0)) > 0 else L.comunes.has(en)):
			rare += c.q
		r.gc += 1.0 if L.gc.has(en) else 0.0
		r.rapido += 1.0 if L.fast.has(en) else 0.0
		r.frenos += 1.0 if L.mld.has(en) else 0.0
		var e := _card(k)
		if e.land:
			r.tierras += c.q
			r.giradas += c.q if e.slow else 0
			continue
		sp += c.q
		r.curva += e.v * c.q
		r.gordas += c.q if e.v >= 6 else 0
		r.baratas += c.q if e.v <= 2 else 0
		for x in ["rampa", "robo", "tutor", "quitar", "contra", "gratis", "barrer", "turnos", "frenos"]:
			r[x] += float(e.get(x, 0.0)) * c.q
	for p in L.combos:
		if has.has(p[0]) and has.has(p[1]):
			r.combos += maxf(0.3, 1.6 - (has[p[0]] + has[p[1]]) * 0.1)
	r.combos = log(1.0 + r.combos)
	r.curva /= maxf(1, sp)
	var t: float = r.tierras
	return {"rampa": minf(r.rampa, 36) / 10, "rapido": minf(r.rapido, 6) / 2, "curva": -clampf(r.curva, 1.5, 4.5), "baratas": minf(r.baratas, 50) / 10,
		"gordas": -minf(r.gordas, 14) / 5, "robo": minf(r.robo, 24) / 8, "tutor": sqrt(minf(r.tutor, 24)), "tierras": -minf(absf(t - 35) if t > 38 or t < 27 else 0.0, 25) / 10,
		"giradas": -minf(r.giradas, 14) / 5, "quitar": minf(r.quitar, 16) / 5, "contra": sqrt(minf(r.contra, 14)), "gratis": sqrt(minf(r.gratis, 8)), "barrer": minf(r.barrer, 5) / 3,
		"combos": minf(r.combos, 2.5), "gc": sqrt(minf(r.gc, 20)), "turnos": minf(r.turnos, 3) / 2, "frenos": sqrt(minf(r.frenos, 8)),
		"sinergia": _synergy(deck).v, "raras": -minf(rare / 10, 6)}

const TRIBAL := "Tribal"

## Cuánto se ayudan las cartas entre sí: por cada tema, las que lo aprovechan por las que
## lo alimentan, comparado con lo normal. Cuenta más si el comandante va de eso.
static func _synergy(deck: Dictionary) -> Dictionary:
	var M: Dictionary = data().m
	var n: int = M.temas.size()
	var uses: Array = []
	var feeds: Array = []
	var cmd: Array = []
	for i in n:
		uses.append(0.0)
		feeds.append(0.0)
		cmd.append(0.0)
	var sub := {}
	var texts: Array = []
	for c in deck.cards:
		var k: Dictionary = Cards.db.get(c.id, {})
		if k.is_empty():
			continue
		var e := _card(k)
		if e.land:
			continue
		var q: int = mini(c.q, 30)
		for i in n:
			uses[i] += e.uses[i] * q
			feeds[i] += e.feeds[i] * q
			if c.cmd and e.uses[i] + e.feeds[i] > 0:
				cmd[i] = 1.0
		for s in e["sub"]:
			sub[s] = int(sub.get(s, 0)) + q
		texts.append([e.o, q, c.cmd])
	var score: Array = []
	for i in n:
		score.append((sqrt(minf(uses[i], 30) * minf(feeds[i], 45)) - float(M.tm[i])) / float(M.ts[i]) + 0.6 * cmd[i])
	var kin := sub.keys()
	kin.sort_custom(func(a, b): return sub[a] > sub[b])
	var best := 0.0
	var mine := 0.0
	var who := ""
	for s in kin.slice(0, 3):
		if s == "human" and sub[s] < 18:
			continue
		var p: String = "\\b" + s + "(s|es)?\\b" if not s.ends_with("f") else "\\b" + s.left(-1) + "(f|ves)\\b"
		var pp := 0
		var led := false
		for t in texts:
			if _hit(t[0], p):
				pp += t[1]
				led = led or t[2]
		var x := sqrt(minf(pp, 30) * minf(sub[s], 45))
		if x > best:
			best = x
			mine = 1.0 if led else 0.0
			who = s
	score.append((best - float(M.tm[n])) / float(M.ts[n]) + 0.6 * mine)
	var top := score.duplicate()
	top.sort()
	var i := score.find(top[-1])
	return {"v": top[-1] + 0.35 * maxf(0, top[-2]), "tema": TRIBAL if i == n else M.temas[i][0], "tribu": who if i == n else ""}

const THEMES := {"fichas": "Fichas", "contadores": "Contadores", "sacrificio": "Sacrificio", "cementerio": "Cementerio", "hechizos": "Hechizos", "artefactos": "Artefactos",
	"encantamientos": "Encantamientos", "tierras": "Tierras", "parpadeo": "Entradas al campo", "vida": "Ganar vidas", "equipo": "Auras y equipos", "combate": "Combate", "veneno": "Veneno", "robo": "Robar cartas", "Tribal": "Tribal"}

static func _curve(x: float, xs: Array, ys: Array) -> float:
	for i in range(1, xs.size()):
		if x <= xs[i]:
			return lerpf(ys[i - 1], ys[i], clampf(inverse_lerp(xs[i - 1], xs[i], x) if xs[i] > xs[i - 1] else 1.0, 0, 1))
	return ys[-1]

## {lv: 1 a 10, axes: {velocidad: 0 a 10...}, tips: [...]}
static var _done := {}
static var _dirty := false

static func _file() -> String:
	return "user://niveles_%d.json" % Boot.CODE

## Se guarda en el disco: con muchos mazos, calcularlos todos al abrir se notaría.
static func fine(deck: Dictionary) -> Dictionary:
	if _done.is_empty() and FileAccess.file_exists(_file()):
		var j = JSON.parse_string(FileAccess.get_file_as_string(_file()))
		if j is Dictionary:
			_done = j
	var key := str(hash(deck.cards.map(func(c): return [c.id, int(c.q), bool(c.cmd), Cards.db.has(c.id)])))
	if not _done.has(key):
		if _done.size() > 600:
			_done.clear()
		_done[key] = _fine(deck)
		if not _dirty:
			_dirty = true
			_save.call_deferred()
	return _done[key].duplicate(true)

static func _save() -> void:
	_dirty = false
	var f := FileAccess.open(_file(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_done))

static func _fine(deck: Dictionary) -> Dictionary:
	var M: Dictionary = data().m
	var z := traits(deck)
	var v := {}
	var f: float = M.c
	for i in M.orden.size():
		var k: String = M.orden[i]
		f += float(M.w[i]) * z[k]
		v[k] = clampf((z[k] - float(M.mu[i])) / float(M.sd[i]), -2.5, 2.5)
	var ax := {}
	var build := 0.0
	for a in M.ejes:
		var s := 0.0
		for k in M.ejes[a].w:
			s += v[k] * float(M.ejes[a].w[k])
		if a != "remate":
			build += s
		ax[a] = _curve(s, M.ejes[a].q, range(0, 11))
	f += float(M.mez) * (build - float(M.bm)) / float(M.bs)
	var lv: float
	if f < M.med[0]:
		lv = maxf(1, 2 - (float(M.med[0]) - f) * 1.2)
	elif f > M.med[4]:
		lv = minf(10, 9 + f - float(M.med[4]))
	else:
		lv = _curve(f, M.med, M.anc)
	var sy := _synergy(deck)
	return {"lv": snappedf(lv, 0.1), "axes": ax, "tips": _tips(v), "tema": THEMES[sy.tema], "tribu": sy.tribu}

const HELP := {"rampa": ["Acelera bien", "Más maná barato, de coste 2 o menos"], "curva": ["Curva baja", "Cartas más baratas"], "robo": ["Roba mucho", "Más robo de cartas"],
	"tutor": ["Encuentra lo que busca", "Algún tutor"], "tierras": ["", "Un número de tierras más normal, entre 34 y 38"], "giradas": ["Pocas tierras giradas", "Menos tierras que entran giradas"],
	"quitar": ["Buena interacción", "Más cartas para quitar amenazas"], "combos": ["Cierra con combos", ""], "gc": ["Lleva cartas decisivas", ""],
	"sinergia": ["Las cartas se ayudan entre sí", "Más cartas del mismo tema"], "raras": ["", "Cambiar cartas que casi nadie juega por otras más probadas"]}

## Lo que más lo sube y lo que más lo frena.
static func _tips(v: Dictionary) -> Array:
	var l: Array = HELP.keys()
	l.sort_custom(func(a, b): return v[a] > v[b])
	var up: Array = l.filter(func(k): return v[k] > 0.7 and HELP[k][0] != "").slice(0, 2).map(func(k): return HELP[k][0])
	l.reverse()
	var down: Array = l.filter(func(k): return v[k] < -0.6 and HELP[k][1] != "").slice(0, 2).map(func(k): return HELP[k][1])
	return [up, down]

static func num(x: float) -> String:
	return ("%.1f" % x).replace(".", ",")
