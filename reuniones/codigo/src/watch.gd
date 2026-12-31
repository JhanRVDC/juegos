extends Node
## Vigila los triggers de tus permanentes. No hace ni pide nada: si la partida
## avanza y no se ha visto su efecto, marca la carta durante ese turno.

signal updated

const MONARCH := "@monarca"

var pend: Array = []      # {u, i, kinds, missed, stamp, from}
var credits: Array = []   # {k, n}
var natural := false      # falta el robo normal del turno
var muted := {}
var last := {}            # {key, phase, active, x}
var top := 0              # fase más avanzada de este turno
var cache := {}
var counts := {}          # por turno: hechizos y robos de cada jugador
var combat_seen := false  # ya se ha atacado en este combate
var declaring := {}   # atacando, y puede que falten atacantes

## Ya están todos los atacantes: saltan los «cuando atacas».
func declared() -> void:
	if declaring.is_empty():
		return
	var to: String = declaring.to
	declaring = {}
	_fire("attack", Game.pid, {"you": true, "to": to})
	updated.emit()
var amt := 0
var born := ""
var strikers := {}         # atacante -> a quién, hasta que se cuente su daño
var fired := {}           # triggers de "una vez por turno" ya vistos

const ANYONE := ["hurt", "remove", "discard", "mill"]
const NUM := {"a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "thirteen": 13, "twenty": 20}
const COLORS := {"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G"}
## Palabras clave que son triggers aunque la carta no lo escriba.
const KEYWORDS := {
	"prowess": "Whenever you cast a noncreature spell, ~ gets +1/+1 until end of turn.",
	"annihilator": "Whenever ~ attacks, defending player sacrifices # permanents.",
	"evolve": "Whenever another creature you control enters, @evolve.",
	"dethrone": "Whenever ~ attacks, @dethrone.",
	"training": "Whenever ~ attacks, @training.",
	"melee": "Whenever ~ attacks, @melee.",
	"hideaway": "When ~ enters, @hideaway.",
	"exalted": "Whenever ~ attacks, @exalted.",
	"start your engines": "Whenever an opponent loses life, @speed.",
	"afterlife": "When ~ dies, create # 1/1 white and black spirit creature token with flying.",
	"persist": "When ~ dies, return it to the battlefield.",
	"undying": "When ~ dies, return it to the battlefield.",
	"extort": "Whenever you cast a spell, each opponent loses 1 life and you gain that much life.",
	"mentor": "Whenever ~ attacks, put a +1/+1 counter on target creature.",
	"myriad": "Whenever ~ attacks, create a token.",
	"cascade": "When you cast this spell, exile the top cards.",
	"cumulative upkeep": "At the beginning of your upkeep, @cumul.",
	"echo": "At the beginning of your upkeep, @echo.",
	"vanishing": "At the beginning of your upkeep, remove a time counter from ~.",
	"fading": "At the beginning of your upkeep, remove a fade counter from ~.",
	"living weapon": "When ~ enters, create a token.",
	"fabricate": "When ~ enters, @fabr.",
	"exploit": "When ~ enters, you may sacrifice a creature.",
	"firebending": "Whenever ~ attacks, @firebend.",
	"battle cry": "Whenever ~ attacks, each other creature gets +1/+0 until end of turn.",
}
const TYPES := ["creature", "artifact", "enchantment", "land", "planeswalker"]

func reset() -> void:
	pend = []
	credits = []
	natural = false
	last = {}
	counts = {}
	fired = {}
	combat_seen = false
	declaring = {}
	updated.emit()

func snapshot() -> Dictionary:
	return {"p": pend.duplicate(true), "c": credits.duplicate(true), "n": natural, "k": counts.duplicate(), "f": fired.duplicate()}

func restore(s: Dictionary) -> void:
	pend = s.p
	credits = s.c
	natural = s.n
	counts = s.k
	fired = s.f
	updated.emit()

func on() -> bool:
	return Game.me.mode in ["ayudas", "auto"] and Game.in_game()

func missed(u: String) -> Array:
	return pend.filter(func(p): return p.missed and p.u == u) if on() else []

func dismiss(u: String) -> void:
	pend = pend.filter(func(p): return p.u != u or not p.missed)
	updated.emit()

func mute(c: Dictionary) -> void:
	muted[c.n] = true
	pend = pend.filter(func(p): return p.u != c.u)
	updated.emit()

## Los triggers de una carta que están esperando, primero los que ya se han pasado.
func waiting(u: String) -> Array:
	var l: Array = pend.filter(func(p): return p.u == u)
	l.sort_custom(func(a, b): return a.missed and not b.missed)
	return l

func done(p: Dictionary) -> void:
	pend.erase(p)
	updated.emit()

func text_of(p: Dictionary) -> String:
	if p.u == MONARCH:
		if int(p.i) == 1:
			return "Tienes la iniciativa: avanzas una sala en la mazmorra."
		return "El monarca roba una carta en su paso final."
	var f := Game.find(p.u)
	if f.is_empty():
		return ""
	var c: Dictionary = f[2]
	if str(p.get("eff", "")) != "":
		return str(p.eff).strip_edges().left(1).to_upper() + str(p.eff).strip_edges().substr(1)
	if int(p.i) >= 100:
		return str(c.get("gt", ""))
	var fc := Cards.face(c.s, int(c.get("f", 0)))
	var es: PackedStringArray = str(fc.get("text", "")).split("\n")
	var en: PackedStringArray = str(fc.get("or", "")).split("\n")
	return es[p.i] if es.size() == en.size() else en[p.i]

# ---------------------------------------------------------------- leer la carta

func _who_has(c: Dictionary) -> String:
	var f := Game.find_any(str(c.get("u", "")))
	return Game.pid if f.is_empty() else f[0]

func triggers(c: Dictionary) -> Array:
	if c.get("fd", false) or c.get("s", "") == "" and not c.has("x"):
		return []
	if Aura.blank(c):
		return []
	if c.has("gx") and not c.has("_q"):
		var o: Array = triggers(c.merged({"_q": true})).duplicate()
		for z in c.gx.size():
			o.append_array(parse(str(c.gx[z]), str(c.n)).map(func(q): return q.merged({"i": 300 + z * 10 + q.i}, true)))
		return o
	if c.has("u") and not c.has("_q") and not c.has("_gp") and not c.has("_gt"):
		var given := Extra.quotes(c, Game.pid if Game.me.zones.bf.has(c) else _who_has(c))
		if given.size() > 0:
			var more: Array = triggers(c.merged({"_q": true})).duplicate()
			for z in given.size():
				more.append_array(parse(str(given[z]), str(c.n)).map(func(q): return q.merged({"i": 300 + z * 10 + q.i}, true)))
			return more
	if c.has("gq") and not c.has("_gq"):
		return triggers(c.merged({"_gq": true})) + parse(str(c.gq), str(c.n)).map(func(q): return q.merged({"i": 400 + q.i}, true))
	if c.has("gp") and not c.has("_gp"):
		return triggers(c.merged({"_gp": true})) + parse(str(c.gp), str(c.n)).map(func(q): return q.merged({"i": 200 + q.i}, true))
	if c.has("gt") and not c.has("_gt"):
		# habilidad prestada hasta final de turno
		var own: Array = triggers(c.merged({"_gt": true}))
		return own + parse(str(c.gt), str(c.n)).map(func(q): return q.merged({"i": 100 + q.i}, true))
	if c.has("x"):
		var kx := "x/" + str(c.n) + str(c.x.get("text", ""))
		if not cache.has(kx):
			cache[kx] = parse(str(c.x.get("text", "")), str(c.n))
		return cache[kx]
	var fi := int(c.get("f", 0))
	var key := "%s/%d" % [c.s, fi]
	if cache.has(key):
		return cache[key]
	var f := Cards.face(c.s, fi)
	if not f.has("or"):
		return []
	cache[key] = parse(f.get("or", ""), Cards.db[c.s].n.split(" // ")[mini(fi, Cards.db[c.s].n.split(" // ").size() - 1)])
	return cache[key]

const ROMAN := ["I", "II", "III", "IV", "V", "VI", "VII", "VIII"]

static func parse(oracle: String, card_name: String) -> Array:
	var out: Array = []
	var paren := RegEx.create_from_string("\\([^)]*\\)")
	var quote := RegEx.create_from_string("\"[^\"]*\"")
	var me := RegEx.create_from_string("(?i)\\bthis (card|creature|artifact|enchantment|land|planeswalker|permanent|aura|equipment|vehicle|token|saga|spacecraft)\\b")
	var rx := RegEx.create_from_string("^(?:\\d+\\+ \\| )?(?:[^.]{1,40} — )?(When|Whenever|At) (.+)$")
	var i := -1
	var nick := card_name.split(",")[0]
	for raw in oracle.split("\n"):
		i += 1
		# lo que va entre comillas es de otra carta: se guarda aparte y se devuelve al efecto
		var l := paren.sub(raw, "", true).strip_edges()
		var kept: Array = quote.search_all(l).map(func(q): return q.get_string(0))
		for z in kept.size():
			l = l.replace(kept[z], "⟦%d⟧" % z)
		for kw in KEYWORDS:
			if RegEx.create_from_string("(?i)(^|, )%s\\b[^.]{0,20}(,|\\.?$)" % kw).search(l):
				var many := RegEx.create_from_string("(?i)%s (\\d+)" % kw).search(l)
				l = KEYWORDS[kw].replace("#", many.get_string(1) if many else "a")
				break
		l = l.replace(card_name, "~")
		var first := card_name.split(" ")[0]
		if not card_name.contains(",") and card_name.contains(" ") and first.length() > 3 and not first in ["Lord", "Captain", "High", "Avatar", "Queen", "King", "Fire", "Goblin", "Elvish", "Soul", "Dark"]:
			l = RegEx.create_from_string("\\b%s\\b(?=(?:'s)? (?:is|enters|attacks|dies|deals|in|or|from|has|gets|becomes|connives)|[,.])" % first).sub(l, "~", true)
		if card_name.contains(","):
			l = l.replace(card_name.split(",")[0], "~")
		l = me.sub(l, "~", true)
		var ch := Combat.rx("^((?:I|V|X)+(?:, (?:I|V|X)+)*) — (.+)$").search(l)
		if ch:
			var nums: Array = Array(ch.get_string(1).split(", ")).map(func(r): return ROMAN.find(r) + 1)
			var low2 := me.sub(paren.sub(raw, "", true).replace(card_name, "~").replace(nick, "~"), "~", true).to_lower()
			var ce := low2.substr(low2.find(" — ") + 3)
			var ak := oracle.split("\n")
			for k in range(i + 1, ak.size()):
				if not ak[k].begins_with("•"):
					break
				ce += " " + me.sub(ak[k].replace(card_name, "~").replace(nick, "~"), "~", true).to_lower()
			var ks := effects(ce)
			out.append({"i": i, "quiet": false, "ct": false, "eff": ce, "evs": [{"e": "chapter", "n": nums, "self": true}], "kinds": ks if ks.size() > 0 else ["other"], "once": false, "need": _need(ce), "when": "", "cmd": false, "gy": false})
			continue
		var m := rx.search(l)
		if m == null:
			continue
		var rest := m.get_string(2)
		var cut := _split_at(rest)
		if cut < 0:
			continue
		var raw_cond := RegEx.create_from_string("⟦\\d⟧").sub(rest.substr(0, cut), "", true)
		var evs := condition(raw_cond.to_lower(), raw_cond)
		var low := l.to_lower()
		var eff := rest.substr(cut + 1).to_lower()
		for z in kept.size():
			eff = eff.replace("⟦%d⟧" % z, str(kept[z]).to_lower())
		# opciones de "elige una": van en las líneas siguientes
		var all := oracle.split("\n")
		for k in range(i + 1, all.size()):
			if not all[k].begins_with("•"):
				break
			eff += " " + me.sub(all[k].replace(card_name, "~").replace(nick, "~"), "~", true).to_lower()
		var kinds := effects(eff)
		if RegEx.create_from_string("(that player|they|its controller)( may)? draws?").search(eff):
			kinds.erase("draw")  # roba otro, no tú
		if eff.contains(" add ") and kinds.is_empty() and evs.all(func(e): return e.e == "phase"):
			kinds.append("mana")
		if raw_cond.contains("becomes tapped") and eff.contains("damage to you"):
			continue   # City of Brass: ya se quita al girarla
		if Combat.rx("taps? .*for mana|tapped for mana").search(raw_cond) and not (raw_cond.to_lower().strip_edges() == "you tap ~ for mana" and not eff.contains("add ")):
			continue   # eso ya lo suma el maná flotante
		if eff.contains("add ") and kinds.is_empty():
			kinds.append("mana")
		# lo que no se sabe si ha saltado o si se ha hecho no avisa, pero se puede hacer a mano
		var quiet := kinds.is_empty() or kinds == ["mana"] and not evs.all(func(e): return e.e == "phase")
		if kinds.is_empty():
			kinds.append("other")
		if eff.strip_edges() != "":
			out.append({"i": i, "quiet": quiet, "ct": raw_cond.contains("chosen type"), "eff": eff, "evs": evs, "kinds": kinds, "once": eff.contains("only once each turn"), "need": _need(eff),
				"when": eff.strip_edges() if eff.strip_edges().begins_with("if ") else "",
				"st": int(l.get_slice("+ |", 0)) if RegEx.create_from_string("^\\d+\\+ \\|").search(l) else 0, "cmd": low.contains("in the command zone"), "gy": low.contains("~ from your graveyard") or low.contains("~ is in your graveyard")})
	return out

## Cuántas cartas hay que robar, si el texto lo dice con un número.
static func _need(eff: String) -> int:
	var m := RegEx.create_from_string("\\bdraws? (an?|one|two|three|four|five|six|seven)\\b[^.]*\\bcards?").search(eff)
	return NUM[m.get_string(1)] if m else 1

## La coma que separa la condición del efecto (salta enumeraciones de tipos).
static func _split_at(t: String) -> int:
	var from := 0
	while true:
		var k := t.find(",", from)
		if k < 0:
			return -1
		var nxt := t.substr(k + 1).strip_edges().to_lower()
		var w := nxt.split(" ")[0].trim_suffix(",")
		if nxt.begins_with("draws their second") or nxt.begins_with("casts their second") or w in ["equipment", "vehicle", "treasure", "aura"] and Combat.rx("^[a-z]+,? (?:or|and|spell)").search(nxt) or w in ["or", "and"] or (w in TYPES + ["instant", "sorcery", "enchantments", "artifacts"]):
			from = k + 1
			continue
		return k
	return -1

static func effects(t: String) -> Array:
	var k: Array = []
	var has := func(p: String) -> bool: return RegEx.create_from_string(p).search(t) != null
	if has.call("\\bdraws?\\b[^.]*\\bcards?\\b"): k.append("draw")
	if has.call("\\bcreates?\\b|\\bcop(y|ies)\\b|investigate|amass|populate|incubate|fabricate"): k.append("token")
	if has.call("\\bgains? [^.]*\\blife\\b"): k.append("gain")
	if has.call("\\bloses? [^.]*\\blife\\b|\\bdamage\\b|drains?\\b"): k.append("hurt")
	if has.call("\\bcounters? on\\b|proliferate|\\bput [^.]*\\bcounters?\\b|remove [^.]*\\bcounters?\\b|\\bsupport\\b|bolster|\\badapt\\b|explores?|poison counter|\\btraining\\b"): k.append("counter")
	if has.call("search(es)? [^.]*\\blibrary|\\bseek\\b"): k.append("look")
	if has.call("\\bscry\\b|\\bsurveil\\b|look at the top|reveals? [^.]*(top|cards)|\\bmanifest\\b|exile the top|cascade|discover"): k.append("look")
	if has.call("\\bmills?\\b"): k.append("mill")
	if has.call("\\bdestroy|\\bexiles?\\b|\\breturns?\\b|\\bsacrifices?\\b|onto the battlefield|on(to)? (the )?(top|bottom) of|\\bfights?\\b|into [^.]*\\bhand\\b"): k.append("remove")
	if has.call("\\bdiscards?\\b|\\bconnive"): k.append("discard")
	if has.call("\\b(un)?tap\\b"): k.append("tap")
	if has.call("\\brolls? "): k.append("roll")
	if has.call("additional (upkeep|combat|beginning)"): k.append("step")
	if has.call("\\bmonarch\\b|initiative|ring tempts|\\benergy\\b|\\{e\\}|experience counter"): k.append("stat")
	if has.call("\\bgets? [+-]|\\bdouble [^.]*power|base power"): k.append("pump")
	if has.call("(wins?|loses?) the game"): k.append("win")
	if has.call("\\battach|\\bgains? control|\\btransform|\\bconvert\\b|\\bflip\\b"): k.append("change")
	return k

static func _who(c: String) -> String:
	if c.contains("you control") or c.contains("under your control"):
		return "me"
	if c.contains("opponent controls") or c.contains("opponents control") or c.contains("opponent's control") or c.contains("you don't control"):
		return "opp"
	return "any"

static func _filter(c: String, raw: String) -> Dictionary:
	var f := {"types": [], "sub": [], "who": _who(c), "other": c.contains("another ") or c.contains("other "), "token": c.contains("token") and not c.contains("nontoken"), "nontoken": c.contains("nontoken")}
	for t in TYPES:
		if RegEx.create_from_string("\\b%ss?\\b" % t).search(c) and not c.contains("non" + t):
			f.types.append(t)
	var sub := RegEx.create_from_string("\\b[A-Z][a-z]{2,}\\b")
	for m in sub.search_all(raw):
		var w := m.get_string()
		if not w in ["When", "Whenever", "At"]:
			f.sub.append(w.trim_suffix("s"))
	f["nots"] = TYPES.filter(func(t): return c.contains("non" + t))
	f["cols"] = []
	for col in COLORS:
		if RegEx.create_from_string("\\b%s\\b" % col).search(c):
			f.cols.append(COLORS[col])
	f["multi"] = c.contains("multicolored")
	f["none"] = c.contains("colorless")
	f["historic"] = c.contains("historic")
	f["legend"] = RegEx.create_from_string("(?<!non)legendary").search(c) != null
	var kw := RegEx.create_from_string(" with (flying|trample|haste|deathtouch|lifelink|menace|vigilance|reach|first strike|double strike|defender|toxic|infect)").search(c)
	f["kw"] = kw.get_string(1) if kw else ""
	var kw2 := RegEx.create_from_string(" with (flash|flying|haste|trample|menace) or (flying|haste|trample|menace|flash)").search(c)
	f["kw2"] = [kw2.get_string(1), kw2.get_string(2)] if kw2 else []
	if kw2:
		f.kw = ""
	f["mvmin"] = -1
	var mm := RegEx.create_from_string("mana value (\\d+) or greater").search(c)
	if mm:
		f.mvmin = int(mm.get_string(1))
	f["power"] = -1
	var pw := RegEx.create_from_string("power (\\d+) or greater").search(c)
	if pw:
		f.power = int(pw.get_string(1))
	f["less"] = -1
	pw = RegEx.create_from_string("power (\\d+) or less").search(c)
	if pw:
		f.less = int(pw.get_string(1))
	f["mv"] = -1
	pw = RegEx.create_from_string("mana value (\\d+) or less").search(c)
	if pw:
		f.mv = int(pw.get_string(1))
	return f

static func condition(c: String, raw: String) -> Array:
	var out: Array = []
	c = c.replace(" or becomes the target of a spell", "")
	if c.contains(" and whenever "):
		var o2: Array = []
		for part in c.split(" and whenever "):
			var one := condition(part, part)
			if one.is_empty():
				return []
			o2.append_array(one)
		return o2
	# "desde el exilio", "desde la mano"...
	var src := RegEx.create_from_string(" from (your hand|exile|your graveyard|anywhere other than (?:their|your) hand|a graveyard|the command zone)$").search(c)
	if src and not c.contains("put into"):
		var z: String = {"your hand": "hand", "exile": "ex", "your graveyard": "gy", "a graveyard": "gy", "the command zone": "cmd"}.get(src.get_string(1), "!hand")
		var o3: Array = condition(c.replace(src.get_string(0), ""), raw.replace(src.get_string(0), ""))
		if o3.any(func(e): return not e.e in ["cast", "enter"]):
			return []
		return o3.map(func(e): return e.merged({"from": z}))
	if RegEx.create_from_string("^you (?:scry or surveil|surveil or scry|scry|surveil)$").search(c):
		return [{"e": "peek", "how": c}]
	if c == "you proliferate":
		return [{"e": "prolif"}]
	if c == "you commit a crime":
		return [{"e": "crime"}]
	if RegEx.create_from_string("^(~|a creature you control|[a-z ]+ you control|equipped creature|enchanted creature) becomes blocked$").search(c):
		return [{"e": "blocked", "self": c.begins_with("~"), "worn": c.begins_with("e"), "f": _filter(c, raw)}]
	if c.contains("attacks alone"):
		return [{"e": "attack", "alone": true, "self": c.begins_with("~"), "worn": c.begins_with("equipped") or c.begins_with("enchanted"), "f": _filter(c, raw)}]
	if RegEx.create_from_string("^one or more (?:nonland )?cards are milled").search(c):
		return [{"e": "mill", "nl": c.contains("nonland")}]
	if RegEx.create_from_string("(?:is|are) dealt (?:combat )?damage").search(c) and not c.contains("player") and not c.contains("opponent"):
		return [{"e": "hurt", "self": c.begins_with("~"), "worn": c.begins_with("enchanted") or c.begins_with("equipped"), "f": _filter(c, raw)}]
	if c.contains("enchanted player's first upkeep"):
		return [{"e": "phase", "ph": 1, "who": "me", "first": true}]
	var lv := RegEx.create_from_string("becomes level (\\d)").search(c)
	if lv:
		return [{"e": "level", "lv": int(lv.get_string(1))}]
	if c.contains("beginning of"):
		var ph := -1
		for q in [["upkeep", 1], ["draw step", 2], ["first main phase", 3], ["precombat main phase", 3], ["main phases", 3], ["postcombat main phase", 5], ["second main phase", 5], ["combat", 4], ["end step", 6]]:
			if c.contains(q[0]):
				ph = q[1]
				break
		if ph < 0 or c.contains("next ") or c.contains("enchanted player") or c.contains("chosen player") or c.contains("monarch's"):
			return []
		var who := "me" if c.contains("your ") else ("opp" if c.contains("opponent") else "any")
		return [{"e": "phase", "ph": ph, "who": who}]
	if c.contains("attacks you with two or more creatures") and c.contains("second"):
		return [{"e": "attacked", "min": 2}, {"e": "draw2", "who": "opp"}, {"e": "cast2", "who": "opp"}]
	if c == "~ becomes untapped" or c == "a permanent you control becomes untapped":
		return [{"e": "untapped", "self": c.begins_with("~")}]
	if c == "you tap ~ for mana":
		return [{"e": "tapmana", "self": true}]
	if c.contains("second spell each turn"):
		return [{"e": "cast2", "who": "me" if c.begins_with("you") else ("opp" if c.contains("opponent") else "any")}]
	if c.contains("second card each turn"):
		return [{"e": "draw2", "who": "me" if c.begins_with("you") else ("opp" if c.contains("opponent") else "any")}]
	if RegEx.create_from_string("^(you|an opponent|a player) plays? a(?:nother)? land").search(c):
		return [{"e": "land", "again": c.contains("another"), "who": "me" if c.begins_with("you") else ("opp" if c.contains("opponent") else "any")}]
	if c.contains("when you cast ~") or c.contains("you cast this spell") or c == "you cast ~":
		return [{"e": "cast", "selfcast": true, "who": "me"}]
	if c.begins_with("you create"):
		return [{"e": "create", "who": "me", "f": _filter(c, raw)}] + ([{"e": "sac", "who": "me", "f": _filter(c, raw)}] if c.contains("sacrifice") else [])
	if RegEx.create_from_string("^(you|a player|an opponent) sacrifices? ").search(c):
		return [{"e": "sac", "who": "me" if c.begins_with("you") else ("opp" if c.contains("opponent") else "any"), "f": _filter(c, raw)}]
	if RegEx.create_from_string("^(you|a player) rolls? ").search(c):
		var mn := RegEx.create_from_string("rolls? an? (?:natural )?(\\d+)(?: or higher)?$").search(c)
		return [{"e": "roll", "who": "me" if c.begins_with("you") else "any", "min": int(mn.get_string(1)) if mn else 1}]
	if c.contains("cycle"):
		return [{"e": "cycle", "who": "me"}] + ([{"e": "discard", "who": "me"}] if c.contains("discard") else [])
	if c.contains("searches their library"):
		return [{"e": "search", "who": "opp" if c.contains("opponent") else "any"}]
	if c.contains("counters on ") or c.contains("counters are put on") or c.contains("counter on ") and c.begins_with("you put"):
		return [{"e": "counter", "who": "me", "self": c.contains(" on ~"), "f": _filter(c, raw)}]
	if c.contains("into your graveyard from") and not c.contains("from the battlefield"):
		return [{"e": "togy", "who": "me", "lib": c.contains("from your library"), "f": _filter(c, raw)}]
	if c.contains("leaves your graveyard") or c.contains("leave your graveyard"):
		return [{"e": "fromgy", "who": "me", "f": _filter(c, raw)}]
	if c.contains("becomes tapped") or c.contains("become tapped"):
		return [{"e": "tapped", "who": "me", "self": c.begins_with("~ becomes"), "f": _filter(c, raw)}]
	if c.contains("second ") or c.contains("third ") or c.contains("without being") or c.contains("from your graveyard") or c.contains("from anywhere other") or c.contains("for the first time each turn") and not c.contains("attack"):
		return []
	var self_s := RegEx.create_from_string("^(~|.*\\bor ~|~ or another .*)").search(c) != null
	var others := not c.begins_with("~") or c.begins_with("~ or another") or c.begins_with("~ and ")
	var worn := c.contains("equipped creature") or c.contains("enchanted creature") or c.contains("enchanted permanent")
	var f := _filter(c, raw)
	if c.begins_with("~ or another"):
		f.other = true
	if c.begins_with("you cast") or c.contains("casts ") or c.contains("cast or copy"):
		var w := "me" if c.begins_with("you") else ("opp" if c.contains("opponent") else "any")
		if c.contains("during") or c.contains("{") or c.contains("this spell") or c.contains("that targets") or c.contains("from "):
			return []
		if c.contains("instant") or c.contains("sorcery"):
			f.types.append("spell")
		if c.contains("first noncreature spell"):
			return [{"e": "cast1n", "who": w}]
		if c.contains("kicked"):
			return []
		out.append({"e": "cast", "who": w, "f": f, "non": c.contains("noncreature")})
		return out
	if RegEx.create_from_string("\\bdraws? (a|one or more|your) ?").search(c) and c.contains("card"):
		out.append({"e": "draw", "who": "me" if c.begins_with("you") else ("opp" if c.contains("opponent") else "any"), "extra": c.contains("except the first")})
		return out
	if c.contains("the ring tempts you"):
		return [{"e": "ring", "who": "me"}]
	if c.begins_with("you gain life"):
		return [{"e": "gain", "who": "me"}]
	if c.begins_with("you lose life") or c.begins_with("an opponent loses life"):
		return [{"e": "lose", "who": "me" if c.begins_with("you") else "opp"}]
	if Combat.rx("^one or more [a-z]+ you control deals? damage to (?:your opponents|an opponent|a player)").search(c):
		return [{"e": "hit", "self": false, "worn": false, "f": f}]
	if c.contains("combat damage to") and (c.contains("player") or c.contains("opponent")):
		return [{"e": "hit", "self": c.begins_with("~") and not others, "worn": worn, "f": f}]
	if c.contains("discards a") or c.begins_with("you discard"):
		var dw := {"e": "discard", "who": "me" if c.begins_with("you") else ("opp" if c.contains("opponent") else "any")}
		if f.types.size() > 0:
			dw["f"] = f
		return [dw]
	if c.contains("into a graveyard from anywhere") and c.begins_with("~"):
		return [{"e": "dies", "self": true}, {"e": "togy", "who": "me", "self": true, "f": f}]
	if c == "enchanted creature deals damage to an opponent" or c == "enchanted creature deals damage to a player":
		return [{"e": "hit", "self": false, "worn": true, "f": f}]
	if c.begins_with("you attack") and not RegEx.create_from_string(" with (two|three|four|five)").search(c):
		return [{"e": "attack", "you": true}]
	if c.contains("dealt damage") or c.contains("deals ") or c.contains("becomes") or c.contains("is tapped") or c.contains("exiled") or c.contains("alone"):
		return []
	for q in [["\\benters?\\b", "enter"], ["\\bdies?\\b|put into a graveyard from the battlefield", "dies"], ["\\battacks?\\b", "attack"], ["\\bleaves? the battlefield\\b", "leave"]]:
		if RegEx.create_from_string(q[0]).search(c):
			if c.contains("attacks you") or c.contains("attack you"):
				out.append({"e": "attacked"})
			elif worn:
				out.append({"e": q[1], "worn": true})
			else:
				if self_s or c.begins_with("~"):
					out.append({"e": q[1], "self": true})
				if others:
					out.append({"e": q[1], "f": f})
	return out

# ---------------------------------------------------------------- partida

func _types(c: Dictionary) -> String:
	Extra._now()
	var k := "%s/%s/%s/%s/%s/%s/%s" % [c.get("u", c.get("s", "")), c.get("s", ""), c.get("f", 0), c.get("fd", false), c.get("atp", ""), c.get("aty", ""), c.x.get("type", "") if c.has("x") else ""]
	if not Extra._kinds.has(k):
		Extra._kinds[k] = _types_now(c)
	return Extra._kinds[k]

func _types_now(c: Dictionary) -> String:
	if c.has("x"):
		return str(c.x.get("type", "")) + (" Creature" if c.x.get("p", "") != "" else "")
	if c.get("fd", false):
		return "Creature"
	var t: String = Cards.db.get(c.s, {}).get("type", "")
	return Lands.typed(c, t.split("//")[mini(int(c.get("f", 0)), t.split("//").size() - 1)]) + Extra.types(c)

func _fits(f: Dictionary, c: Dictionary, who: String, src: Dictionary) -> bool:
	if f.other and c.u == src.u:
		return false
	if f.who == "me" and who != Game.pid or f.who == "opp" and who == Game.pid:
		return false
	if f.token and not c.get("k", false) or f.nontoken and c.get("k", false):
		return false
	var t := _types(c).to_lower()
	if f.types.size() > 0 and not f.types.any(func(x): return t.contains(x) or (x == "spell" and (t.contains("instant") or t.contains("sorcery")))):
		return false
	if f.sub.size() > 0 and not f.sub.any(func(x): return t.contains(x.to_lower())):
		return false
	var k: Dictionary = Cards.db.get(c.s, {})
	if f.cols.size() > 0 and not f.cols.any(func(x): return x in _colors(c)):
		return false
	if f.multi and _colors(c).size() < 2 or f.none and _colors(c).size() > 0:
		return false
	if f.get("nots", []).any(func(t): return _types(c).to_lower().contains(t)):
		return false
	if f.get("kw2", []).size() > 0 and not f.kw2.any(func(k): return Combat.has(c, k)):
		return false
	if f.get("kw", "") != "" and not Combat.has(c, f.kw):
		return false
	if f.historic and not (t.contains("artifact") or t.contains("legendary") or t.contains("saga")) or f.legend and not t.contains("legendary"):
		return false
	if int(f.mvmin) >= 0 and int(k.get("cmc", 0)) < int(f.mvmin):
		return false
	if int(f.mv) >= 0 and int(Cards.db.get(c.s, {}).get("cmc", 0)) > int(f.mv):
		return false
	if int(f.power) >= 0 or int(f.less) >= 0:
		var p := power(c)
		if int(f.power) >= 0 and p < int(f.power) or int(f.less) >= 0 and p > int(f.less):
			return false
	return true

func _colors(c: Dictionary) -> Array:
	var m := str(Cards.db.get(c.s, {}).get("mana", ""))
	if Combat.rx("(^|\\n)devoid").search(Combat.text(c)):
		return []
	return ["W", "U", "B", "R", "G"].filter(func(x): return m.contains(x))

static func power(c: Dictionary) -> int:
	var p := str(c.x.get("p", "")) if c.has("x") else str(Cards.face(c.s, int(c.get("f", 0))).get("p", ""))
	return Combat.base(c, Vector2i(int(p) if p.is_valid_int() else 0, 0)).x + (Combat.extra(c) + Aura.bonus(c)).x

func _count(noun: String, who := "") -> int:
	var f := _filter(noun + " you control", noun)
	var bf: Array = Game.state(who if who else Game.pid).get("zones", {}).get("bf", [])
	for w in noun.replace("other ", "").replace("tapped ", "").split(" "):
		if w.length() > 2 and not w.trim_suffix("s") in TYPES + ["token", "permanent", "legendary", "nontoken"]:
			f.sub.append(w.trim_suffix("s"))
	f.other = false
	f.who = "any"
	return bf.filter(func(c): return _fits(f, c, Game.pid, {"u": ""})).size()

## Condiciones "si..." que se pueden mirar en la mesa. Ante la duda, vale.
func _holds(t: String) -> bool:
	if t == "":
		return true
	var keep := Rules.cur
	Rules.cur = ""
	var r = known(t.substr(3, maxi(0, t.find(",") - 3)))
	Rules.cur = keep
	return r if r != null else true

## Verdadero o falso si se puede saber mirando la mesa; null si no.
var nth := 1   # qué vez resuelve este turno la habilidad que se está haciendo
func known(c: String) -> Variant:
	if c.contains("in the command zone or on the battlefield"):
		return true
	if Rules.cur != "" and Combat.rx("^you cast (?:it|~|this)").search(c) and not Game.find(Rules.cur).is_empty():
		return Game.find(Rules.cur)[2].get("cst", false)
	if Rules.cur != "" and Combat.rx("(?:~|it|this spell|this creature|this permanent) was kicked").search(c):
		return Rules.flag(Rules.cur) in ["kicker", "multikicker"]
	if Combat.rx("(?:~|it|this spell)(?:'s)? was (?:bargained|overloaded)|gift was promised").search(c) and Rules.flag(Rules.cur) == "":
		return null
	var tm := RegEx.create_from_string("^(?:this is|it's) the (first|second|third|fourth) time").search(c)
	if tm:
		return nth == ["first", "second", "third", "fourth"].find(tm.get_string(1)) + 1
	var ro := RegEx.create_from_string("^you roll(?:ed)? (?:an? )?(\\d+) or higher").search(c)
	if ro and counts.has("roll"):
		return int(counts.roll) >= int(ro.get_string(1))
	var m := RegEx.create_from_string("^you control (an?|one|two|three|four|five|six|seven|eight|nine|ten|twenty) or more (other )?([a-z ]+)$").search(c)
	if m:
		return _count(m.get_string(3)) - (1 if m.get_string(2) != "" else 0) >= NUM[m.get_string(1)]
	m = RegEx.create_from_string("^you control a creature with power (\\d+) or greater").search(c)
	if m:
		return Game.me.zones.bf.any(func(q): return _types(q).contains("Creature") and power(q) >= int(m.get_string(1)))
	m = RegEx.create_from_string("^you control no (other )?([a-z ]+)$").search(c)
	if m:
		return _count(m.get_string(2)) - (1 if m.get_string(1) != "" else 0) <= 0
	m = RegEx.create_from_string("^you have (\\d+) or (more|less) life").search(c)
	if m:
		var n := int(m.get_string(1))
		return int(Game.me.life) >= n if m.get_string(2) == "more" else int(Game.me.life) <= n
	if c.contains("opponent controls more lands than you"):
		return Game.others.keys().any(func(p): return _count("lands", p) > _count("lands"))
	if c.begins_with("you have the city's blessing"):
		return Extra.blessed()
	if c.contains("you have max speed"):
		return int(Game.me.get("speed", 0)) >= 4
	if c.contains("you have the initiative"):
		return Game.me.get("ini", false)
	m = RegEx.create_from_string("^(?:there are )?(\\w+) or more cards (?:are )?in your graveyard").search(c)
	if m and NUM.has(m.get_string(1)):
		return Game.me.zones.gy.size() >= NUM[m.get_string(1)]
	if c.begins_with("you gained life this turn"):
		return counts.get("gained", 0) > 0
	if c.begins_with("a creature died this turn"):
		return counts.get("died", 0) > 0
	if c.begins_with("you attacked"):
		return counts.get("attacked", 0) > 0
	if c.begins_with("you have no cards in hand"):
		return Game.me.zones.hand.is_empty()
	if c.begins_with("you control your commander") or c.begins_with("you control a commander"):
		return Game.me.zones.bf.any(func(q): return q.get("cm", false))
	m = RegEx.create_from_string("^you gained (\\d+) or more life").search(c)
	if m and counts.get("gained", 0) == 0:
		return false
	if c == "it's your turn":
		return Game.table.active == Game.pid
	if c == "it's not your turn":
		return Game.table.active != Game.pid
	if c.contains("the monarch") and c.begins_with("you're"):
		return Game.me.monarch
	m = RegEx.create_from_string("^(~|it) is (tapped|untapped)").search(c)
	m = RegEx.create_from_string("^you control an? ([a-z ]+)$").search(c)
	if m and not c.contains(" with "):
		return _count(m.get_string(1)) > 0
	return null

func _side(w: String, who: String) -> bool:
	return w == "any" or (w == "me") == (who == Game.pid)

## Cartas que doblan triggers de entrar o morir, y las que los anulan.
const DOUBLE := {"Yarok, the Desecrated": ["enter", ""], "Elesh Norn, Mother of Machines": ["enter", ""], "Panharmonicon": ["enter", "artifact creature"], "Ancient Greenwarden": ["enter", "land"],
	"Teysa Karlov": ["dies", "creature"], "Drivnod, Carnage Dominus": ["dies", "creature"]}
const STOP := ["Torpor Orb", "Hushbringer", "Hushwing Gryff", "Tocatli Honor Guard"]

func _times(kind: String, c: Dictionary) -> int:
	var n := 1
	for s in Game.me.zones.bf:
		if DOUBLE.has(s.n) or s.get("fd", false):
			continue
		var x := Combat.text(s)
		if not x.contains("triggers an additional time"):
			continue
		var ty := _types(c).to_lower()
		if kind == "attack" and x.contains("attacking causes") or kind == "dies" and x.contains("dying causes") and ty.contains("creature"):
			n += 1
		elif kind == "enter" and x.contains("entering"):
			var w := x.get_slice(" entering", 0).get_slice("if ", x.get_slice(" entering", 0).count("if "))
			if w.contains("permanent") or ["artifact", "creature", "land", "enchantment"].any(func(q): return w.contains(q) and ty.contains(q)):
				n += 1
	for s in Game.me.zones.bf:
		if DOUBLE.has(s.n) and not s.get("fd", false) and DOUBLE[s.n][0] == kind:
			var ty: String = DOUBLE[s.n][1]
			if ty == "" or Array(ty.split(" ")).any(func(x): return _types(c).to_lower().contains(x)):
				n += 1
	return n

func _stopped(kind: String, c: Dictionary) -> bool:
	if kind != "enter":
		return false
	for p in Game.players():
		for s in Game.state(p).get("zones", {}).get("bf", []):
			if s.n in STOP and _types(c).contains("Creature") or s.n == "Elesh Norn, Mother of Machines" and p != Game.pid:
				return true
	return false

## Algo ha pasado en la mesa. e: {e, cards, n, to}
func happened(who: String, e: Dictionary) -> void:
	if not on():
		return
	var mine := who == Game.pid
	var kind: String = e.e
	if kind in ["cast", "land", "attack"]:
		# seguir jugando es dejar atrás lo anterior
		# (declarar atacantes de uno en uno sigue siendo el mismo ataque)
		_close(func(p): return (kind != "attack" or p.get("kind", "") != "attack") and (mine if p.from == Game.pid else p.from == who))
	if kind == "life":
		if int(e.n) < 0:
			_credit("hurt", 99, who)
			if strikers.values().has(who):
				_credit("pump", 99, Game.pid)
				_fire("hit", who, {"to": who, "n": absi(int(e.n)) if strikers.values().count(who) == 1 else 0})
				for u in strikers.keys():
					if strikers[u] == who:
						strikers.erase(u)
			_fire("lose", who, {})
		else:
			_credit("gain", 99, who)
			if mine:
				counts["gained"] = 1
			_fire("gain", who, {})
	elif kind == "level":
		_fire(kind, who, {"c": e.c, "lv": e.lv})
	elif kind == "chapter":
		_fire(kind, who, {"c": e.c, "ch": e.n})
	elif kind == "roll":
		counts["roll"] = e.v.max() if e.v is Array and e.v.size() > 0 else int(e.v)
		_fire(kind, who, {"v": e.v})
	elif kind == "mill":
		_fire("mill", who, {"n": int(e.get("nl", 0))})
	elif kind in ["search", "cycle", "ring"]:
		_fire(kind, who, {})
	elif kind == "act":
		_credit(e.k, int(e.get("n", 1)), who)
	elif kind == "draw":
		var n := int(e.n)
		var first: bool = who == Game.table.active and int(Game.table.phase) <= 3 and n == 1
		if mine:
			if natural and int(Game.table.phase) >= 2 and Game.table.active == who:
				natural = false
				n -= 1
			if n > 0:
				_credit("draw", n, who)
		_fire("draw", who, {"first": first})
		var had := int(counts.get(who + "d", 0))
		counts[who + "d"] = had + int(e.n)
		if had < 2 and had + int(e.n) >= 2:
			_fire("draw2", who, {})
	else:
		if kind in ["dies", "leave"]:
			_credit("remove", e.cards.size(), who)
		for c in e.get("cards", []):
			if kind == "cast":
				counts[who + "c"] = int(counts.get(who + "c", 0)) + 1
				if mine:
					_credit("mana", 99, who)
				if counts[who + "c"] == 2:
					_fire("cast2", who, {})
				if not _types(c).contains("Creature"):
					counts[who + "n"] = int(counts.get(who + "n", 0)) + 1
					if counts[who + "n"] == 1:
						_fire("cast1n", who, {})
			if kind == "dies" and _types(c).contains("Creature"):
				counts["died"] = 1
			_fire(kind, who, {"c": c, "n": e.cards.size() if kind == "attack" else 0, "to": e.get("to", ""), "all": e.cards, "lib": e.get("lib", false)})
			if kind == "dies":
				_fire("leave", who, {"c": c, "all": e.cards})
		if kind == "attack":
			if mine:
				for c in e.get("cards", []):
					strikers[c.u] = e.get("to", "")
				counts["attacked"] = 1
			if not combat_seen:
				# «cuando atacas» espera a que estén todos los atacantes, para poder elegir entre ellos
				if mine and Game.me.mode != "manual" and Game.me.zones.bf.any(func(s): return triggers(s).any(func(t): return t.evs.any(func(v): return v.has("you") and v.e == "attack"))):
					declaring = {"to": e.get("to", "")}
				else:
					_fire("attack", who, {"you": true, "to": e.get("to", "")})
			if e.get("to", "") == Game.pid and not combat_seen:
				_fire("attacked", who, {"n": e.get("cards", []).size()})
			combat_seen = true
		if kind == "discard":
			_credit("discard", e.cards.size(), who)
	updated.emit()

func _credit(k: String, n: int, who: String) -> void:
	if who != Game.pid and not k in ANYONE:
		return
	# primero lo que ya estaba marcado o abierto; lo que sobre queda guardado
	for p in pend.duplicate():
		if n <= 0:
			return
		if p.kinds.has(k):
			if k == "draw":
				var take := mini(n, p.need)
				p.need -= take
				n -= take
				if p.need <= 0:
					pend.erase(p)
			else:
				pend.erase(p)
				n -= 1
	if n > 0 and who == Game.pid:
		credits.append({"k": k, "n": n})

func _fire(kind: String, who: String, d: Dictionary) -> void:
	if d.has("c") and _stopped(kind, d.c):
		return
	var times := _times(kind, d.c) if d.has("c") else 1
	var srcs: Array = Game.me.zones.bf.duplicate()
	if who == Game.pid:
		# lo que se va a la vez se ve morir entre sí; y un conjuro ve su propio lanzamiento
		for c in (d.get("all", []) if kind in ["dies", "leave"] else ([d.c] if kind == "cast" else [])):
			if not srcs.any(func(s): return s.u == c.u):
				srcs.append(c)
	var here := srcs.size()
	srcs.append_array(Game.me.zones.cmd)
	var gy0 := srcs.size()
	srcs.append_array(Game.me.zones.gy)
	for i in srcs.size():
		var s: Dictionary = srcs[i]
		if muted.has(s.n):
			continue
		for t in triggers(s):
			if int(t.get("st", 0)) > int(s.get("c", {}).get("carga", 0)):
				continue
			if t.get("quiet", false) and Game.me.mode != "auto":
				continue
			if i >= here and i < gy0 and not t.cmd or i >= gy0 and not t.gy:
				continue
			if i < here and t.gy and not t.evs.any(func(e): return e.has("self")):
				continue
			if t.get("ct", false) and (not d.has("c") or not _types(d.c).to_lower().contains(str(s.get("ct", "?")))):
				continue
			for ev in t.evs:
				if ev.e == kind and _holds(t.when) and _match(ev, kind, who, d, s):
					amt = int(d.get("n", 0))
					born = str(d.c.u) if d.has("c") else ""
					_add(s, t if times == 1 else t.merged({"need": t.need * times, "times": times}, true), who, kind)
					break

func _match(ev: Dictionary, kind: String, who: String, d: Dictionary, s: Dictionary) -> bool:
	if ev.get("alone", false):
		if kind != "attack" or not d.has("c") or int(d.get("n", 0)) != 1 or who != Game.pid:
			return false
		return s.u == d.c.u if ev.self else (s.get("a", "") == d.c.u if ev.worn else _fits(ev.f, d.c, who, s))
	if kind == "enter" and d.has("c") and d.c.get("t", false) and Combat.text(s).contains(" enters untapped"):
		return false
	if ev.has("from") and d.has("c"):
		var z := str(d.c.get("from", ""))
		if z == "" or (z == "hand" if ev.from == "!hand" else z != ev.from):
			return false
	match kind:
		"phase":
			return ev.ph == d.ph and _side(ev.who, who) and not (ev.has("first") and d.get("extra", false))
		"chapter":
			return s.u == d.c.u and ev.n.has(int(d.ch))
		"level":
			return s.u == d.c.u and ev.lv == d.lv
		"draw":
			return _side(ev.who, who) and not (ev.extra and d.first)
		"tapmana":
			return s.u == d.c.u
		"mill":
			return int(d.n) > 0
		"prolif", "crime":
			return true
		"peek":
			return ev.how.contains(str(d.how))
		"blocked":
			return s.u == d.c.u if ev.self else (s.get("a", "") == d.c.u if ev.worn else _fits(ev.f, d.c, Game.pid, s))
		"hurt":
			return s.u == d.c.u if ev.self else (s.get("a", "") == d.c.u if ev.worn else _fits(ev.f, d.c, Game.pid, s))
		"untapped":
			return not ev.self or s.u == d.c.u
		"gain", "lose", "discard", "land", "cast2", "draw2", "cast1n", "search", "cycle", "attacked", "ring":
			return int(d.get("n", 9)) >= int(ev.get("min", 0)) and (not ev.has("who") or _side(ev.who, who)) and (not ev.has("f") or not d.has("c") or _fits(ev.f.merged({"who": "any"}, true), d.c, who, s))
		"create", "sac", "togy", "fromgy", "tapped", "counter":
			if not _side(ev.who, who) or ev.get("lib", false) and not d.lib:
				return false
			return s.u == d.c.u if ev.get("self", false) else _fits(ev.f, d.c, Game.pid, s)
		"roll":
			return _side(ev.who, who) and d.v.any(func(x): return int(x) >= ev.min)
		"cast":
			if ev.get("selfcast", false):
				return who == Game.pid and s.u == d.c.u
			if not _side(ev.who, who) or d.c.u == s.u:
				return false
			if ev.non:
				return not _types(d.c).contains("Creature")
			return _fits(ev.f, d.c, Game.pid, s)
		"hit":
			for c in Game.me.zones.bf:
				if strikers.get(c.u, "") == d.to and who != Game.pid:
					if ev.self and c.u == s.u or ev.worn and s.get("a", "") == c.u:
						return true
					if not ev.self and not ev.worn and _fits(ev.f, c, Game.pid, s):
						return true
			return false
		"attack":
			if d.has("you"):
				return ev.has("you") and who == Game.pid
			if ev.has("you"):
				return false
	if ev.get("worn", false):
		return s.get("a", "") == d.c.u
	if ev.get("self", false):
		return s.u == d.c.u
	return ev.has("f") and _fits(ev.f, d.c, who, s)

## Una carta que ha entrado como copia de otra: saltan sus propios triggers de entrar.
func entered_as(c: Dictionary) -> void:
	for t in triggers(c):
		if t.evs.any(func(e): return e.e == "enter" and e.get("self", false)) and _holds(t.when):
			_add(c, t, Game.pid, "enter")
	updated.emit()

## Radiación: mueles tantas y, por cada una que no sea tierra, pierdes 1 vida y un contador.
func _rads() -> void:
	var n := int(Game.me.get("rad", 0))
	var top: Array = Game.me.zones.lib.slice(0, n)
	var nl: int = top.filter(func(c): return not _types(c).contains("Land")).size()
	Game.top_to(n, "gy")
	Game.me["rad"] = n - nl
	if nl > 0:
		Game.set_life(int(Game.me.life) - nl)
	Game.say("por la radiación muele %d y pierde %d vidas." % [top.size(), nl])

func _add(s: Dictionary, t: Dictionary, who: String, kind: String) -> void:
	for p in pend:
		if p.u == s.u and p.i == t.i and not p.missed:
			if not t.once and kind != "attack":
				p.need += t.need
				p["times"] = int(p.get("times", 1)) + int(t.get("times", 1))
			return
	if t.get("once", false):
		if fired.has(s.u + str(t.i)):
			return
		fired[s.u + str(t.i)] = true
	pend.append({"eff": str(t.get("eff", "")) if int(t.i) >= 100 else "", "u": s.u, "i": t.i, "kinds": t.kinds, "missed": false, "stamp": "", "from": who, "phase": kind == "phase", "kind": kind, "need": t.need, "times": int(t.get("times", 1)), "quiet": t.get("quiet", false), "amt": amt, "born": born})

## Da por pasados los triggers abiertos que no se han visto hacer.
func _close(which: Callable) -> void:
	for p in pend.duplicate():
		if p.missed or not which.call(p):
			continue
		var done := false
		for c in credits:
			# lo guardado es anterior al trigger: solo vale para los de fase,
			# que mucha gente hace justo antes de pulsar la fase
			if p.phase and c.n > 0 and p.kinds.has(c.k):
				var take := mini(c.n, p.need) if c.k == "draw" else 1
				c.n -= take
				p.need -= take
				if c.k != "draw" or p.need <= 0:
					done = true
					break
		if done:
			pend.erase(p)
		else:
			if p.get("quiet", false):
				pend.erase(p)
				continue
			p.missed = true
			p.stamp = Game._turn_key()

func table_moved() -> void:
	var t := Game.table
	var now := {"key": Game._turn_key(), "phase": int(t.phase), "active": t.active, "x": int(t.get("x", 0))}
	if not on() or last.is_empty():
		last = now
		natural = t.active == Game.pid and int(t.phase) <= 2
		top = int(t.phase)
		return
	if now == last:
		return
	var all := func(_p): return true
	var from: int = last.phase
	if now.key == last.key:
		if now.x > int(last.x):
			# mantenimiento, combate o paso final de más
			if now.active == Game.pid:
				_credit("step", 1, Game.pid)
			_close(all)
			_fire("phase", now.active, {"ph": now.phase, "extra": true})
		elif now.phase > from:
			if natural and from < 2 and now.phase > 2:
				natural = false
				_take_draw()
			_close(all)
			if now.phase > top:
				_through(maxi(from, top) + 1, now.phase, now.active)
		top = maxi(top, now.phase)
		combat_seen = false
		declaring = {}
	else:
		combat_seen = false
		declaring = {}
		if natural and from < 2:
			_take_draw()
		var old: Array = pend.filter(func(p): return p.missed)
		_close(all)
		_through(maxi(from, top) + 1, 7, last.active)
		top = now.phase
		strikers = {}
		pend = pend.filter(func(p): return not old.has(p))
		credits = []
		counts = {}
		fired = {}
		natural = now.active == Game.pid
		_through(1, now.phase, now.active)
	if now.phase >= 2:
		if natural and credits.any(func(c): return c.k == "draw" and c.n > 0):
			natural = false
		credits = []
	last = now
	updated.emit()

func _take_draw() -> void:
	for c in credits:
		if c.k == "draw" and c.n > 0:
			c.n -= 1
			return

func _through(a: int, b: int, who: String) -> void:
	for ph in range(a, b + 1):
		if ph > 6:
			return
		if who == Game.pid and ph == 1 and Game.me.get("ini", false):
			_add({"u": MONARCH}, {"i": 1, "kinds": ["other"], "need": 1, "once": false}, who, "phase")
		if who == Game.pid and ph == 3 and int(Game.me.get("rad", 0)) > 0 and Game.me.mode != "manual":
			_rads.call_deferred()
		if who == Game.pid and ph == 6 and Game.me.monarch:
			_add({"u": MONARCH}, {"i": 0, "kinds": ["draw"], "need": 1, "once": false}, who, "phase")
		if who == Game.pid and ph == 3:
			for c in Game.me.zones.bf:
				if _types(c).contains("Saga") and not c.get("fd", false):
					if Game.me.mode == "manual":
						_add(c, {"i": 0, "kinds": ["counter"], "need": 1, "once": false}, who, "phase")
					else:
						Game.counter.call_deferred([c.u], "capítulo", 1)
		_fire("phase", who, {"ph": ph})
		if ph < b:
			_close(func(_p): return true)
