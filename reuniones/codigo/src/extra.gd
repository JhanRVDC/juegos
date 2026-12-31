class_name Extra
extends RefCounted
## Reglas que cambian otras reglas: mirar y jugar desde arriba, doblar daño, prestar habilidades, mazmorras...

static var _sf := -1
static var _sd := {}
static var _memo := {}
static var _kinds := {}
## Olvida lo calculado: algo ha cambiado en la mesa.
static func fresh() -> void:
	_sf = -1
	_gf = -1
	_tf = -1

static func _now() -> void:
	var f := Engine.get_process_frames()
	if f != _sf:
		_sf = f
		_sd.clear()
		_memo.clear()
		_kinds.clear()

static func said(p := "") -> String:
	if p == "":
		p = Game.pid
	_now()
	if not _sd.has(p):
		_sd[p] = _say(p)
	return _sd[p]

static func _say(p: String) -> String:
	var s: Dictionary = Game.me if p == "" or p == Game.pid else Game.state(p)
	return "\n".join(s.get("zones", {}).get("bf", []).map(func(c): return "" if Aura.blank(c) else Combat.rx("\\([^)]*\\)").sub(Combat.text(c), "", true)))

# ---------------------------------------------------------------- la de arriba y el cementerio

## ¿Puedo ver la carta de arriba de mi biblioteca?
static func sees() -> bool:
	return Combat.rx("look at the top card of your library any time|play with the top card of your library revealed").search(said()) != null

## ¿Una carta mía me deja jugar esta desde arriba de la biblioteca o desde el cementerio? Devuelve el coste de más, o null.
static func lets(c: Dictionary, zone: String) -> Variant:
	var ty: String = str(Cards.db.get(str(c.get("s", "")), {}).get("type", "")).to_lower().split(" // ")[0]
	var own := Combat.rx("\\([^)]*\\)").sub(Combat.text(c), "", true)
	var me_too := Combat.rx("you may cast (?:~|this card|this spell|" + Combat.rx("[^a-z0-9 ]").sub(str(c.get("n", "~")).to_lower(), ".", true) + ") from your graveyard(?: (?:as long as|if) ([^.]+))?").search(own)
	if zone == "gy" and me_too and (me_too.get_string(1) == "" or Watch.known(me_too.get_string(1)) == true):
		return ""
	var where := "top of your library" if zone == "lib" else "your graveyard"
	for q in Game.me.zones.bf:
		var t := Combat.rx("\\([^)]*\\)").sub(Combat.text(q), "", true)
		if not t.contains(where):
			continue
		if zone == "gy" and t.contains("each instant and sorcery card in your graveyard has flashback") and Combat.rx("instant|sorcery").search(ty):
			return ""
		if zone == "gy" and t.contains("each nonland card in your graveyard has escape") and not ty.contains("land"):
			return "exile three cards from your graveyard"
		for m in Combat.rx("you may (play|cast) ([^.\\n]*?)from (?:the )?" + where + "([^.\\n]*)").search_all(t):
			var head := t.substr(maxi(0, m.get_start() - 45), mini(45, m.get_start()))
			if head.contains("once during each of your turns") and Game.me.get("gyo", "") == Game._turn_key():
				continue
			if (head.contains("each of your turns") or head.contains("during your turn")) and Game.table.active != Game.pid:
				continue
			var w := m.get_string(2)
			var ok := false
			if w.contains("lands") and ty.contains("land"):
				ok = true
			if not ty.contains("land"):
				for k in ["creature", "artifact", "enchantment", "instant", "sorcery", "planeswalker"]:
					if w.contains(k) and not w.contains("non" + k) and ty.contains(k):
						ok = true
				if w.contains("noncreature") and not ty.contains("creature") or w.contains("permanent") and not Combat.rx("instant|sorcery").search(ty) or Combat.rx("(?:^|and |play lands and )(?:cast )?spells ?$").search(w.strip_edges()) or w.strip_edges() in ["cards", "spells"]:
					ok = true
				if w.contains("colorless") and Watch._colors(c).is_empty():
					ok = true
				for x in w.replace(",", "").split(" ", false):
					if x.length() > 3 and Combat.rx("\\b" + More.one(x) + "\\b").search(ty):
						ok = true
				if w.contains("chosen type") and q.has("ct") and ty.contains(str(q.ct).to_lower()):
					ok = true
			if ok:
				var more := m.get_string(3)
				var by := Combat.rx("by (sacrificing|paying|discarding|exiling) ([^.]*?)(?: in addition.*)?$").search(more)
				if by:
					return {"sacrificing": "sacrifice", "paying": "pay", "discarding": "discard", "exiling": "exile"}[by.get_string(1)] + " " + by.get_string(2)
				var life := Combat.rx("pay life equal to its mana value").search(t)
				return "life" if life else ""
	return null

# ---------------------------------------------------------------- daño y vidas

## Daño que hace alguien a otro, con lo que lo dobla o lo sube. src: la carta que lo hace, si se sabe.
static func boost(from: String, to: String, n: int, src := {}, combat := true) -> int:
	if n <= 0 or from == to:
		return n
	for m in Combat.rx("if (?:a|another) (?:(white|blue|black|red|green) )?source you control would deal (noncombat )?damage to (?:an opponent|a player|a permanent or player|a permanent|any target)[^.\\n]*(?:deals|deal) (double|triple|that much damage plus (\\d+))").search_all(said(from)):
		if m.get_string(2) != "" and combat:
			continue
		if m.get_string(1) != "" and (src.is_empty() or not Watch._colors(src).has(Aura.COL[m.get_string(1)])):
			continue
		if m.get_string(3) == "double":
			n *= 2
		elif m.get_string(3) == "triple":
			n *= 3
		else:
			n += int(m.get_string(4))
	return n

## Vidas que pierdo de verdad: Bloodletter y parecidas las doblan en su turno.
static func loses(g, n: int) -> int:
	var a: String = g.table.active
	if n > 0 and a != g.pid and a != "" and said(a).contains("would lose life during your turn, they lose twice that much life instead"):
		n *= 2
	return n

## Cartas que robo de verdad, y las que se lleva otro (Teferi's Ageless Insight, Narset, Notion Thief).
static func draws(g, n: int) -> Array:
	var key: String = g._turn_key()
	var had: int = int(g.me.dr[1]) if g.me.get("dr", ["", 0])[0] == key else 0
	var own_first: bool = g.table.active == g.pid and int(g.table.phase) <= 2 and had == 0
	var mine := said(g.pid)
	var got := 0
	var lost := {}
	for i in n:
		var free: bool = own_first and i == 0
		if not free:
			var thief := ""
			for p in g.players():
				if p != g.pid and said(p).contains("if an opponent would draw a card except the first one they draw in each of their draw steps, instead that player skips that draw and you draw a card"):
					thief = p
			if thief != "":
				lost[thief] = int(lost.get(thief, 0)) + 1
				continue
		var k := 1
		for m in Combat.rx("if you would draw a card(,? except the first one you draw in each of your draw steps)?, draw two cards instead").search_all(mine):
			if m.get_string(1) == "" or not free:
				k *= 2
		got += k
	for p in g.players():
		if p != g.pid and Combat.rx("each opponent can't draw more than one card each turn").search(said(p)):
			got = clampi(1 - had, 0, got)
	return [got, lost]

## Vidas que gano, con lo que las dobla.
static func gains(n: int) -> int:
	if n <= 0:
		return n
	for p in Game.players():
		if said(p).contains("players can't gain life") or p != Game.pid and said(p).contains("your opponents can't gain life"):
			return 0
	for m in Combat.rx("you would gain life, you gain (twice that much|that much (?:life )?plus (\\d+))").search_all(said()):
		n = n * 2 if m.get_string(1).begins_with("twice") else n + int(m.get_string(2))
	return n

## Una carta que iría a mi cementerio y alguien manda al exilio (Rest in Peace, Leyline of the Void...).
static func to_exile(g) -> bool:
	for p in g.players():
		var s: Dictionary = g.me if p == g.pid else g.state(p)
		for c in s.get("zones", {}).get("bf", []):
			var t := Combat.text(c)
			if not t.contains("graveyard") or not t.contains("instead"):
				continue
			if Combat.rx("if a card (?:or token )?would be put into a graveyard from anywhere, exile (?:it|that card) instead").search(t):
				return true
			if p != g.pid and Combat.rx("if a card would be put into an opponent's graveyard from anywhere, (?:instead exile it|exile it instead)").search(t):
				return true
	return false

static func void_by(g) -> bool:
	return g.players().any(func(p): return p != g.pid and said(p).contains("instead exile it with a void counter on it"))

# ---------------------------------------------------------------- morir

## Separa las que se salvan de ser destruidas: regeneradas o con un aura protectora.
static func spared(uids: Array) -> Array:
	var dead: Array = []
	for u in uids:
		var f := Game.find(u)
		if f.is_empty() or f[0] != "bf":
			dead.append(u)
			continue
		if f[2].get("rg", "") == Game._turn_key():
			Game.edit([u], func(c):
				c.erase("rg")
				c.t = true, "%s se regenera.")
			continue
		var arm: Array = Game.me.zones.bf.filter(func(a): return a.get("a", "") == u and Combat.rx("(?:umbra|totem) armor").search(Combat.text(a)) != null)
		if arm.size() > 0:
			Game.say("%s salva a %s." % [Game.tag(arm[0]), Game.tag(f[2])])
			Game.move([arm[0].u], "gy")
			continue
		dead.append(u)
	return dead

# ---------------------------------------------------------------- habilidades prestadas

## Textos entre comillas que otras cartas le dan a esta.
static var _gf := -1
static var _gl := {}
static func _givers(p: String) -> Array:
	var f := Engine.get_process_frames()
	if f != _gf:
		_gf = f
		_gl.clear()
	if not _gl.has(p):
		var z: Array = Game.me.zones.bf if p == Game.pid else Game.state(p).get("zones", {}).get("bf", [])
		_gl[p] = z.filter(func(q):
			var t := Combat.raw(q)
			return t.contains(" ha") and (t.contains("\"") or t.contains("“")) and Combat.rx("(?i)(equipped|enchanted|you control|you own)[^\\n]* ha(s|ve) [^\\n]*[\"“]").search(t) != null)
	return _gl[p]

const LENT := "prowess|myriad|undying|persist|exalted|afterlife|melee|annihilator|mentor|battle cry|evolve|dethrone|training"
static func quotes(c: Dictionary, p: String) -> Array:
	var o: Array = []
	if not c.has("u"):
		return o
	for q in _givers(p):
		var t := Combat.raw(q)
		for m in Combat.rx("(?i)(?:^|\\n|\\. )((?:equipped|enchanted) (?:creature|permanent|land|artifact)|(?:each )?(?:other )?[a-z ]*?(?:you control|you own))(?: gets? [^\\n\"“]*?)? ha(?:s|ve) (?:[a-z, ]*?and )?[\"“]([^\"”]+)[\"”]").search_all(t):
			var w := m.get_string(1).to_lower()
			var yes := false
			if w.begins_with("equipped") or w.begins_with("enchanted"):
				yes = q.get("a", "") == c.u
			elif w.contains("commander"):
				yes = c.get("cm", false)
			else:
				yes = not (w.contains("other") and q.u == c.u) and More.fits(c, More.one(w.replace("each ", "").replace("other ", "").replace(" you control", "").replace(" you own", "").strip_edges()), "")
			if yes:
				o.append(m.get_string(2))
	for q in Game.state(p).get("zones", {}).get("bf", []) if p != Game.pid else Game.me.zones.bf:
		var t := Combat.text(q)
		if not Combat.rx("ha(?:s|ve) [^\"\\n]*\\b(?:" + LENT + ")\\b").search(t):
			continue
		for m in Combat.rx("(?m)(equipped|enchanted) creature [^\"\\n]*?ha(?:s|ve) ([^\"\\n]*)|^(other )?((?:[a-z-]+ )?creatures|[a-z]+s) you control (?:get [^ ]+ and )?have ([^\"\\n]*)").search_all(t):
			var host := m.get_string(1) != ""
			if host and q.get("a", "") != c.u or not host and (m.get_string(3) != "" and q.u == c.u or not Watch._types(c).contains("Creature") or not More.fits(c, More.one(m.get_string(4)), "")):
				continue
			for w in Combat.rx("\\b(?:" + LENT + ")\\b(?: \\d+)?").search_all(m.get_string(2) + m.get_string(5)):
				o.append(w.get_string(0).capitalize())
	return o

# ---------------------------------------------------------------- mazmorras

## Cada sala: [nombre, efecto, salas siguientes].
const DUNGEONS := {
	"Lost Mine of Phandelver": [["Cave Entrance", "scry 1", [1, 2]], ["Goblin Lair", "create a 1/1 red goblin creature token", [3, 4]], ["Mine Tunnels", "create a treasure token", [4, 5]], ["Storeroom", "put a +1/+1 counter on target creature", [6]], ["Dark Pool", "each opponent loses 1 life and you gain 1 life", [6]], ["Fungi Cavern", "target creature gets -4/-0 until your next turn", [6]], ["Temple of Dumathoin", "draw a card", []]],
	"Tomb of Annihilation": [["Trapped Entry", "each player loses 1 life", [1, 2]], ["Veils of Fear", "each player loses 2 life unless they discard a card", [3]], ["Oubliette", "discard a card and sacrifice an artifact, a creature, and a land", [4]], ["Sandfall Cell", "each player loses 2 life unless they sacrifice a creature, artifact, or land", [4]], ["Cradle of the Death God", "create a 4/4 black horror creature token with deathtouch", []]],
	"Dungeon of the Mad Mage": [["Yawning Portal", "you gain 1 life", [1]], ["Dungeon Level", "scry 1", [2, 3]], ["Goblin Bazaar", "create a treasure token", [4]], ["Twisted Caverns", "target creature can't attack until your next turn", [4]], ["Lost Level", "scry 2", [5, 6]], ["Runestone Caverns", "exile the top two cards of your library. you may play them", [7]], ["Muiral's Graveyard", "create two 1/1 black skeleton creature tokens", [7]], ["Deep Mines", "scry 3", [8]], ["Mad Wizard's Lair", "draw three cards", []]],
	"Undercity": [["Secret Entrance", "search your library for a basic land card, reveal it, put it into your hand, then shuffle", [1, 2]], ["Forge", "put two +1/+1 counters on target creature", [3, 4]], ["Lost Well", "scry 2", [4, 5]], ["Trap!", "target player loses 5 life", [6]], ["Arena", "goad target creature", [6, 7]], ["Stash", "create a treasure token", [7]], ["Archives", "draw a card", [8]], ["Catacombs", "create a 4/1 black skeleton creature token with menace", [8]], ["Throne of the Dead Three", "reveal the top ten cards of your library. put a creature card from among them onto the battlefield", []]]}

# ---------------------------------------------------------------- velocidad y bendición

static func blessed() -> bool:
	if not Game.me.get("cb", false) and Game.me.get("mode", "") != "manual" and Game.me.zones.bf.size() >= 10 and Combat.rx("(?m)^ascend\\b").search(said()):
		Game.set_me({"cb": true})
		Game.say("tiene la bendición de la ciudad.")
		Game.notice.emit("Tienes la bendición de la ciudad")
	return Game.me.get("cb", false)

# ---------------------------------------------------------------- "mientras..."

const COND := "you have \\d+ or (?:more|less) life|you control (?:an?|(?:two|three|four|five|six|seven|eight|ten) or more) (?:other )?[a-z ]+?|(?:~|this [a-z]+) has (?:an?|(?:two|three|four|five|six|seven|eight|nine|ten) or more) [a-z+/0-9-]+ counters? on it|there are (?:two|three|four|five|six|seven|eight) or more [a-z ]*?cards? (?:types among cards )?in your graveyard|(?:two|three|four|five|six|seven|eight) or more cards are in your graveyard|(?:equipped|enchanted) creature is (?:attacking|blocking|legendary|an? [a-z]+|white|blue|black|red|green)|an opponent has (?:\\d+ or less life|three or more poison counters)|you have the city's blessing|you have (?:no|(?:one|two|three|four|five|six|seven) or (?:more|fewer)) cards in hand|your devotion to [a-z ]+? is (?:less|greater) than [a-z ]+|(?:~|this card) is in your graveyard(?: and you control an? [a-z]+)?|you're the monarch|an opponent controls an? [a-z]+|it's not your turn|your life total is (?:greater|less) than (?:or equal to )?your starting life total|~ is (?:tapped|untapped|attacking|equipped|enchanted)|you've [a-z ]+ this turn"

## Si se cumple esa condición para la carta q, que controla p.
static func when(t: String, q: Dictionary, p: String) -> bool:
	var s := Game.state(p)
	var z: Dictionary = s.get("zones", {})
	var num := func(w: String) -> int: return int(w) if w.is_valid_int() else int(Watch.NUM.get(w, 1))
	t = t.strip_edges()
	var m := Combat.rx("^you have (\\d+) or (more|less) life").search(t)
	if m:
		return int(s.life) >= int(m.get_string(1)) if m.get_string(2) == "more" else int(s.life) <= int(m.get_string(1))
	m = Combat.rx("(.*) is in your graveyard(?: and you control an? ([a-z]+))?").search(t)
	if m and not t.begins_with("there are"):
		return m.get_string(2) == "" or z.bf.any(func(c): return Watch._types(c).to_lower().contains(m.get_string(2)))
	m = Combat.rx("^you control (\\w+) (?:or more )?(other )?([a-z ]+)$").search(t)
	if m:
		return z.bf.filter(func(c): return More.fits(c, More.one(m.get_string(3)), "") and not (m.get_string(2) != "" and c.u == q.u)).size() >= num.call(m.get_string(1))
	m = Combat.rx("has (\\w+) (?:or more )?([a-z+/0-9-]+) counters? on it").search(t)
	if m:
		var have := 0
		for k in q.get("c", {}):
			if str(k).to_lower() == m.get_string(2) or str(k).to_lower() == str(Resolver.KINDS.get(m.get_string(2), "-")):
				have += int(q.c[k])
		return have >= num.call(m.get_string(1))
	m = Combat.rx("(\\w+) or more card types among").search(t)
	if m:
		var kinds := {}
		for c in z.gy:
			for k in ["Creature", "Artifact", "Enchantment", "Land", "Instant", "Sorcery", "Planeswalker", "Battle", "Kindred"]:
				if Watch._types(c).contains(k):
					kinds[k] = true
		return kinds.size() >= num.call(m.get_string(1))
	m = Combat.rx("(\\w+) or more ([a-z ]*?)cards? (?:are )?in your graveyard").search(t)
	if m:
		return z.gy.filter(func(c): return m.get_string(2) == "" or More.fits(c, m.get_string(2).strip_edges(), "")).size() >= num.call(m.get_string(1))
	m = Combat.rx("(?:equipped|enchanted) creature is (?:an? )?([a-z]+)").search(t)
	if m:
		var f := Game.find_any(str(q.get("a", "-")))
		if f.is_empty():
			return false
		if m.get_string(1) == "attacking":
			return f[2].has("atk")
		return Watch._colors(f[2]).has(Aura.COL[m.get_string(1)]) if Aura.COL.has(m.get_string(1)) else Watch._types(f[2]).to_lower().contains(m.get_string(1))
	m = Combat.rx("an opponent has (\\d+) or less life").search(t)
	if m:
		return Game.players().any(func(o): return o != p and int(Game.state(o).get("life", 40)) <= int(m.get_string(1)))
	if t.contains("poison counters"):
		return Game.players().any(func(o): return o != p and int(Game.state(o).get("poison", 0)) >= 3)
	if t.contains("city's blessing"):
		return blessed() if p == Game.pid else s.get("cb", false)
	m = Combat.rx("you have (\\w+)(?: or (more|fewer))? cards in hand").search(t)
	if m:
		var h: int = Game.me.zones.hand.size() if p == Game.pid else int(s.get("n_hand", 0))
		return h == 0 if m.get_string(1) == "no" else (h >= num.call(m.get_string(1)) if m.get_string(2) == "more" else h <= num.call(m.get_string(1)))
	m = Combat.rx("your devotion to ([a-z ]+?) is (less|greater) than (or equal to )?(\\w+)").search(t)
	if m:
		var v := More.value("your devotion to " + m.get_string(1), q, p)
		var n: int = num.call(m.get_string(4))
		return m.get_string(3) != "" and v == n or (v < n if m.get_string(2) == "less" else v > n)
	m = Combat.rx("^an opponent controls an? ([a-z]+)").search(t)
	if m:
		return Game.players().any(func(o): return o != p and Game.state(o).get("zones", {}).get("bf", []).any(func(c): return Watch._types(c).to_lower().contains(m.get_string(1))))
	if t.contains("monarch"):
		return s.get("monarch", false)
	if t == "it's not your turn":
		return Game.table.active != p
	m = Combat.rx("your life total is (greater|less) than (or equal to )?your starting").search(t)
	if m:
		return m.get_string(2) != "" and int(s.life) == 40 or (int(s.life) > 40 if m.get_string(1) == "greater" else int(s.life) < 40)
	if t.ends_with(" is tapped") or t.ends_with(" is untapped"):
		return q.get("t", false) == t.ends_with(" is tapped")
	if t.ends_with("is attacking"):
		return q.has("atk")
	if t.ends_with("is equipped") or t.ends_with("is enchanted"):
		return z.bf.any(func(c): return c.get("a", "") == q.u and Watch._types(c).contains("Equipment") == t.ends_with("equipped"))
	return Watch.known(t) == true if p == Game.pid else false

## ¿Tiene prohibido atacar o bloquear? what: "attack" o "block".
static func barred(c: Dictionary, what: String) -> bool:
	if not c.has("u"):
		return false
	var f := Game.find_any(c.u)
	var p: String = Game.pid if f.is_empty() else f[0]
	if not Aura.blank(c):
		var m := Combat.rx("(?m)^(?:[a-z0-9 ]+ — )?(?:~|this creature|this vehicle|" + Combat.rx("[^a-z0-9 ,']").sub(str(c.get("n", "~~")).to_lower().get_slice(",", 0), ".", true) + "[^.\\n]{0,24}) can't (attack or block|attack|block)(?: unless ([^.\\n]+))?\\.").search(Combat.text(c))
		if m and m.get_string(1).contains(what):
			var un := m.get_string(2)
			if un == "":
				return true
			var ok := Combat.rx("^(?:" + COND + ")$").search(un)
			if ok and not when(un, c, p):
				return true
	for o in Game.players():
		for q in Game.state(o).get("zones", {}).get("bf", []):
			if q.get("a", "") == c.u and Combat.rx("(?:enchanted|equipped) (?:creature|permanent) (?:[^.\\n]* and )?can't (?:attack or block|" + what + ")(?!ed)").search(Combat.text(q)):
				return true
	return false

## Tipos de más que le ponen otras cartas o un efecto.
static var _tf := -1
static var _tl: Array = []
static func types(c: Dictionary) -> String:
	var o := ""
	if c.has("atp"):
		o += " " + str(c.atp)
	if c.has("aty"):
		o += " " + str(c.aty)
	var f := Engine.get_process_frames()
	if f != _tf:
		_tf = f
		_tl = []
		for p in Game.players():
			for q in Game.state(p).get("zones", {}).get("bf", []):
				if q.has("a"):
					var m := Combat.rx("(?:equipped|enchanted) (?:creature|permanent) [^\"\\n]*?(?:is|are) an? ([a-z ]+?) in addition to its other types").search(Combat.text(q))
					if m:
						_tl.append([q.a, m.get_string(1).capitalize()])
	for e in _tl:
		if e[0] == c.get("u", "-"):
			o += " " + e[1]
	return o

# ---------------------------------------------------------------- objetivos

## ¿Está protegida de lo que hago yo? Antimaleficio y velo.
## ¿Cualquier maná vale para cualquier color?
static func any_mana() -> bool:
	_now()
	if not _memo.has("any"):
		_memo["any"] = said().contains("may spend mana as though it were mana of any color") and Combat.rx("(?m)(?:you|players) may spend mana as though it were mana of any color\\.?$").search(said()) != null
	return _memo["any"]

static func shielded(x: Array, src := {}) -> bool:
	if Combat.has(x[1], "shroud"):
		return true
	if x[0] == Game.pid:
		return false
	if Combat.has(x[1], "hexproof"):
		return true
	var hx: Array = Game.state(x[0]).get("hxc", ["", []])
	return hx[0] == Game._turn_key() and src.has("s") and Watch._colors(src).any(func(c): return hx[1].has(c))

## Lo que hay que pagar para hacerla objetivo: ["{2}", "pay 2 life"...].
static func wards(c: Dictionary, p: String) -> Array:
	var o: Array = []
	var rw := "ward(?:—| — | )((?:\\{[^}]+\\})+|pay \\d+ life|discard a card|sacrifice an? [a-z]+)"
	var own := Combat.rx("(?:^|\\n|, )" + rw).search(Combat.text(c))
	if own and not Aura.blank(c):
		o.append(own.get_string(1))
		var also := Combat.rx("(?:^|\\n)ward—(?:\\{[^}]+\\})+, (pay \\d+ life)").search(Combat.text(c))
		if also:
			o.append(also.get_string(1))
	for q in Game.state(p).get("zones", {}).get("bf", []):
		for m in Combat.rx("(?m)^(?:[a-z ]+ — )?(equipped creature|enchanted creature|(?:other )?[a-z ]+? you control(?: with counters on them)?) (?:gets? [^ ]+ and )?ha(?:s|ve) [^\"\\n]*?\"?" + rw).search_all(Combat.text(q)):
			var w := m.get_string(1)
			var ok := false
			if w.begins_with("equipped") or w.begins_with("enchanted cr"):
				ok = q.get("a", "") == c.u
			elif w.begins_with("other") and q.u == c.u:
				ok = false
			elif w.contains("commander"):
				ok = c.get("cm", false)
			elif w.contains("with counters"):
				ok = c.get("c", {}).size() > 0
			else:
				ok = w.contains("permanent") or More.fits(c, More.one(w.replace("other ", "").replace(" you control", "").strip_edges()), "") and (not w.contains("creature") or Game.is_creature(c))
			if ok:
				o.append(m.get_string(2))
	var vx := Combat.rx("(?:^|\\n)[^\\n.]*(?:has )?ward \\{x\\}, where x is ([^.\\n]+)").search(Combat.text(c))
	if vx:
		o = o.filter(func(w): return not w.contains("{x}"))
		var n := More.value(vx.get_string(1), c, p)
		if n > 0:
			o.append("{%d}" % n)
	if c.get("cm", false):
		for m in Combat.rx("spells your opponents cast that target (?:one or more )?commanders? you control cost (\\{\\d+\\}) more to cast").search_all(said(p)):
			o.append(m.get_string(1))
	return o

## Dónde busco en mi biblioteca: entera, las cuatro de arriba (Aven Mindcensor) o nada (Ashiok).
static func hunt() -> Array:
	var l: Array = Game.me.zones.lib
	for p in Game.players():
		if p == Game.pid:
			continue
		var t := said(p)
		if t.contains("if an opponent would search a library, that player searches the top four cards of that library instead"):
			l = l.slice(0, 4)
		if t.contains("spells and abilities your opponents control can't cause their controller to search their library"):
			Game.say("no puede buscar en su biblioteca.")
			return []
	return l

## Coste de una habilidad, con lo que la abarata.
static func cheaper(c: Dictionary, a: Dictionary, cost: String) -> String:
	var t := said()
	if a.get("eff", "") == "equip":
		for m in Combat.rx("equipment you control have equip (\\{\\d+\\})(?: as long as ([^.\\n]+))?").search_all(t):
			if m.get_string(2) == "" or when(m.get_string(2), c, Game.pid):
				return m.get_string(1)
	var ty := Watch._types(c).to_lower()
	var off := 0
	for m in Combat.rx("(?:activated abilities of (creatures|artifacts|[a-z]+s|other creatures) you control|(equip) abilities you activate|abilities you activate) cost \\{(\\d+)\\} less to activate").search_all(t):
		if m.get_string(2) == "equip" and a.get("eff", "") != "equip":
			continue
		if m.get_string(1) != "" and not ty.contains(More.one(m.get_string(1).replace("other ", ""))):
			continue
		off += int(m.get_string(3))
	if off > 0:
		var g := Combat.rx("\\{(\\d+)\\}").search(cost)
		if g:
			var n := maxi(0, int(g.get_string(1)) - off)
			if n == 0 and Combat.rx("\\{[wubrgc]").search(cost) == null and t.contains("less than one mana"):
				n = 1
			cost = cost.replace(g.get_string(0), "{%d}" % n if n > 0 else "")
	return cost

## Criaturas mías que tienen que atacar y aún pueden.
static func must_go() -> Array:
	var all: String = said()
	return Game.me.zones.bf.filter(func(c):
		if c.has("atk") or c.t or not Game.is_creature(c) or barred(c, "attack") or Combat.has(c, "defender"):
			return false
		if c.get("ma", "") == Game._turn_key() or c.has("gd"):
			return true
		return Combat.rx("(?:~|this creature|" + Combat.rx("[^a-z0-9 ]").sub(str(c.get("n", "~~")).to_lower().get_slice(",", 0), ".", true) + ")[^.\\n]{0,40}attacks each combat if able").search(Combat.text(c)) != null)

## "Las armas ... no se usan": habilidades activadas prohibidas (Collector Ouphe, Cursed Totem...).
static func dead_ability(c: Dictionary) -> String:
	var ty := Watch._types(c).to_lower()
	for p in Game.players():
		for q in Game.state(p).get("zones", {}).get("bf", []):
			for m in Combat.rx("activated abilities of (artifacts|creatures)( your opponents control)? can't be activated").search_all(Combat.text(q)):
				if ty.contains(m.get_string(1).trim_suffix("s")) and not (m.get_string(2) != "" and p == Game.pid):
					return str(q.n)
	return ""
