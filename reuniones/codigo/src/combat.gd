class_name Combat
extends RefCounted
## Cuentas de combate y valor de las cartas, para la IA y para el panel de bloqueos.

## El texto en inglés tal cual, con mayúsculas.
static func raw(c: Dictionary) -> String:
	if c.has("x"):
		return str(c.x.get("text", ""))
	var f := Cards.face(str(c.get("s", "")), int(c.get("f", 0)))
	return str(f.get("or", f.get("text", "")))

static func text(c: Dictionary) -> String:
	if c.has("x"):
		return str(c.x.get("text", "")).to_lower()
	var f := Cards.face(str(c.get("s", "")), int(c.get("f", 0)))
	var t := str(f.get("or", f.get("text", ""))).to_lower()
	if t.contains("+ | "):
		# estación: cada línea vale a partir de tantos contadores de carga
		var have := int(c.get("c", {}).get("carga", 0))
		t = "\n".join(Array(t.split("\n")).filter(func(l): return not l.contains("+ | ") or have >= int(l.get_slice("+", 0))).map(func(l): return l.get_slice("+ | ", 1) if l.contains("+ | ") else l))
	return Kin.fill(c, t)

static var _rx := {}
static func rx(p: String) -> RegEx:
	if not _rx.has(p):
		_rx[p] = RegEx.create_from_string(p)
	return _rx[p]

## ¿Tiene esa habilidad (en inglés) escrita como palabra clave?
static func own(c: Dictionary, kw: String) -> bool:
	return rx("(^|\\n|, |; )" + kw + "(,|;|\\n|$| \\(| and)").search(text(c)) != null

## Suya o de prestado, por otra carta o puesta a mano.
static func has(c: Dictionary, kw: String) -> bool:
	if c.get("lk", []).has(kw):
		return false
	return own(c, kw) and not Aura.blank(c) or c.has("u") and Aura.gained(c).has(kw)

static func num(v, n := 0) -> int:
	return int(str(v)) if str(v).is_valid_int() else n

## Lo que suman los contadores (+1/+1, +1/+0...), lo de este turno y lo fijo.
static func extra(c: Dictionary) -> Vector2i:
	var v := Vector2i.ZERO
	var k: Dictionary = c.get("c", {})
	for x in k:
		var m := rx("^([+-]\\d+)/([+-]\\d+)$").search(str(x))
		if m:
			v += Vector2i(int(m.get_string(1)), int(m.get_string(2))) * int(k[x])
	for f in ["tp", "pp"]:
		if c.has(f):
			v += Vector2i(int(c[f][0]), int(c[f][1]))
	return v

## Fuerza y resistencia con contadores, equipos y lo que da su dueño a todas.
static func pt(c: Dictionary, _board := []) -> Vector2i:
	if c.has("vp"):
		return Vector2i(num(c.vp[0]), num(c.vp[1]))
	if c.has("eng"):
		return Vector2i.ZERO
	if c.get("fd", false):
		return Vector2i(2, 2)
	var f: Dictionary = c.x if c.has("x") else Cards.face(str(c.get("s", "")), int(c.get("f", 0)))
	var v := Vector2i(num(f.get("p", ""), 1), num(f.get("t", ""), 1))
	if c.has("u"):
		var b := Aura.becomes(c)
		if b.has("p") and str(f.get("p", "")) == "":
			v = Vector2i(b.p, b.t)
	if str(f.get("p", "")).contains("*") or str(f.get("t", "")).contains("*"):
		var st := More.star(c)
		v = Vector2i(int(st.get("p", v.x)), int(st.get("t", v.y)))
	v = base(c, v)
	v += extra(c)
	if c.has("u"):
		v += Aura.bonus(c)
	return v

## La fuerza y resistencia base, si se le ha cambiado a mano.
static func base(c: Dictionary, v: Vector2i) -> Vector2i:
	if c.has("u"):
		for x in Aura.all():
			if x[2].get("who", "") == "host" and x[2].has("bp") and x[1].get("a", "") == c.u:
				return Vector2i(int(x[2].bp), int(x[2].bt))
	for k in ["bt", "bp"]:
		if c.has(k):
			return Vector2i(int(c[k][0]), int(c[k][1]))
	return v

static func worth(c: Dictionary) -> float:
	var k: Dictionary = Cards.db.get(str(c.get("s", "")), {})
	var ty: String = str(k.get("type", ""))
	if ty.contains("Land") and not ty.contains("Creature"):
		return 0.5
	var v := float(k.get("cmc", 0)) + (0.0 if not c.get("k", false) else 0.6)
	var p := num(Cards.face(str(c.get("s", "")), int(c.get("f", 0))).get("p", "")) if not c.has("x") else num(c.x.get("p", ""))
	v += p * 0.5 + (2.5 if c.get("cm", false) else 0.0) + (2.0 if ty.contains("Planeswalker") else 0.0)
	return v + int(c.get("c", {}).get("+1/+1", 0)) * 0.7

static func can_block(b: Dictionary, a: Dictionary) -> bool:
	var key: String = Game._turn_key()
	if a.get("ub", "") == key or b.get("nb", "") == key or Extra.barred(b, "block"):
		return false
	for p in Game.players():
		for q in Game.state(p).get("zones", {}).get("bf", []):
			if q.get("a", "") == a.get("u", "?") and rx("(?:equipped|enchanted) creature (?:[^.\\n]* and )?can't be blocked").search(text(q)):
				return false
			if q.get("a", "") == b.get("u", "?") and rx("(?:equipped|enchanted) creature can't (?:attack or )?block").search(text(q)):
				return false
	if (a.has("rb") or text(a).contains("can't be blocked by creatures with greater power") or has(a, "skulk")) and Watch.power(b) > Watch.power(a):
		return false
	if has(a, "shadow") != has(b, "shadow"):
		return false
	if b.get("t", false) or has(b, "decayed") or text(b).contains("can't block"):
		return false
	var t := text(a)
	if t.contains("can't be blocked except by") and not (rx("except by creatures with flying or reach").search(t) and (has(b, "flying") or has(b, "reach"))) and not (rx("except by creatures with flying(?! or)").search(t) and has(b, "flying")):
		return false
	var pw := rx("can't be blocked by creatures with power (\\d+) or (less|greater)").search(t)
	if pw and (Watch.power(b) <= int(pw.get_string(1)) if pw.get_string(2) == "less" else Watch.power(b) >= int(pw.get_string(1))):
		return false
	var af := Game.find_any(str(a.get("u", "")))
	if not af.is_empty():
		var said := Extra.said(af[0])
		if said.contains("creatures you control with power or toughness 1 or less can't be blocked") and mini(pt(a).x, pt(a).y) <= 1:
			return false
		if said.contains("creatures you control with +1/+1 counters on them can't be blocked") and int(a.get("c", {}).get("+1/+1", 0)) > 0:
			return false
		var gv := rx("creatures you control with power (\\d+) or less can't be blocked by creatures with power (\\d+) or greater").search(Extra.said(af[0]))
		if gv and Watch.power(a) <= int(gv.get_string(1)) and Watch.power(b) >= int(gv.get_string(2)):
			return false
	if has(a, "fear") and not Watch._types(b).contains("Artifact") and not Watch._colors(b).has("B"):
		return false
	if has(a, "intimidate") and not Watch._types(b).contains("Artifact") and not Watch._colors(a).any(func(x): return Watch._colors(b).has(x)):
		return false
	for l in ["island", "swamp", "forest", "mountain", "plains"]:
		if has(a, l + "walk"):
			var fb := Game.find_any(str(b.get("u", "")))
			if not fb.is_empty() and Game.state(fb[0]).get("zones", {}).get("bf", []).any(func(q): return Watch._types(q).to_lower().contains(l)):
				return false
	if not af.is_empty():
		var sa := Extra.said(af[0])
		if sa.contains("your opponents can't block with creatures with even mana values") and int(Cards.db.get(str(b.get("s", "")), {}).get("cmc", 0)) % 2 == 0:
			return false
		if sa.contains("creatures with power less than ") and sa.contains("can't block creatures you control"):
			for q in Game.state(af[0]).zones.bf:
				if Combat.text(q).contains("creatures with power less than ") and Watch.power(b) < pt(q).x:
					return false
	if t.contains("can't block and can't be blocked"):
		return false
	if t.contains("can't be blocked.") or has(a, "shadow") or has(a, "horsemanship") or has(a, "menace"):
		return false
	if has(a, "flying") and not has(b, "flying") and not has(b, "reach"):
		return false
	return true

## pairs: [[atacante, bloqueador o {}]]. Devuelve daño, muertos de cada lado, etc.
static func resolve(pairs: Array, ab: Array, bb: Array) -> Dictionary:
	var r := {"dmg": 0, "cmd": {}, "da": [], "db": [], "gain": 0, "poison": 0, "ha": [], "hb": []}
	var fg := Game.find_any(str(pairs[0][0].get("u", ""))) if pairs.size() > 0 else []
	if Game.me.get("fog", "") == Game._turn_key() and not (fg.size() > 0 and Combat.rx("(?:combat )?damage (?:that would be dealt by creatures you control )?can't be prevented").search(Extra.said(fg[0]))):
		return r
	var fo := Game.find_any(str(pairs[0][0].get("u", ""))) if pairs.size() > 0 else []
	var foe: String = fo[0] if fo.size() > 0 else ""
	var iroas: bool = foe != "" and Extra.said(foe).contains("prevent all damage that would be dealt to attacking creatures you control")
	var safe_me: bool = Game.me.get("fogme", "") == Game._turn_key()
	for q in pairs:
		var a: Dictionary = q[0]
		var b: Dictionary = q[1]
		if safe_me and b.is_empty():
			continue
		var ap := pt(a, ab)
		var pw := maxi(0, ap.x) if not a.get("nd", "") in ["both", "by"] else 0
		var ds := has(a, "double strike")
		var hit := 0
		if b.is_empty():
			hit = pw * (2 if ds else 1)
		else:
			var bp := pt(b, bb)
			var fb := Game.find_any(str(b.get("u", "")))
			var vs: String = fb[0] if fb.size() > 0 else "-"
			# el daño a criaturas también se dobla (Twinflame Tyrant y parecidas)
			var raw := pw
			if foe != "":
				pw = Extra.boost(foe, vs, pw, a)
				bp.x = Extra.boost(vs, foe, bp.x, b)
			var kills: bool = pw >= bp.y or pw > 0 and has(a, "deathtouch")
			if ds and pw * 2 >= bp.y:
				kills = true
			var hurt: bool = bp.x >= ap.y or bp.x > 0 and has(b, "deathtouch")
			var af: bool = ds or has(a, "first strike")
			var bf: bool = has(b, "double strike") or has(b, "first strike")
			if af and not bf and pw >= bp.y:
				hurt = false
			if bf and not af and bp.x >= ap.y:
				kills = false
			if iroas or a.get("nd", "") in ["both", "to"] or b.get("nd", "") in ["both", "by"]:
				hurt = false
			if b.get("nd", "") in ["both", "to"]:
				kills = false
			if bp.x > 0 and not a.get("nd", "") in ["both", "to"]:
				r.ha.append(a.u)
			if pw > 0 and not b.get("nd", "") in ["both", "to"]:
				r.hb.append(b.u)
			if kills and not has(b, "indestructible"):
				r.db.append(b.u)
			if hurt and not has(a, "indestructible"):
				r.da.append(a.u)
			if has(a, "trample"):
				hit = maxi(0, raw - (1 if has(a, "deathtouch") else maxi(0, bp.y)))
			if has(a, "lifelink"):
				r.gain += pw - hit
		if foe != "" and hit > 0:
			hit = Extra.boost(foe, "", hit, a)
		if has(a, "infect"):
			r.poison += hit
		else:
			r.dmg += hit
		if has(a, "lifelink"):
			r.gain += hit
		if a.get("cm", false) and hit > 0:
			r.cmd[a.u] = hit
	return r

## Cómo bloquearía la IA. {atacante: bloqueador}
static func choose(atk: Array, ab: Array, mine: Array, mb: Array, life: int, sharp: float) -> Dictionary:
	var out := {}
	var free: Array = mine.filter(func(c): return not c.get("t", false))
	var l := atk.duplicate()
	l.sort_custom(func(x, y): return pt(x, ab).x > pt(y, ab).x)
	var left := 0
	for a in l:
		left += maxi(0, pt(a, ab).x)
	for a in l:
		var best := {}
		var score := 0.0
		var danger: bool = left >= life or life - left < 8
		for b in free:
			if not can_block(b, a):
				continue
			var r := resolve([[a, b]], ab, mb)
			var v := (worth(a) if r.da.size() > 0 else 0.0) - (worth(b) if r.db.size() > 0 else -0.4)
			if left >= life:
				v += 50.0
			elif danger:
				v += pt(a, ab).x * 0.8
			v += randf_range(-1.0, 1.0) * (1.0 - sharp) * 2.0
			if v > score:
				score = v
				best = b
		if not best.is_empty():
			out[a.u] = best
			free.erase(best)
			left -= maxi(0, pt(a, ab).x)
	return out
