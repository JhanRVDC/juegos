class_name Rules
extends RefCounted
## Lo que otras cartas prohíben, encarecen o permiten, y las otras formas de lanzar una carta.

static var how := {}   # carta -> cómo se ha lanzado ("overload", "kicker"...)
static var cur := ""   # la carta que está haciendo su efecto

static func _boards(g, foes: bool) -> Array:
	var o: Array = []
	for p in g.players():
		if foes and p == g.pid:
			continue
		var s: Dictionary = g.me if p == g.pid else g.state(p)
		for c in s.get("zones", {}).get("bf", []):
			var t := Combat.text(c)
			if t.contains("can't") or t.contains("maximum hand") or t.contains("can cast") or t.contains("untap"):
				o.append([p, c, Combat.rx("\\([^)]*\\)").sub(t, "", true)])
	return o

static func _kind_ok(w: String, ty: String) -> bool:
	w = w.strip_edges()
	return w == "" or (w == "noncreature" and not ty.contains("creature")) or (w != "noncreature" and ty.contains(w)) or (w == "instant or sorcery" and (ty.contains("instant") or ty.contains("sorcery")))

## Quién no deja lanzar esta carta ahora. "" si nadie.
static func forbids(g, c: Dictionary, from: String) -> String:
	var ty: String = str(Cards.face(str(c.get("s", "")), int(c.get("f", 0))).get("type", Cards.db.get(str(c.get("s", "")), {}).get("type", ""))).to_lower()
	ty = str(Cards.db.get(str(c.get("s", "")), {}).get("type", ty)).to_lower().split(" // ")[0]
	var key: String = g._turn_key()
	var cs: Array = g.me.get("cs", ["", 0, 0])
	var n: int = int(cs[1]) if cs[0] == key else 0
	var nn: int = int(cs[2]) if cs[0] == key else 0
	for p in g.players():
		if p == g.pid:
			continue
		var b: Array = g.state(p).get("ban", [])
		if b.size() == 3 and b[0] == key and b[2].has(g.pid) and _kind_ok(b[1], ty):
			return g.pname(p)
	for q in _boards(g, false):
		var foe: bool = q[0] != g.pid
		var t: String = q[2]
		var nm: String = Cards.display_name(str(q[1].get("s", "")), str(q[1].get("n", "")))
		if foe and g.table.active == q[0] and Combat.rx("opponents can't cast spells during your turn|during your turn, (?:your opponents|players) can't cast spells").search(t):
			return nm
		if foe and from != "hand" and Combat.rx("opponents can't cast spells from anywhere other than their hands").search(t):
			return nm
		if foe and g.table.active != g.pid and Combat.rx("opponent can cast spells only any time they could cast a sorcery").search(t):
			return nm
		var m := Combat.rx("(each opponent|each player|players|your opponents) can't cast more than one (noncreature )?spells? each turn").search(t)
		if m and (foe or not m.get_string(1).contains("opponent")) and (nn if m.get_string(2) != "" else n) >= 1 and (m.get_string(2) == "" or not ty.contains("creature")):
			return nm
		m = Combat.rx("(?:^|\\n)(your opponents|players|each opponent) can't cast (noncreature |creature |artifact |instant or sorcery )?spells(?=\\.|\\n|$)").search(t)
		if m and (foe or m.get_string(1) == "players") and _kind_ok(m.get_string(2), ty):
			return nm
		m = Combat.rx("(each player|players|your opponents) can't cast spells (?:from graveyards|from graveyards or libraries)").search(t)
		if m and from in ["gy", "lib"] and (foe or not m.get_string(1).contains("opponent")):
			return nm
	return ""

## Cuenta lo lanzado este turno.
static func count_cast(g, c: Dictionary) -> void:
	var key: String = g._turn_key()
	var cs: Array = g.me.get("cs", ["", 0, 0])
	if cs[0] != key:
		cs = [key, 0, 0]
	var ty := str(Cards.db.get(str(c.get("s", "")), {}).get("type", "")).split(" // ")[0]
	g.me["cs"] = [key, int(cs[1]) + 1, int(cs[2]) + (0 if ty.contains("Creature") else 1)]

## ¿No se puede contrarrestar este hechizo de este jugador?
static func sure(g, p: String, c: Dictionary) -> bool:
	if Combat.rx("(?:this spell|" + Combat.rx("[^a-z0-9 ,']").sub(str(c.get("n", "~~")).to_lower(), ".", true) + "|~) can't be countered").search(Combat.text(c)):
		return true
	var s: Dictionary = g.me if p == g.pid else g.state(p)
	if str(s.get("sure", "")) == g._turn_key():
		return true
	var ty := str(Cards.db.get(str(c.get("s", "")), {}).get("type", "")).to_lower()
	for q in s.get("zones", {}).get("bf", []):
		for m in Combat.rx("(?:^|\\n|\\. )([a-z ]*?)spells you (?:control|cast) can't be countered").search_all(Combat.text(q)):
			var w := m.get_string(1).strip_edges()
			if w == "" or Purse._covers(w + " ", c, ty, q):
				return true
	return false

## Lo que hay que pagar por cada criatura que ataque a ese jugador.
static func toll(g, p: String) -> int:
	var n := 0
	var s: Dictionary = g.me if p == g.pid else g.state(p)
	for c in s.get("zones", {}).get("bf", []):
		var t := Combat.text(c)
		var m := Combat.rx("creatures can't attack you(?: or (?:a )?planeswalkers? you control)? unless their controller pays \\{(\\d+|x)\\} for each").search(t)
		if m == null:
			continue
		if m.get_string(1) == "x":
			n += s.zones.bf.filter(func(q): return str(Cards.db.get(str(q.get("s", "")), {}).get("type", "")).contains("Enchantment")).size()
		else:
			n += int(m.get_string(1))
	return n

## ¿Se queda girada en mi paso de enderezar?
static func stuck(g, c: Dictionary) -> bool:
	if c.get("nu", false):
		return true
	if c.has("nu1"):
		c.erase("nu1")
		return true
	if g.is_creature(c) and g.players().any(func(p): return Extra.said(p).contains("creatures don't untap during their controllers' untap steps")):
		return true
	var t := Combat.text(c)
	if t.contains("untap during your untap step") and Combat.rx("(?:this [a-z]+|~|" + Combat.rx("[^a-z0-9 ,']").sub(str(c.get("n", "~~")).to_lower().get_slice(",", 0), ".", true) + ") doesn't untap during your untap step").search(t):
		return true
	for p in g.players():
		var s: Dictionary = g.me if p == g.pid else g.state(p)
		for q in s.get("zones", {}).get("bf", []):
			if q.get("a", "") == c.u and Combat.rx("(?:enchanted|equipped) (?:creature|permanent|artifact|land) doesn't untap during its controller's untap step").search(Combat.text(q)):
				return true
	return false

## Cartas con las que se puede acabar el turno.
static func max_hand(g) -> int:
	if g.me.get("nomax", false):
		return 999
	var n := 7
	for q in _boards(g, false):
		if q[0] == g.pid and Combat.rx("you have no maximum hand size|players have no maximum hand size").search(q[2]) or q[2].contains("players have no maximum hand size"):
			return 999
		var m := Combat.rx("each opponent's maximum hand size is reduced by (one|two|three|four|five|six|seven)").search(q[2])
		if m and q[0] != g.pid:
			n -= int(Watch.NUM[m.get_string(1)])
	return maxi(0, n)

## Lo mío que se endereza en el turno de otro (Seedborn Muse y parecidas).
static func others_untap(g) -> Array:
	var o: Array = []
	for q in g.me.zones.bf:
		var m := Combat.rx("untap (?:all ([a-z ]+?) you control|(~|this [a-z]+)) during each other player's untap step").search(Combat.text(q))
		if m == null:
			continue
		for c in g.me.zones.bf:
			if c.t and (c.u == q.u if m.get_string(1) == "" else More.fits(c, More.one(m.get_string(1)), "")):
				o.append(c.u)
	return o

# ---------------------------------------------------------------- formas de lanzarla

const ALT := {"overload": "Sobrecarga: a todos en vez de a uno", "evoke": "Evocar: entra, hace su efecto y se sacrifica", "dash": "Dash: con prisa, y vuelve a la mano al acabar el turno", "blitz": "Blitz: con prisa, y se sacrifica al acabar el turno", "bestow": "Como aura (bestow)", "spectacle": "Spectacle", "surge": "Surge", "prowl": "Prowl", "warp": "Warp: se exilia al acabar el turno", "emerge": "Emerge", "miracle": "Miracle", "madness": "Madness", "cleave": "Cleave: sin lo que va entre corchetes", "flashback": "Retrospectiva", "harmonize": "Harmonize", "freerunning": "Freerunning", "mayhem": "Mayhem", "more than meets the eye": "Transformada (More Than Meets the Eye)"}
const PLUS := {"kicker": "Con estímulo", "multikicker": "Con estímulo múltiple", "buyback": "Con buyback: vuelve a la mano", "entwine": "Las dos opciones (entwine)", "offspring": "Con offspring: además una copia 1/1", "squad": "Con squad", "replicate": "Con replicate"}

## [{k, label, cost, extra, do}]: cost "" es gratis; null, su coste normal.
static func ways(c: Dictionary, from: String) -> Array:
	var t := Combat.rx("\\([^)]*\\)").sub(Combat.text(c), "", true)
	var o: Array = []
	if from in ["hand", "cmd"]:
		o.append({"k": "", "label": "Normal", "cost": null, "extra": "", "do": ""})
		var sd := Extra.said()
		if from == "hand" and sd.contains("you may cast spells from your hand without paying their mana costs") or Combat.rx("you may pay \\{0\\} rather than pay the mana cost for ([a-z]+) creature spells you cast").search(sd) and Watch._types(c).to_lower().contains(Combat.rx("mana cost for ([a-z]+) creature spells you cast").search(sd).get_string(1)):
			o.append({"k": "free", "label": "Sin pagar", "cost": "", "extra": "", "do": ""})
		elif c.get("free", false):
			o.append({"k": "free", "label": "Sin pagar", "cost": "", "extra": "", "do": ""})
	if int(c.get("f", 0)) > 0:
		return o
	for k in ALT:
		if (k in ["flashback", "harmonize", "mayhem"]) != (from == "gy"):
			continue
		var m := Combat.rx("(?:^|\\n|, )" + k + "(?: |—)((?:\\{[^}]+\\})+)?([^\\n]*)").search(t)
		if m:
			var more := m.get_string(2).trim_prefix(",").trim_suffix(".").strip_edges()
			if m.get_string(1) == "" and more == "":
				continue
			o.append({"k": k, "label": ALT[k], "cost": m.get_string(1).to_upper(), "extra": "", "do": more})
	for k in PLUS:
		if from == "gy":
			break
		var m := Combat.rx("(?:^|\\n|, )" + k + "(?: |—)((?:\\{[^}]+\\})+)?([^\\n]*)").search(t)
		if m:
			var more := m.get_string(2).trim_prefix(",").trim_suffix(".").strip_edges()
			if more.begins_with("and/or"):
				more = ""
			o.append({"k": k, "label": PLUS[k], "cost": null, "extra": m.get_string(1).to_upper(), "do": more})
	if from in ["gy", "lib"]:
		var ok = Extra.lets(c, from)
		if ok != null:
			o.append({"k": "gyc", "label": "Desde el cementerio" if from == "gy" else "Desde arriba de la biblioteca", "cost": "" if str(ok) == "life" else null, "extra": "", "do": ("pay %d life" % int(Cards.db.get(str(c.get("s", "")), {}).get("cmc", 0))) if str(ok) == "life" else str(ok)})
	if from == "gy":
		var fb: Array = Game.me.get("fbk", [])
		var fast: bool = Combat.rx("Instant|Sorcery").search(str(Cards.db.get(str(c.get("s", "")), {}).get("type", ""))) != null
		if fb.size() == 2 and fb[0] == Game._turn_key() and fast and (fb[1] == "all" or fb[1] == c.get("u", "")):
			o.append({"k": "flashback", "label": ALT.flashback, "cost": null, "extra": "", "do": ""})
		var m := Combat.rx("(?:^|\\n)escape—((?:\\{[^}]+\\})+), (exile [^\\n.]*)").search(t)
		if m:
			o.append({"k": "escape", "label": "Escapar", "cost": m.get_string(1).to_upper(), "extra": "", "do": m.get_string(2)})
		if Combat.rx("(?:^|\\n)jump-start").search(t):
			o.append({"k": "jump-start", "label": "Jump-start", "cost": null, "extra": "", "do": "discard a card"})
		if Combat.rx("(?:^|\\n)retrace").search(t):
			o.append({"k": "retrace", "label": "Retrace", "cost": null, "extra": "", "do": "discard a land card"})
		return o
	var cmd := Combat.rx("if you control a commander, you may cast this spell without paying its mana cost").search(t)
	if cmd and Game.me.zones.bf.any(func(q): return q.get("cm", false)):
		o.append({"k": "free", "label": "Gratis: controlas a tu comandante", "cost": "", "extra": "", "do": ""})
	var alt := Combat.rx("(?:if ([^,.\\n]+), )?you may ([^.\\n]+?) rather than pay (?:this spell's|~'s|its) mana cost").search(t)
	if alt:
		var ok = true if alt.get_string(1) == "" else Watch.known(alt.get_string(1))
		if ok == null or ok:
			var what := alt.get_string(2)
			var mana := Combat.rx("^pay ((?:\\{[^}]+\\})+)(?:,? and |, )?(.*)$").search(what)
			o.append({"k": "alt", "label": what, "raw": true, "cost": mana.get_string(1).to_upper() if mana else "", "extra": "", "do": mana.get_string(2) if mana else what})
	return o

static func flag(u: String) -> String:
	return str(how.get(u, ""))

## ¿Tengo algo con lo que responder? No mira si me llega el maná.
static func can_answer() -> bool:
	var all := "\n".join(Game.me.zones.bf.map(func(c): return Combat.text(c)))
	var fast: bool = Combat.rx("cast [^.\\n]*as though (?:they|it) had flash|any time you could cast an instant").search(all) != null
	for z in ["hand", "cmd", "gy"]:
		for c in Game.me.zones[z]:
			var ty := str(Cards.db.get(str(c.get("s", "")), {}).get("type", ""))
			var t := Combat.text(c)
			var quick: bool = ty.contains("Instant") or Combat.rx("(^|\\n|, )flash(\\n|,| \\(|$)").search(t) != null
			if z == "gy":
				if quick and Combat.rx("(^|\\n)(flashback|escape|jump-start|retrace|harmonize)").search(t):
					return true
			elif quick or fast and not ty.contains("Land"):
				return true
			for a in Resolver.abilities(c):
				if a.zone == z and _quick(a, t):
					return true
	for c in Game.me.zones.bf:
		var t := Combat.text(c)
		for a in Resolver.abilities(c):
			if a.zone == "bf" and not (c.t and a.cost.contains("{t}")) and _quick(a, t):
				return true
	return false

## Una habilidad que se puede usar en el turno de otro y no solo da maná.
static func _quick(a: Dictionary, t: String) -> bool:
	if a.eff == "equip" or a.eff.begins_with("add ") or Combat.rx("^[+−-]?(\\d+|x)$").search(a.cost) or a.text.to_lower().contains("as a sorcery") or a.text.to_lower().contains("during your turn"):
		return false
	return not (a.text.begins_with("Unearth") or a.text.begins_with("Embalm") or a.text.begins_with("Eternalize") or a.text.begins_with("Transmute") or a.text.begins_with("Scavenge"))

## Protección hasta mi próximo turno: el daño no me llega.
static func safe(g) -> bool:
	if g == Game and Combat.rx("prevent all damage that would be dealt to you(?:\\.|\\n|$)").search(Extra.said()):
		return true
	if not g.me.has("safe"):
		return false
	if g.table.active == g.pid and int(g.table.turn) > int(g.me.safe):
		g.me.erase("safe")
		return false
	return true

## Lo que se dejó para más adelante y ya toca.
static func due() -> Array:
	var now := Game._turn_key()
	var ph := int(Game.table.phase)
	return Game.me.get("dly", []).filter(func(d):
		var w := str(d.w)
		var same: bool = d.key == now
		var my: bool = not w.begins_with("your") or Game.table.active == Game.pid
		if w == "end of combat":
			return ph >= 5 or not same
		if w.contains("upkeep"):
			return not same and my and ph >= 1
		if w.contains("main"):
			return my and ph >= 3 and (not same or int(d.ph) < 3)
		if int(d.ph) >= 6:
			return not same and my and ph >= 6
		return my and ph >= 6 or not same and not w.begins_with("your"))
