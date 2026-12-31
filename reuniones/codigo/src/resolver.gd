class_name Resolver
extends Node
## Hace lo que dice un trigger: lee el efecto en inglés, lo parte en pasos y los
## cumple en orden. Donde hay que elegir, pregunta. Lo que no entiende, lo enseña.

const KINDS := {"charge": "carga", "loyalty": "lealtad", "time": "tiempo", "shield": "escudo", "stun": "aturdimiento", "oil": "aceite", "lore": "capítulo", "level": "nivel", "void": "vacío", "age": "edad", "faith": "fe", "egg": "huevo", "page": "página"}
const N := "(an?|one|two|three|four|five|six|seven|eight|nine|ten|thirteen|twenty|\\d+|x|that many|that much|a number of|any number of)"

var t: Control
var src := {}
var cur := ""
var xtext := ""
var xval := -1
var cause := ""       # quién ha hecho saltar el trigger
var mult := 1
var born := ""         # la carta que ha hecho saltar el trigger
var last: Array = []  # lo último que se ha elegido: [[jugador, carta, fuerza y resistencia], ...]
var lastp := ""
var tally := 0          # vida quitada, cartas... de lo último, para "that much"
var did := true       # si lo último se ha hecho, para "si lo haces"
var fresh: Array = [] # lo último creado

# ---------------------------------------------------------------- habilidades y conjuros

const KEYLINE := "^(flashback|overload|kicker|multikicker|buyback|(?:basic )?[a-z ]*cycling|transmute|unearth|harmonize|bargain|gift |entwine|escalate|evoke|madness|suspend|foretell|spree|jump-start|storm|convoke|delve|cascade|replicate|retrace|splice|epic|rebound|split second|affinity|improvise|this spell costs|you may [^.]*rather than pay|if [^.]*(?:without paying|rather than pay)|you have no maximum|~ costs|this spell can't|cast this spell only|if this spell)"

static func _lines(c: Dictionary) -> Array:
	if c.has("u") and not c.has("_q"):
		var gv := Extra.quotes(c, Watch._who_has(c)).filter(func(t): return t.contains(":"))
		if gv.size() > 0:
			return _lines(c.merged({"_q": true})) + gv.map(func(t): return str(t).to_lower())
	if c.has("gb") and not c.has("_gb"):
		return _lines(c.merged({"_gb": true})) + [str(c.gb).to_lower()]
	if c.has("ga") and not c.has("_ga"):
		return _lines(c.merged({"_ga": true})) + [str(c.ga).to_lower()]
	if c.get("fd", false) or c.get("s", "") == "" and not c.has("x") or Lands.moon(c) != "":
		return []
	var n := str(c.get("n", "")).split(" // ")
	var nm := n[mini(int(c.get("f", 0)), n.size() - 1)].to_lower()
	var t := Combat.rx("\\([^)]*\\)").sub(Combat.text(c), "", true).replace(nm, "~")
	if nm.contains(","):
		t = t.replace(nm.split(",")[0], "~")
	t = Combat.rx("\\bthis (card|creature|artifact|enchantment|land|planeswalker|permanent|aura|equipment|vehicle|token|saga|spacecraft|spell)\\b").sub(t, "~", true)
	return Array(t.split("\n")).map(func(l): return l.strip_edges()).filter(func(l): return l != "")

## El texto tal como está impreso.
static func shown(c: Dictionary) -> String:
	return str((c.x if c.has("x") else Cards.face(c.get("s", ""), int(c.get("f", 0)))).get("text", ""))

## [{cost, eff, text, zone}] de lo que se puede activar. El maná de girar ya sale al girarla.
static func abilities(c: Dictionary) -> Array:
	var o: Array = []
	var low := _lines(c)
	var print_ := Array(shown(c).split("\n")).map(func(l): return Combat.rx("\\([^)]*\\)").sub(l, "", true).strip_edges()).filter(func(l): return l != "")
	for i in low.size():
		var l: String = low[i]
		var say: String = print_[i] if print_.size() == low.size() else l
		var m := Combat.rx("^equip(?: [a-z ]+)?(?:—| )(\\{.*\\}|[^{]*)\\.?$").search(l)
		if m:
			o.append({"cost": m.get_string(1), "eff": "equip", "text": say, "zone": "bf"})
			continue
		m = Combat.rx("^((?:\\{[^}]+\\})+): level (\\d)$").search(l)
		if m:
			if int(c.get("c", {}).get("nivel", 1)) == int(m.get_string(2)) - 1:
				o.append({"cost": m.get_string(1), "eff": "@level", "text": say, "zone": "bf"})
			continue
		m = Combat.rx("^reconfigure (?:— ?)?((?:\\{[^}]+\\})+)").search(l)
		if m:
			o.append({"cost": m.get_string(1), "eff": "equip", "text": say, "zone": "bf"})
			continue
		if l == "station":
			o.append({"cost": "", "eff": "@station", "text": say, "zone": "bf"})
			continue
		m = Combat.rx("^((?:basic )?[a-z]* ?[a-z]*?)cycling(?: |—)((?:\\{[^}]+\\})+|pay [^.]*)").search(l)
		if m:
			var ck := m.get_string(1).strip_edges()
			o.append({"cost": m.get_string(2) + ", discard ~", "eff": "draw a card" if ck == "" else "search your library for a %s card, reveal it, put it into your hand, then shuffle" % ck, "text": say, "zone": "hand", "cyc": true})
			continue
		m = Combat.rx("^(transmute|unearth|embalm|eternalize|scavenge|encore|reinforce \\d+|ninjutsu|disturb|aftermath)(?: |—)((?:\\{[^}]+\\})+)").search(l)
		if m:
			var cmc: int = int(Cards.db.get(str(c.get("s", "")), {}).get("cmc", 0))
			var kw := m.get_string(1).get_slice(" ", 0)
			var how: Dictionary = {"transmute": ["hand", ", discard ~", "search your library for a card with mana value %d, reveal it, put it into your hand, then shuffle" % cmc], "unearth": ["gy", "", "return ~ from your graveyard to the battlefield. ~ gains haste until end of turn"], "embalm": ["gy", ", exile ~ from your graveyard", "create a token that's a copy of ~"], "eternalize": ["gy", ", exile ~ from your graveyard", "create a token that's a copy of ~"], "scavenge": ["gy", ", exile ~ from your graveyard", "put %d +1/+1 counters on target creature" % Watch.power(c)], "reinforce": ["hand", ", discard ~", "put %s +1/+1 counters on target creature" % m.get_string(1).get_slice(" ", 1)]}
			if how.has(kw):
				o.append({"cost": m.get_string(2) + how[kw][1], "eff": how[kw][2], "text": say, "zone": how[kw][0]})
				continue
		m = Combat.rx("^(?:[^:.]{1,30} — )?([^:\"]*): (.+)$").search(l)
		if m == null:
			continue
		var cost := m.get_string(1).strip_edges()
		var eff := m.get_string(2)
		if not Combat.rx("^[+−-]?(\\d+|x)$|\\{[^}]+\\}|sacrifice|discard|pay |remove |exile |tap |return |put ").search(cost):
			continue
		if Combat.rx("^(choose a color\\. add|for each color among [^.]*, add|add) ").search(eff) and cost.contains("{t}"):
			continue
		for k in range(i + 1, low.size()):
			if not low[k].begins_with("•"):
				break
			eff += " " + low[k]
		var zone := "bf"
		if cost.contains("discard ~"):
			zone = "hand"
		elif (cost + eff).contains("~ from your graveyard"):
			zone = "gy"
		o.append({"cost": cost, "eff": eff, "text": say, "zone": zone, "raw": low[i]})
	return o

## Todo lo que hace un conjuro o instantáneo, seguido. Vacío si no lo es.
static func spell(c: Dictionary) -> String:
	var ty := str(Cards.db.get(c.get("s", ""), {}).get("type", "")).split(" // ")
	var k := ty[mini(int(c.get("f", 0)), ty.size() - 1)]
	if not (k.contains("Instant") or k.contains("Sorcery")):
		return ""
	var l := _lines(c).filter(func(x): return Combat.rx(KEYLINE).search(x) == null)
	return " ".join(l.map(func(x): return x if x.ends_with(".") or x.begins_with("•") or x.contains("—") else x + "."))

## Paga lo que cuesta activarla. Falso si no se puede.
func pay(c: Dictionary, a: Dictionary) -> bool:
	src = c
	var f := Game.find(c.u)
	if f.is_empty():
		return false
	var cost: String = a.cost
	var l := Combat.rx("^([+−-]?)(\\d+|x)$").search(cost)
	if l:
		var n := await _x() if l.get_string(2) == "x" else int(l.get_string(2))
		if l.get_string(1) != "+":
			n = -n
		if n < 0 and int(f[2].get("c", {}).get("lealtad", 0)) < -n:
			t.show_toast("No le queda lealtad para eso")
			return false
		Game.say("activa %s (%s)." % [Game.tag(c), cost])
		if n != 0:
			Game.counter([c.u], "lealtad", n)
		if l.get_string(2) == "x":
			spent_x = [str(c.u), absi(n)]
		return true
	if cost.contains("{t}") and f[2].t:
		t.show_toast("Ya está girada")
		return false
	Game.say("activa %s." % Game.tag(c))
	cost = Extra.cheaper(c, a, cost)
	var mana := ""
	for m in Combat.rx("\\{([^}tqe]+)\\}").search_all(cost):
		mana += m.get_string(0)
	if mana != "":
		Game.mark()
		Purse.owe(mana, 0, c, Purse._mine().contains("less to activate") == false and not cost.contains("costs"))
		Game._commit()
	if cost.contains("{t}"):
		Game.edit([c.u], func(k): k.t = true)
		Game.act("tap")
	for p in Combat.rx("\\{[^}]+\\}").sub(cost, "", true).split(","):
		p = p.strip_edges()
		if p == "" or p == ".":
			continue
		var m := Combat.rx("^pay (\\d+) life").search(p)
		if m:
			Game.set_life(int(Game.me.life) - int(m.get_string(1)))
			continue
		m = Combat.rx("^remove (an?|one|two|three|four|five|six|\\d+|x) ([^ ]+) counters? from ~").search(p)
		if m:
			var kind: String = KINDS.get(m.get_string(2), m.get_string(2))
			var n: int = await _x() if m.get_string(1) == "x" else int(Watch.NUM.get(m.get_string(1), int(m.get_string(1))))
			Game.counter([c.u], kind, -n)
			continue
		if p.begins_with("sacrifice ~"):
			Game.move([c.u], "gy", {"sac": true})
		elif p.begins_with("discard ~"):
			Game.move([c.u], "gy")
		elif p.begins_with("exile ~"):
			Game.move([c.u], "ex")
		elif not await run(c, p):
			t.show_toast("Falta esto, hazlo tú: %s" % p)
	return true

## Textos largos que se tratan enteros: [clave, patrón, explicación, en inglés]
const SPEC := [
	["warp", "the owner of target permanent shuffles it into their library, then reveals the top card of their library\\. if it's a permanent card, they put it onto the battlefield", "su dueño baraja el permanente que elijas y enseña la carta de arriba; si es un permanente, entra en la mesa"],
	["safe", "(?:until your next turn, |until end of turn, )?your life total can't change,?(?: and you gain protection from everything)?|(?:until your next turn, )?you gain protection from everything(?: until your next turn)?", "hasta tu próximo turno no te hacen daño"],
	["sylvan", "you may draw two additional cards\\. if you do, choose two cards in your hand drawn this turn\\. for each of those cards, pay 4 life or put the card on top of your library", "si quieres, robas dos más; luego eliges dos y por cada una pagas 4 vidas o la devuelves arriba"],
	["animate", "(?:if it's on the battlefield, )?it (?:loses|becomes)[^.]*(?:\\.[\"”]?)? ?(?:return enchanted creature card to the battlefield under your control|put target creature card from a graveyard onto the battlefield under your control) and attach ~ to it(?:\\. when ~ leaves the battlefield, that creature's controller sacrifices it)?", "pones en tu mesa una criatura de cualquier cementerio y se anexa a ella; si esta carta se va, la sacrificas"],
	["consult", "choose a card name\\. exile the top six cards of your library, then reveal cards from the top of your library until you reveal a card with the chosen name\\. put that card into your hand and exile all other cards revealed this way", "dices un nombre, exilias seis y sigues exiliando hasta que salga; esa va a tu mano"],
	["living", "each player exiles all creature cards from their graveyard, then sacrifices all creatures they control, then puts all cards they exiled this way onto the battlefield", "cada jugador cambia sus criaturas de la mesa por las de su cementerio"],
	["selflib", "shuffle ~ into its owner's library", "esta carta se baraja en tu biblioteca"],
	["marked", "(?:return|put) the chosen cards (?:to|onto) the battlefield(?: tapped)?", "las elegidas entran en la mesa"],
	["gytop", "put target card from a graveyard on top of its owner's library", "pones una carta de cualquier cementerio encima de la biblioteca de su dueño"],
	["gybot", "(?:up to one )?target player puts all the cards from their graveyard on the bottom of their library(?: in a random order)?", "el jugador que elijas devuelve su cementerio al fondo de su biblioteca"],
	["exlast", "exile that card from your graveyard", "esa carta se exilia"],
	["fog", "prevent all combat damage that would be dealt this turn", "este turno no hay daño de combate"],
	["retarget", "(?:you may )?(?:choose new targets for|change the targets? of) target (?:instant or sorcery )?(?:spell or ability|spell)(?: with a single target)?", "te quedas con ese hechizo y eliges tú los objetivos"],
	["pact", "exile the top card of your library\\. you may put that card into your hand unless it has the same name as another card exiled this way\\. repeat this process until [^.]*", "exilias de una en una hasta que te quedes una o se repita un nombre"],
	["vault", "look at the top five cards of your library\\. as many times as you choose, you may pay 1 life, put those cards on the bottom of your library in any order, then look at the top five cards of your library\\. then shuffle and put the last cards you looked at this way on top in any order", "miras de cinco en cinco pagando 1 vida, y te quedas esas arriba"],
	["rack", "exile any number of cards from your hand(?: face down)?\\. put that many cards from the top of your library into your hand\\. then look at the exiled cards and put them on top of your library in any order", "cambias cartas de tu mano por las de arriba"],
	["iter", "look at the top three cards of your library\\. put one of them into your hand, put one of them on the bottom of your library, and exile one of them", "de las tres de arriba: una a la mano, una al fondo y otra al exilio"],
	["home", "each player gains control of all creatures they own", "cada criatura vuelve con su dueño"],
	["recruit", "you recruit", "robas, descartas, y si no era tierra creas un Soldado Humano 1/1"],
	["omnath", "look at the top card of your library\\. you may reveal that card if it has three or more colored mana symbols in its mana cost\\. if you do, add three mana in any combination of its colors and put it into your hand\\. if you don't reveal it, put it into your hand", "miras la de arriba; si tiene tres o más símbolos de color te da tres manás, y va a tu mano"],
	["choco", "look at that many cards from the top of your library\\. you may put one of them into your hand\\. then put any number of land cards from among them onto the battlefield tapped and the rest into your graveyard", "miras tantas cartas como atacantes: una a la mano, las tierras a la mesa giradas y el resto al cementerio"],
	["okinec", "for each creature you control with power greater than that creature's base power, put a number of \\+1/\\+1 counters on that creature equal to the difference", "cada criatura tuya más fuerte que su fuerza base recibe la diferencia en contadores +1/+1"],
	["win", "you win the game", "ganas la partida"],
	["youlose", "you lose the game", "pierdes la partida"],
	["foelose", "(?:target opponent|target player|that player) loses the game", "ese jugador pierde la partida"],
	["regen", "regenerate (?:~|it|enchanted creature|equipped creature)", "la próxima vez que fuera a morir este turno, se gira y sobrevive"],
	["regent", "regenerate (?:another )?target [^.]+", "la que elijas sobrevive la próxima vez que fuera a morir este turno"],
	["venture", "venture into the dungeon", "avanzas una sala en la mazmorra"],
	["initiative", "(?:you )?take the initiative", "coges la iniciativa y te adentras en la Undercity"],
	["manifest", "manifest (?:dread|the top card of your library)|cloak the top card of your library", "pones la carta de arriba boca abajo como 2/2"],
	["shufgy", "shuffle your graveyard into your library", "barajas tu cementerio en la biblioteca"],
	["peektop", "look at the top card of target player's library", "miras la de arriba de la biblioteca de quien elijas"],
	["frozen", "(?:it|that creature|that permanent|those creatures|they) (?:doesn't|don't) untap during (?:its|their) controller's next untap step", "no se endereza en su próximo turno"],
	["fbone", "target instant or sorcery card in your graveyard gains (?:flashback|~) until end of turn\\. the (?:flashback|~) cost is equal to its mana cost", "este turno puedes lanzar esa carta desde el cementerio por su coste"],
	["fball", "each instant and sorcery card in your graveyard gains flashback until end of turn\\. the flashback cost is equal to its mana cost", "este turno puedes lanzar instantáneos y conjuros desde el cementerio"],
	["urza", "~ gains (?:with )?['\"“]?[^.]*create a 0/0 colorless construct.*", "gana la habilidad de crear constructos"],
	["level", "@level", "sube un nivel"], ["station", "@station", "giras otra criatura tuya y pones tantos contadores de carga como su fuerza"], ["constr", "create a construct", "creas un Constructo 0/0 que recibe +1/+1 por cada artefacto tuyo"], ["evolve", "@evolve", "si es más fuerte o resistente que esta, contador +1/+1"], ["dethrone", "@dethrone", "si ataca a quien más vidas tiene, contador +1/+1"], ["training", "@training", "si ataca con otra más fuerte, contador +1/+1"], ["melee", "@melee", "+1/+1 por cada rival al que ataques"], ["hideaway", "@hideaway", "miras las de arriba y exilias una boca abajo"], ["exalted", "@exalted", "si ataca sola, +1/+1"], ["speed", "@speed", "tu velocidad sube 1, una vez por turno, hasta 4"]]
const WHEN := "the next end step|your next end step|the next turn's upkeep|the next upkeep|your next upkeep|your next (?:first |precombat )?main phase|the next main phase"
static var delays: Array = []   # [cuándo, efecto]

static func _delay(when: String, eff: String) -> String:
	var d := [when.strip_edges(), eff.strip_edges().trim_suffix(".")]
	var i := delays.find(d)
	if i < 0:
		delays.append(d)
		i = delays.size() - 1
	return "@later%d" % i

static func _special(eff: String) -> String:
	# "A. B en vez de eso si...": se queda la que toca ahora
	var alt := Combat.rx("^(.+?)\\. (?:[a-z ]+ — )?([^.]+?) instead if ([^.]+)\\.?$").search(eff)
	if alt:
		var c = Watch.known(alt.get_string(3))
		if c != null:
			eff = alt.get_string(2) if c else alt.get_string(1)
	# "revela cartas hasta que..., pone esa carta...": todo es del mismo jugador
	var lk := Combat.rx(WHOSE + " ((?:reveals|exiles) cards from the top of their library until they (?:reveal|exile) an? [^.]+)\\. ([^.]+)(?:\\. ((?:they|that player|the player|then)[^.]+))?").search(eff)
	if lk and not lk.get_string(0).contains("¶"):
		eff = eff.replace(lk.get_string(0), lk.get_string(0).replace(". ", "¶ "))
	for s in SPEC:
		eff = Combat.rx(s[1]).sub(eff, "@" + s[0], true)
	for z in 4:
		var m := Combat.rx("(^|[.,] |then |and )at the beginning of (" + WHEN + "), ([^.]+(?:\\. if you don't, you lose the game)?)").search(eff)
		if m and not (m.get_string(3).contains("to the battlefield") and eff.contains("exile")):
			eff = eff.substr(0, m.get_start()) + m.get_string(1) + _delay(m.get_string(2), m.get_string(3)) + eff.substr(m.get_end())
			continue
		m = Combat.rx("(?:you )?(?:may )?draws? (?:up to )?(\\w+) cards? at the beginning of (" + WHEN + ")").search(eff)
		if m:
			eff = eff.substr(0, m.get_start()) + _delay(m.get_string(2), "draw %s cards" % m.get_string(1)) + eff.substr(m.get_end())
			continue
		m = Combat.rx("((?:exile|sacrifice|destroy|return) (?:it|them|that token|those tokens|the tokens?|that creature|those creatures|~)(?: to its owner's hand)?) at (?:the beginning of )?(" + WHEN + "|end of combat)").search(eff)
		if m == null:
			break
		eff = eff.substr(0, m.get_start()) + _delay(m.get_string(2), m.get_string(1)) + eff.substr(m.get_end())
	return eff

func _init(table: Control) -> void:
	t = table

# ---------------------------------------------------------------- leer

## [[qué, trozo que coincide, ...]] en el orden del texto, y lo que queda sin entender.
const SAME := [
	["permanents you control also gain", "permanents you control gain"],
	["until end of turn, your life total can't change, and permanents you control gain ([a-z ]+)", "your life total can't change. permanents you control gain $1 until end of turn"],
	["(create [^.]*?tapped and attacking) (?:that player|that opponent)(?: or a planeswalker they control)?", "$1"],
	["exchange control of ~ and up to one", "exchange control of ~ and"], ["\\. if you don't or can't make an exchange, sacrifice ~\\.(?: this ability still resolves[^.]*\\.?)?", "."],
	["(nonland|nonbasic|nonartifact), (nontoken|noncreature|nonland)", "$1 $2"],
	["create ([a-z' ]+), an? legendary ([^.]*?) tokens?", "create a legendary $2 token"],
	["(creates? [^.]*? tokens?) named [a-z' ~-]+?(?=\\.| with|,|$)", "$1"],
	["\\ban opponent (draws|discards|loses|mills|gains)", "target opponent $1"],
	["change a target of target spell or ability to ~", "change the target of target spell or ability"],
	["return another creature you control to its owner's hand", "return a creature you control to its owner's hand"],
	["(?:birds, frogs, otters, and rats) you control get \\+1/\\+1 until end of turn\\. untap them", "birds you control get +1/+1 until end of turn. frogs you control get +1/+1 until end of turn. otters you control get +1/+1 until end of turn. rats you control get +1/+1 until end of turn. untap all creatures you control"],
	["return to your hand (target [^.]*?) card in your graveyard", "return $1 card from your graveyard to your hand"],
	["return the top creature card of your graveyard", "return target creature card from your graveyard"],
	["for each creature exiled this way, its controller searches their library for a basic land card\\. those players put those cards onto the battlefield tapped, then shuffle", "its controller searches their library for a basic land card, puts it onto the battlefield tapped, then shuffles"],
	["draw half x cards, rounded down", "draw cards equal to half x"],
	["gains twice x life", "gains life equal to twice x"],
	["(target|copy target) (?:spell, activated ability, or triggered ability|activated or triggered ability|spell, or ability)", "$1 spell or ability"],
	["(target [a-z ]*?spell(?: or ability)?) that targets (?:you or )?an? [a-z ]*?you control", "$1"],
	["(destroy|exile) (all|each) artifacts? and enchantments?", "$1 $2 artifacts or enchantments"],
	["(?:^|(?<=[.] ))(?:spectacle|miracle|surge|web-slinging|undaunted|assist|teamwork|paradigm|freerunning|blitz|prowl|emerge|plot|rebound|cipher|storm)(?: \\d+| (?:\\{[^}]+\\})+)?\\.? ?(?=[A-Za-z~@]|$)", ""],
	["you may put any number of", "put any number of"],
	["(?:the )?.?legend rule.? doesn't apply to permanents you control this turn\\.?", ""],
	["creatures? (?:enters?|entered) (?:the battlefield )?under your control this turn", "creatures you control"],
	["put a \\+1/\\+1 counter on ~ and a \\+1/\\+1 counter on each", "put a +1/+1 counter on ~. put a +1/+1 counter on each"],
	["for each opponent dealt damage", ""],
	["(create a tapped and attacking token that's a copy of) up to one other", "$1 another"],
	["discard up to two cards, then draw that many cards", "discard any cards then draw that many"],
	["with lesser mana value", "with mana value less than that spell"],
	["repeat the following process x times\\. ", "@timesx "],
]

static func plan(eff: String) -> Dictionary:
	eff = Combat.rx("\\([^)]*\\)").sub(eff, "", true).strip_edges()
	eff = eff.replace("\n", " ").replace("’", "'").replace("this turn's", "this turn").replace("shuffle and put the card on top", "shuffle and put that card on top")
	eff = Combat.rx("\\.? ?activate (?:~ )?only (?:as an instant|during your turn|as a sorcery|once each turn)[^.]*\\.?").sub(eff, ".")
	# giros que dicen lo mismo que otros ya conocidos
	for z in SAME:
		eff = Combat.rx(z[0]).sub(eff, z[1], true)
	eff = _special(eff)
	if eff.contains("mill"):
		eff = eff.replace("from among them", "milled this way").replace("from among those cards", "milled this way").replace("from among the milled cards", "milled this way")
	# "haz esto a no ser que...": si la condición se puede mirar, se decide ya
	var no := Combat.rx("([^.,]+?) unless (you control [^.,]+|you attacked this turn|~ has [^.,]+ counters? on it|you have [^.,]+)(?=\\.|,|$)").search(eff)
	if no and Combat.rx("^(?:" + Extra.COND + "|you attacked this turn)$").search(no.get_string(2)):
		var me_c := Game.find(Rules.cur) if Rules.cur != "" else []
		if Extra.when(no.get_string(2), me_c[2] if me_c.size() > 0 else {"u": ""}, Game.pid):
			eff = eff.replace(no.get_string(0), "")
		else:
			eff = eff.replace(no.get_string(0), no.get_string(1))
	var whole := eff
	# "esto si aquello" se lee como "si aquello, esto"
	eff = Combat.rx("(^|\\. )((?!activate|this ability|~ costs|do this)[^.]*?[a-z]) if ((?:you (?!do\\b|don't|cast|would|can't|win)|an opponent |a creature |a player |it (?:was|had|is) |that creature (?:was|had) |this is the )[^.,]+)(?=\\.|$)").sub(eff, "$1if $3, $2", true)
	eff = Combat.rx("(^|\\. )(?!choose)[a-z' ]{3,25} — ").sub(eff, "$1", true)
	eff = Combat.rx("(?:that|the) (?:creature|permanent|land|spell|artifact|player)'s controller|that spell's owner").sub(eff, "its controller", true)
	eff = Combat.rx("until end of turn, ((?!you may)[^.]*? (?:gets?|gains?) [^.]*)").sub(eff, "$1 until end of turn", true)
	var ty := "(?:nonland |noncreature |nonbasic |basic )?(?:artifacts?|creatures?|enchantments?|lands?|planeswalkers?|battles?|instants?|sorcer(?:y|ies)|equipment|vehicles?|permanents?)"
	eff = Combat.rx("\\b(" + ty + "),? (?:and/or|or|and) (?=" + ty + "\\b)").sub(eff, "$1 or ", true) if eff.contains("and/or") else eff
	for z in 4:
		eff = Combat.rx("\\b(" + ty + ")((?:, (?:" + ty + "))+), and (" + ty + ")\\b").sub(eff, "$1$2, or $3")
		eff = Combat.rx("\\b(" + ty + "), (?:or )?(?=(?:or )?" + ty + "\\b)").sub(eff, "$1 or ")
	eff = eff.replace(" or or ", " or ")
	# "that player draws two cards and loses 2 life": el segundo verbo es del mismo
	for z in 3:
		var w := Combat.rx("(target player|target opponent|each opponent|each player|that player|its controller) ((?![^.]*their hand)[^.]*?)(,? (?:and|then) |, )(?=(?:loses|gains|discards|draws|mills|sacrifices) )").search(eff)
		if w == null:
			break
		var again := "that player" if w.get_string(1).begins_with("target") else w.get_string(1)
		eff = eff.substr(0, w.get_start()) + w.get_string(1).replace(" ", "\u00a0") + " " + w.get_string(2) + ". " + again + " " + eff.substr(w.get_end())
	eff = eff.replace("\u00a0", " ")
	eff = Combat.rx("(^|[ ,])(?:he|she) (?=[a-z])").sub(eff, "$1~ ", true)
	eff = Combat.rx("(reveal|look at) (that many|x|\\w+) cards from the top of your library").sub(eff, "$1 the top $2 cards of your library", true)
	eff = eff.replace("instead create that token and ", "create ").replace("each other player", "each opponent").replace("damage to them", "damage to that player").replace("ana value", "ana value")
	eff = Combat.rx(" tokens?((?:,[^.]*?)?,? or) (an?|one|two|three) ([a-z ]+?) tokens?").sub(eff, " token$1 create $2 $3 token", true)
	var info := {"x": "", "toll": ""}
	var q := Combat.rx("(?:,|\\.)? ?where x is ([^.]+?)(?=\\.|, then|$)").search(eff)
	if q:
		info.x = q.get_string(1)
		eff = eff.replace(q.get_string(0), "")
	q = Combat.rx(",? ?unless (?:that player|its controller|they|that opponent|he or she|any opponent|an opponent|the active player|their controller|its owner) pays? (\\{[^ ,.]+\\}(?: for each [^.,]+)?|\\d+ life)").search(eff)
	if q == null:
		q = Combat.rx("(?:that player|they|its controller|that opponent) may pay (\\{[^ ,.]+\\}|\\d+ life)\\. if (?:the player|they|that player|he or she|that opponent) (?:doesn't|don't|does not),? ?").search(eff)
	if q:
		info.toll = q.get_string(1)
		eff = eff.replace(q.get_string(0), "")
	eff = Combat.rx("\\b(on|sacrifice|return|untap|tap) (him|her)\\b").sub(eff, "$1 ~", true).replace(" and lose ", " and you lose ").replace("they lose ", "that player loses ").replace("they discard ", "that player discards ")
	var all: Array = []
	for r in [
		["earthb", "earthbend (\\d+|x)"],
		["addty", "((?:another |up to one )?target [^.,]*?|~|it|that creature|that permanent) becomes an? ([a-z ]+?) in addition to its other (?:creature )?types( until end of turn)?"],
		["ignite", "target creature you control deals damage equal to its power to each other creature( and each opponent)?"], ["dly", "@later(\\d+)"], ["spec", "@([a-z]+)"],
		["cost", "(?:you may )?pay (\\{[^ .,]*\\}|\\d+ life|x life)"],
		["own", "return (an?|two) ([a-z ]*?)(?: you control)? to (?:its|their) owner's hand"],
		["connive", "(?:~|it|that creature|target creature you control) connives?"],
		["amass", "amass (?:[a-z]+ )?" + N], ["discover", "(?:discover) (\\d+|x)"],
		["pumpall", "(each creature|creatures you control|other creatures you control|each creature you control)(?: with [^.,]*?)? (?:gains? ([a-z ,]+?) and )?gets? ([+-](?:\\d+|x))/([+-](?:\\d+|x))(?: and gains? ([a-z ,]+?))? until end of turn"],
		["hand", "put (?:an?|up to one|up to two) ([a-z, ]*?)cards?(?: with [^.]*?)? from your hand onto the battlefield(?: tapped)?"],
		["handex", "exile (?:an?) ([a-z ,]*?)cards?(?: with [^.]*?)? from your hand"],
		["look", "look at the top (?:(card)|" + N + " cards) of your library"],
		["damagex", "deals damage equal to ([^.]*?) to (any target|each opponent|target [^.,]+|that player|you)"],
		["gainx", "(its controller |target player |that player |target opponent )?(?:you )?gains? life equal to ([^.,]+)"], ["losex", "(you|each opponent|that player|target player|target opponent) loses? life equal to ([^.,]+)"],
		["topyard", "put target ([a-z ]*?)cards? from your graveyard on top of your library"],
		["draw", "(each player |target player |target opponent |each opponent |that player |its controller )?(?:you )?(?:may )?draws? " + N + " (?:additional )?cards?(?: for each ([^.,]+))?"],
		["drawx", "(each player |target player |target opponent |that player |its controller )?(?:you )?(?:may )?draws? cards equal to ([^.,]+)"],
		["lose", "(you|each opponent|each player|target player|target opponent|that player|defending player|its controller) loses? " + N + " life(?: for each ([^.,]+))?"],
		["gain", "(each player |target player |its controller |that player |target opponent )?(?:you )?(?:may )?gains? " + N + " life(?: for each ([^.,]+))?"],
		["damage", "deals? " + N + " damage to (any target|that permanent or player|each of (?:up to )?[^.,]+|any other target|each opponent|each player|each creature|target [^.,]+|that player|you|defending player)"],
		["mill", "(each player |each opponent |target player |target opponent |that player |its controller )?(?:you )?(?:may )?mills? " + N + " cards?"],
		["scry", "scry " + N], ["surveil", "surveil " + N],
		["prolif", "proliferate"], ["clue", "investigate"],
		["copy", "creates? (?:a|" + N + ") (?:tapped )?(?:and attacking )?tokens? that(?:'s| is|'re| are) (?:a )?cop(?:y|ies) of ([^.,]+)"],
		["token", "creates? " + N + " ((?!tokens?\\b)[^.]*?) tokens?(?: with (" + More.words() + "))?(?: for each ([^.,]+)| equal to ([^.,]+))?"],
		["count", "puts? " + N + " ([+-]\\d+/[+-]\\d+|[a-z]+) counters? on (each other [^.,]+|each [^.,]+|another target [^.,]+|(?:each of )?(?:up to (?:one|two|three|four|x) |one or two |any number of |two |three )?(?:another |other )?target [^.,]+|~|it|that creature|equipped creature|enchanted creature|a [^.,]+?)(?: for each ([^.,]+)| equal to ([^.,]+))?(?=[.,]|$| and | then )"],
		["pump", "(~|it|that creature|creatures you control|each other [^.,]+?|other creatures you control|(?:another |up to one )?target [^.,]+?|equipped creature|enchanted creature) gets? ([+-](?:\\d+|x))/([+-](?:\\d+|x))(?: and gains? ([a-z ,]+?))? until end of turn"],
		["give", "(~|it|that creature|creatures you control|(?:another |up to one )?target [^.,]+?) gains? ([a-z ,]+?) until end of turn"],
		["zap", "(destroy|exile|gain control of|return|tap|untap) ((?:up to (?:one|two|three|four|x) |x |one or two |any number of |two |three )?(?:another |other )?target [^.,]+?)(?: to (its owner's hand|their owner's hand|your hand|the battlefield)(?: under your control)?| from your graveyard to (your hand|the battlefield)| until [^.]*)?(?=[.,]|$)"],
		["back", "return (~|it|this card)(?: from your graveyard)? to (your hand|its owner's hand|the battlefield)"],
		["wipe", "(destroy|exile) (?:all|each) creatures?(?=[.,]|$)"],
		["untap", "untap (~|it|all creatures you control|each creature you control|all lands you control)"],
		["tapme", "(?<!un)tap (~|it)(?=[.,]|$)"],
		["search", "search your library for ([^.,]+)"],
		["sac", "(each opponent|each player|target opponent|target player|that player|defending player|its controller)?(?:you )?(?: ?may )? ?sacrifices? (~|it|another|any number of|an?|one|two|three|four|five|six|thirteen|x|\\d+)( [^.,]+)?"],
		["discard", "(each opponent|each player|target opponent|target player|that player|its controller)?(?:you )?(?: ?may )? ?discards? " + N + " cards?"],
		["top", "exile the top (?:(card)|" + N + " cards)(?: of your library)?(?! of)"],
		["monarch", "becomes? the monarch"], ["energy", "(?:you )?gets? ((?:\\{e\\})+)"],
		["flip", "(?:transform|convert) (?:~|it)(?=[.,]|$)"],
		["stop", "counter (?:target ([a-z ,]*?)(?:spell|ability)(?: or [a-z ]*?ability)?(?: with mana value (?:\\d+|x)(?: or (?:less|greater))?)?|that spell|it(?=[.,]|$))"],
	] + More.rules():
		for m in Combat.rx(r[1]).search_all(eff):
			all.append({"k": r[0], "a": m.get_start(), "b": m.get_end(), "m": m.strings})
	# lo entrecomillado no se hace ahora: es una habilidad que se da
	var inq := Combat.rx("\"[^\"]*\"").search_all(eff)
	if inq.size() > 0:
		all = all.filter(func(s): return not inq.any(func(q): return s.a > q.get_start() and s.a < q.get_end()))
		for s in all:
			if s.k == "token":
				var tail := Combat.rx("^(?: with| and|,)* ?\"([^\"]*)\"").search(eff.substr(s.b))
				if tail:
					s.b += tail.get_end()
					s["q"] = tail.get_string(1)
	# lo que solo se anuncia deja paso a lo que se sabe hacer
	all = all.filter(func(x): return not x.k in ["note", "watcht"] or not all.any(func(y): return not y.k in ["note", "watcht", "cond", "ifdo"] and y.a <= x.a + 1 and y.b >= x.b - 8))
	all.sort_custom(func(x, y): return x.a < y.a or x.a == y.a and x.b > y.b)
	var out: Array = []
	var end := -1
	for s in all:
		if s.a >= end:
			out.append(s)
			end = s.b
	# lo que ningún paso cubre
	var rest: Array = []
	var at := 0
	var gaps: Array = []
	for x in out:
		gaps.append(eff.substr(at, maxi(0, x.a - at)))
		at = maxi(at, x.b)
	gaps.append(eff.substr(at))
	for g in gaps:
		for cut in g.split("."):
			if cut.contains("unless"):
				rest.append("unless" + cut.get_slice("unless", 1) + " (" + eff.substr(maxi(0, eff.find("unless")), 70) + ")")
				continue
			if Combat.rx("\\b(then|and|you|may|if|do|when|the|a|an|it|that|to|of|this|each|their|its|instead|up|in|any|order|for|or|they|choose|one|with|under|your|control|also|turn)\\b|[^a-z]").sub(cut, "", true).length() > 7:
				rest.append(cut.strip_edges().trim_prefix(",").strip_edges())
	# "su controlador puede buscar una tierra...": lo hace el juego del otro jugador
	if rest.size() > 0:
		for s in Combat.rx("(?:^|(?<=\\. )|(?<=, then ))" + WHOSE + " (may )?([^.]+)").search_all(eff):
			if not rest.any(func(r): return s.get_string(0).contains(r.left(24))):
				continue
			var said := ("you may " if s.get_string(2) != "" else "") + second(s.get_string(3))
			var sub := plan(said)
			if sub.steps.is_empty() or sub.rest.size() > 0:
				continue
			out = out.filter(func(x): return x.b <= s.get_start() or x.a >= s.get_end())
			out.append({"k": "other", "a": s.get_start(), "b": s.get_end(), "m": PackedStringArray([s.get_string(0), s.get_string(1), said])})
			rest = rest.filter(func(r): return not s.get_string(0).contains(r))
		out.sort_custom(func(x, y): return x.a < y.a)
	return {"steps": out.filter(func(x): return x.k != "-"), "rest": rest, "eff": eff, "x": info.x, "toll": info.toll}

const WHOSE := "(its controller|its owner|that player|that opponent|target player|target opponent|an opponent|each opponent|each player|you and target opponent each|you and that player each|two target players each|defending player)"

## De "searches their library" a "search your library", para que lo lea el juego de quien toca.
static func second(t: String) -> String:
	t = Combat.rx("\\b(searches|draws|loses|gains|discards|mills|sacrifices|reveals|puts|shuffles|exiles|creates|chooses|returns|pays|gets|takes|looks|adds|untaps|taps|scries|surveils|manifests|cloaks|proliferates|investigates|connives|repeats)\\b").sub(t, "<$1>", true)
	for m in Combat.rx("<([a-z]+)>").search_all(t):
		var w := m.get_string(1)
		t = t.replace(m.get_string(0), {"searches": "search", "scries": "scry"}.get(w, w.trim_suffix("s")))
	for q in [["their", "your"], ["they control", "you control"], ["they own", "you own"], ["they", "you"], ["that player", "you"]]:
		t = Combat.rx("\\b" + q[0] + "\\b").sub(t, q[1], true)
	t = t.replace("¶", ".").replace("you puts", "you put").replace("the player", "you").replace("you may cast that card without paying its mana cost", "cast that card without paying its mana cost")
	t = Combat.rx("\\. (?:then )?you (put|shuffle|cast|exile)").sub(t, ". $1", true)
	return t.replace(" of your choice", "").strip_edges()

# ---------------------------------------------------------------- preguntar

## Espera a que se cierre la ventana. st.v trae la respuesta.
func _wait(v: Control, st: Dictionary) -> Variant:
	while is_instance_valid(v) and v.is_inside_tree() and not st.done:
		await get_tree().process_frame
	return st.get("v")

## Varios triggers iguales de una vez: se contesta una vez y vale para todos.
var batch := 0          # cuántos se hacen juntos
var memo := {}
var asked := 0

func _again(kind: String) -> String:
	asked += 1
	return "%s%d" % [kind, asked]

func number(title: String, now := 1) -> int:
	var k := _again("n")
	if batch > 1 and memo.has(k):
		return memo[k]
	memo[k] = await _ask_number(title, now)
	return memo[k]

func player(title: String, foes := true) -> String:
	var k := _again("p")
	if batch > 1 and memo.has(k):
		return memo[k]
	memo[k] = await _ask_player(title, foes)
	return memo[k]

func cards(title: String, l: Array, most := 1) -> Array:
	var k := _again("c")
	if batch > 1 and memo.has(k):
		var same: Array = l.filter(func(x): return memo[k].has(str(x[1].get("u", x[1].get("id", "")))))
		if memo[k].is_empty():
			did = false
			return []
		if same.size() == memo[k].size():
			did = true
			last = same.map(func(x): return [x[0], x[1].duplicate(true), Combat.pt(x[1])])
			return same
	var got := await _ask_cards(title, l, most)
	memo[k] = got.map(func(x): return str(x[1].get("u", x[1].get("id", ""))))
	return got

func _all_box(v: Control) -> void:
	if batch < 2:
		return
	var one := CheckBox.new()
	var n := batch
	one.text = Lang.x("Lo mismo para los %d triggers") % n
	one.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	one.button_pressed = true
	one.toggled.connect(func(on): batch = n if on else 1)
	v.add_child(one)

func _ask_number(title: String, now := 1) -> int:
	var v := UI.dialog(t, title, 520, false)
	var st := {"done": false, "v": 0}
	_why(v)
	var n := SpinBox.new()
	n.max_value = 999
	n.value = now
	v.add_child(n)
	_all_box(v)
	v.add_child(UI.button("Seguir", func():
		n.apply()
		st.v = int(n.value)
		st.done = true
		UI.close(v), true))
	return await _wait(v, st)

func _ask_player(title: String, foes := true) -> String:
	var l: Array = Game.players().filter(func(p): return not Game.state(p).get("dead", false) and (not foes or p != Game.pid))
	if l.size() <= 1:
		return l[0] if l.size() == 1 else ""
	var v := UI.dialog(t, title, 520, false)
	var st := {"done": false, "v": ""}
	_why(v)
	for p in l:
		v.add_child(UI.button(Game.pname(p), func():
			st.v = p
			st.done = true
			UI.close(v)))
	_all_box(v)
	v.add_child(UI.button("A nadie", func():
		st.done = true
		UI.close(v)))
	return await _wait(v, st)

## Qué carta pregunta y qué está haciendo, debajo del título.
func _why(v: Control) -> void:
	if src.get("s", "") == "" and src.get("n", "") == "":
		return
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	if src.get("s", "") != "":
		var box := Control.new()
		box.custom_minimum_size = Vector2(76, 76 * CardView.RATIO)
		var cv := CardView.new()
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(cv)
		h.add_child(box)
		cv.setup(src, Game.pid, "hand")
		cv.place(Vector2.ZERO, box.custom_minimum_size, 0, false)
	var c := VBoxContainer.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var a := UI.label(Cards.display_name(str(src.get("s", "")), str(src.get("n", ""))), 18, UI.LIGHT)
	a.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	c.add_child(a)
	var tx := ""
	if doing.size() == 2:
		tx = Explain.step(doing[0], doing[1], src)
	if say.to_lower().contains(tx.to_lower()):
		tx = ""
	if say != "":
		tx = (tx.left(1).to_upper() + tx.substr(1) + ".\n" if tx != "" else "") + "«" + say.left(260) + ("…»" if say.length() > 260 else "»")
	elif tx != "":
		tx = tx.left(1).to_upper() + tx.substr(1) + "."
	var b := UI.label(tx, 16, UI.SOFT)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.custom_minimum_size.x = 280
	c.add_child(b)
	h.add_child(c)
	v.add_child(h)

## Elegir cartas de una lista de [jugador, carta].
func _ask_cards(title: String, l: Array, most := 1) -> Array:
	if l.is_empty():
		did = false
		t.show_toast("No hay nada que elegir")
		return []
	var v := UI.dialog(t, title, 860, false)
	var st := {"done": false, "v": []}
	_why(v)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(860, 420 if l.size() > 6 else 215)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var g := HFlowContainer.new()
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	sc.add_child(g)
	for x in l:
		var b := Button.new()
		b.flat = true
		b.custom_minimum_size = Vector2(134, 134 * CardView.RATIO)
		g.add_child(b)
		var cv := CardView.new()
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(cv)
		cv.setup(x[1], x[0], "bf")
		cv.place(Vector2.ZERO, b.custom_minimum_size, 0, false)
		b.mouse_entered.connect(func(): t.preview(x[1]))
		b.pressed.connect(func():
			if st.v.has(x):
				st.v.erase(x)
			else:
				st.v.append(x)
			cv.selected = st.v.has(x)
			cv.over.queue_redraw()
			if st.v.size() >= most:
				st.done = true
				UI.close(v))
	_all_box(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	if most > 1:
		h.add_child(UI.button("Listo", func():
			st.done = true
			UI.close(v), true))
	h.add_child(UI.button("Ninguna", func():
		st.v = []
		st.done = true
		UI.close(v)))
	var got: Array = await _wait(v, st)
	did = got.size() > 0
	if did:
		last = got.map(func(x): return [x[0], x[1].duplicate(true), Combat.pt(x[1])])
	return got

func _x(title := "¿Cuánto vale X?", now := 1) -> int:
	if xtext != "":
		var v := More.value(xtext, src)
		if v >= 0:
			return v
		title = "X: " + xtext
	# la X vale lo mismo en todo el texto: se pregunta una vez
	if xval < 0:
		xval = await number(title, now)
	return xval

func _worth(what: String, title: String) -> int:
	what = what.replace("that creature's ", "its ")
	if what.contains("lost this way") or what.contains("dealt this way") or what in ["that much", "that many"]:
		return tally
	if last.size() > 0 and what in ["its power", "its toughness"]:
		return maxi(0, last[0][2].x if what == "its power" else last[0][2].y)
	if last.size() > 0 and what in ["its mana value", "that card's mana value", "that spell's mana value"]:
		return int(Cards.db.get(str(last[0][1].get("s", "")), {}).get("cmc", 0))
	var v := More.value(what, src)
	return v if v >= 0 else await number(title)

func _amount(w: String, each := "", title := "¿Cuántas?") -> int:
	if w == "x":
		return await _x()
	if w in ["that much", "that many"] and tally > 0:
		return tally
	var n: int = int(w) if w.is_valid_int() else int(Watch.NUM.get(w, 0))
	if n == 0:
		n = await number(title)
	if each != "":
		var k := 0
		var z := Combat.rx("^([a-z ]+?) you control$").search(each)
		if z:
			return n * Watch._count(z.get_string(1))
		var v := More.value("the number of " + each, src)
		if v >= 0:
			return n * v
		n *= await number("¿Cuántas veces? %s" % each, k)
	return n

## Permanentes que encajan con "target ...".
func _table(noun: String) -> Array:
	var isnt := Combat.rx(" that (?:isn't|aren't) an? ([a-z]+)").search(noun)
	if isnt:
		return _table(noun.replace(isnt.get_string(0), "")).filter(func(x): return not Watch._types(x[1]).to_lower().contains(isnt.get_string(1)))
	if Combat.rx("\\b(?:un)?blocked |\\battacking ").search(noun) and noun.contains("attacking"):
		return _table(noun.replace("attacking ", "")).filter(func(x): return x[1].has("atk"))
	var c := noun.replace("up to one ", "").replace("up to two ", "").replace("target ", "")
	var f: Dictionary = Watch._filter(c, c)
	f.sub = []
	var kin := More.kinds(c)
	var out: Array = []
	for p in Game.players():
		for k in Game.state(p).get("zones", {}).get("bf", []):
			if Watch._fits(f, k, p, src) and not (c.contains("nonland") and Watch._types(k).contains("Land")) and not (c.contains("noncreature") and Game.is_creature(k)):
				out.append([p, k])
	# "target goblin": solo los que lo son, si se reconoce el tipo
	if kin.size() > 0:
		var few: Array = out.filter(func(x): return kin.any(func(w): return Watch._types(x[1]).to_lower().contains(w)))
		if few.size() > 0 or noun.ends_with("you control"):
			return few
	return out

static var spent_x: Array = []

## Se ha pedido un objetivo y no había, o no se ha elegido ninguno.
var missed := false

func _one(noun: String, title: String, most := 1) -> Array:
	var o := await _one_of(noun, title, most)
	if noun.contains("target"):
		missed = o.is_empty()
	return o

func _one_of(noun: String, title: String, most := 1) -> Array:
	var l := _table(noun)
	if noun.contains("target") and Game.me.mode != "manual":
		l = l.filter(func(x): return not Extra.shielded(x, src))
	var o: Array = []
	var crime := false
	for x in await cards(title, l, most):
		if noun.contains("target") and x[0] != Game.pid and not crime:
			crime = true
			Watch._fire("crime", Game.pid, {})
		if noun.contains("target") and Game.me.mode != "manual" and x[0] != Game.pid and not await _ward(x):
			continue
		o.append(x)
	return o

## Protección (ward): se paga o no le hace efecto.
func _ward(x: Array) -> bool:
	for cost in Extra.wards(x[1], x[0]):
		var say: String = cost.replace("pay ", "").replace(" life", " vidas").replace("discard a card", "descartar una carta").replace("sacrifice a", "sacrificar un")
		if await _pick_one(Lang.x("%s tiene protección: ¿pagas %s?") % [Cards.display_name(x[1].get("s", ""), x[1].get("n", "")), say], [Lang.x("Pagar")], true, "No: no le hace efecto") == "":
			Game.say("no paga la protección de %s." % Game.tag(x[1]))
			return false
		if cost.contains("{"):
			Game.mark()
			Purse.owe(cost, 0, x[1], true)
			Game._commit()
		else:
			var keep := [src, cur, last]
			await run(src, cost)
			src = keep[0]
			cur = keep[1]
			last = keep[2]
	return true

func _who(w: String) -> Array:
	w = w.strip_edges()
	match w:
		"", "you":
			return [Game.pid]
		"each opponent":
			return t._opponents().filter(func(p): return not Game.state(p).get("dead", false))
		"each player":
			return Game.players().filter(func(p): return not Game.state(p).get("dead", false))
	if w == "its controller" and last.size() > 0:
		return [last[0][0]]
	if w in ["that player", "that opponent", "they", "defending player"]:
		if lastp != "":
			return [lastp]
		if cause != "":
			return [cause]
	var p := await player("¿A quién?", w != "target player")
	lastp = p
	return [p] if p != "" else []

## Vínculo vital del daño que no es de combate.
func _drain(n: int) -> void:
	if n <= 0 or Game.me.mode == "manual" or src.get("u", "") == "":
		return
	var f := Game.find(str(src.u))
	if f.is_empty() or f[0] != "bf":
		return
	var yes := Combat.has(f[2], "lifelink")
	if not yes and Watch._types(f[2]).contains("Planeswalker"):
		for m in Combat.rx("(as long as it's your turn, )?(?:creatures and )?planeswalkers you control have lifelink").search_all(Extra.said()):
			yes = yes or m.get_string(1) == "" or Game.table.active == Game.pid
	if yes:
		Game.obey({"act": "life", "n": n})

## Pide algo a otro jugador: la IA lo cumple sola; a una persona le sale el aviso.
func _send(p: String, d: Dictionary) -> void:
	if d.get("dmg", false):
		d = d.merged({"n": -Extra.boost(Game.pid, p, -int(d.n), src, false)}, true)
		_drain(-int(d.n))
	if p == Game.pid:
		Game.obey(d)
	elif Game.is_bot(p):
		Game.tell(p, d)
	else:
		Game.tell(p, d.merged({"src": {"s": src.get("s", ""), "n": src.get("n", "")}}), "ask")

## A quién se refiere «it»: a lo último que se ha nombrado antes; si no hay nada,
## a la carta que ha hecho saltar el trigger, y si no, a esta.
func _it() -> Array:
	if missed:
		return []
	var at: int = int(doing[0].a) if doing.size() == 2 else 0
	var head := cur.substr(0, at)
	var ti := head.rfind("target ")
	var mi := head.rfind("~")
	if ti > mi and last.size() > 0:
		return last.filter(func(x): return x[0] == Game.pid).map(func(x): return x[1].u)
	if mi < 0 and born != "" and born != str(src.get("u", "")):
		var f := Game.find(born)
		if not f.is_empty() and f[0] == "bf":
			return [born]
	return _me()

func _me() -> Array:
	return [src.u] if not Game.find(src.get("u", "")).is_empty() else []

## Las mías a las que se refiere el texto: ~, each creature, target...
func _mine(w: String, title: String) -> Array:
	if w == "it":
		return _it()
	if w == "~":
		return _me()
	if w in ["that creature", "that permanent", "that land", "that artifact", "that token", "that vehicle"]:
		var head := cur.substr(0, int(doing[0].a) if doing.size() == 2 else 0)
		if (head.contains("target ") or head.contains("choose")) and last.size() > 0:
			return last.filter(func(x): return x[0] == Game.pid).map(func(x): return x[1].u)
		var bf := Game.find(born) if born != "" else []
		if not bf.is_empty() and bf[0] == "bf":
			return [born]
	if w in ["equipped creature", "enchanted creature"]:
		return [src.a] if src.has("a") else []
	if w.ends_with("you control") and not w.contains("target") and not w.begins_with("a") and not w.contains("creatures you control") and not w.contains("each creature") and not w.contains("other creature"):
		return _table(w.trim_prefix("each ").trim_prefix("all ")).filter(func(x): return x[0] == Game.pid and (not w.contains("other") or x[1].u != src.get("u", ""))).map(func(x): return x[1].u)
	if w.begins_with("each ") or w.contains("creatures you control"):
		var l: Array = Game.me.zones.bf.filter(Game.is_creature)
		if w.contains("other"):
			l = l.filter(func(c): return c.u != src.get("u", ""))
		return l.map(func(c): return c.u)
	return []

# ---------------------------------------------------------------- hacer

## eff: texto del efecto. Devuelve falso si no se ha entendido nada.
func run(card: Dictionary, eff: String) -> bool:
	src = card
	Rules.cur = str(card.get("u", ""))
	if eff == "equip":
		var to := await cards("¿A quién se lo equipas?", _table("creature you control"))
		if to.size() > 0:
			Game.attach([card.u], to[0][1].u)
		return true
	if eff.begins_with("add "):
		var got := Purse.made(eff)
		if got.size() > 0:
			Game.mark()
			Purse.earn(got)
			Game._commit()
			return true
	# "elige una": se pregunta antes de nada
	if eff.contains("•"):
		var opts: Array = Array(eff.split("•")).slice(1).map(func(x): return x.strip_edges())
		var head := eff.get_slice("•", 0)
		var most := opts.size() if Combat.rx("one or both|one or more|any number|up to").search(head) else (3 if head.contains("choose three") else (2 if head.contains("choose two") else 1))
		if Rules.flag(str(card.get("u", ""))) == "entwine":
			most = opts.size()
		var good := true
		for i in most:
			var o := await _pick_one("Elige una" if most == 1 else "Elige una (%d de %d)" % [i + 1, most], opts, i > 0)
			if o == "":
				break
			good = await run(card, o) and good
			opts.erase(o)
		return good
	missed = false
	# la X que se acaba de pagar con lealtad
	if spent_x.size() == 2 and spent_x[0] == str(src.get("u", "")) and eff.contains("mana value x"):
		eff = eff.replace("mana value x", "mana value %d" % spent_x[1])
	spent_x = []
	var lim := Combat.rx("mana value less than or equal to (?:~|its|this creature|that creature)(?:'s)? power").search(eff)
	if lim:
		var me_now := Game.find_any(str(src.get("u", "")))
		eff = eff.replace(lim.get_string(0), "mana value %d or less" % maxi(0, Combat.pt(me_now[1] if me_now.size() > 0 else src).x))
	var p := plan(eff)
	if p.steps.is_empty():
		return false
	xtext = p.x
	xval = -1
	if p.toll != "":
		var paid = null
		if cause != "" and cause != Game.pid and Game.me.mode != "manual" and Combat.rx("^(\\{(\\d+|[wubrgc])\\})+$|^\\d+ life$").search(p.toll):
			paid = await Game.ask_other(cause, "pay", {"cost": p.toll, "src": {"s": src.get("s", ""), "n": src.get("n", "")}})
			if paid != null:
				Game.say(("%s paga %s por %s." if paid else "%s no paga %s por %s.") % [Game.pname(cause), str(p.toll).to_upper() if p.toll.contains("{") else p.toll.replace(" life", " vidas"), Game.tag(src)])
		if paid == null:
			paid = await _pick_one("¿Han pagado %s?" % p.toll, [Lang.x("No han pagado")], true, "Sí, han pagado") == ""
		if paid:
			return true
	# "esto o lo otro": se pregunta cuál
	var clean: String = p.eff
	cur = clean
	var skip := -1
	for i in p.steps.size():
		var s: Dictionary = p.steps[i]
		if i <= skip:
			continue
		if s.k in ["cond", "ifdo", "ifnot"]:
			var go := did
			if s.k == "ifnot":
				go = not did
			elif s.k == "cond":
				var h = Watch.known(s.m[1])
				if h == null and Combat.rx("^(?:" + Extra.COND + ")$").search(s.m[1]):
					var at := Game.find(str(src.get("u", "")))
					h = Extra.when(s.m[1], at[2] if at.size() > 0 else src, Game.pid)
				go = h if h != null else await _pick_one("¿Se cumple? %s" % s.m[1], [Lang.x("Sí")], true, "No") != ""
				did = go
			if not go:
				var stop := clean.find(".", s.b)
				for z in range(i + 1, p.steps.size()):
					if stop < 0 or p.steps[z].a < stop:
						skip = z
			continue
		did = true
		var alt: Array = [s]
		while i + alt.size() < p.steps.size():
			var nx: Dictionary = p.steps[i + alt.size()]
			if not clean.substr(alt[-1].b, nx.a - alt[-1].b).strip_edges() in ["or", ", or", "or you"]:
				break
			alt.append(nx)
		if alt.size() > 1:
			skip = i + alt.size() - 1
			var words: Array = alt.map(func(x): return clean.substr(x.a, x.b - x.a).strip_edges())
			var w := await _pick_one("Elige una", words, false)
			s = alt[maxi(0, words.find(w))]
		quoted = str(s.get("q", ""))
		doing = [s, p]
		if not await _more(s.k, s.m):
			await _do(s.k, s.m)
		if s.k == "copy":
			_copied(cur)
		if batch > 1:
			await get_tree().process_frame
		else:
			await get_tree().create_timer(0.12).timeout
	if p.rest.size() > 0:
		t.show_toast("Falta esto, hazlo tú: %s" % ". ".join(p.rest))
	return true

## Botones con textos de la carta. "" si no quiere más.
func _pick_one(title: String, opts: Array, stop: bool, end := "Ya está") -> String:
	var k := _again("o")
	if batch > 1 and memo.has(k) and (memo[k] == "" or opts.has(memo[k])):
		return memo[k]
	memo[k] = await _ask_one(title, opts, stop, end)
	return memo[k]

func _ask_one(title: String, opts: Array, stop: bool, end := "Ya está") -> String:
	var v := UI.dialog(t, title, 620, false)
	var st := {"done": false, "v": ""}
	_why(v)
	for o in opts:
		var b := UI.button(o, func():
			st.v = o
			st.done = true
			UI.close(v))
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		v.add_child(b)
	_all_box(v)
	if stop:
		v.add_child(UI.button(end, func():
			st.done = true
			UI.close(v), true))
	return await _wait(v, st)

func _do(k: String, m: PackedStringArray) -> void:
	match k:
		"own":
			var l := _table(m[2].strip_edges().trim_suffix("s") + " you control")
			var got := await cards("¿Cuál vuelve a la mano?", l, 2 if m[1] == "two" else 1)
			if got.size() > 0:
				Game.move(got.map(func(x): return x[1].u), "hand")
		"connive":
			Game.draw_cards(1)
			await get_tree().create_timer(0.2).timeout
			var got := await cards("¿Qué descartas?", Game.me.zones.hand.map(func(c): return [Game.pid, c]))
			if got.size() > 0:
				var land: bool = str(Cards.db.get(got[0][1].s, {}).get("type", "")).contains("Land")
				Game.move([got[0][1].u], "gy")
				if not land and _me().size() > 0:
					Game.counter(_me(), "+1/+1", 1)
		"amass":
			var n: int = await _amount(m[1])
			var army := func() -> Array: return Game.me.zones.bf.filter(func(c): return Watch._types(c).contains("Army"))
			if army.call().is_empty():
				await Game.add_token("", "Ejército", 1, {"n": "Ejército", "type": "Token Creature — Army", "text": "", "p": "0", "t": "0"})
			if army.call().size() > 0 and n > 0:
				Game.counter([army.call()[0].u], "+1/+1", n)
		"discover":
			var n: int = int(m[1]) if m[1].is_valid_int() else await _x()
			t.dig("Descubrir %d" % n, func(k): return not t._land(k) and int(k.get("cmc", 0)) <= n)
		"pumpall":
			var x := 0
			if (m[3] + m[4]).contains("x"):
				x = await _x("¿Cuánto vale X?", Watch._count("creatures"))
			var val := func(w: String) -> int: return (x if w.begins_with("+") else -x) if w.contains("x") else int(w)
			var kw: Array = Aura.KW.map(func(q): return q[0]).filter(func(q): return (m[2] + (m[5] if m.size() > 5 else "")).contains(q))
			var u := _mine("other creatures you control" if m[1].begins_with("other") else "creatures you control", "")
			if u.size() > 0:
				Game.grant(u, val.call(m[3]), val.call(m[4]), kw, false)
			if m[1] == "each creature":
				for q in _table("creature you don't control"):
					if val.call(m[4]) < 0:
						_hit([q], -val.call(m[4]))
		"hand", "handex":
			var l: Array = Game.me.zones.hand.filter(func(c): return More.fits(c, m[1], ""))
			var got := await cards("¿Cuál pones en la mesa?" if k == "hand" else "¿Cuál exilias?", l.map(func(c): return [Game.pid, c]))
			if got.size() > 0:
				Game.move([got[0][1].u], "bf" if k == "hand" else "ex", {"put": true} if k == "hand" else {})
		"look":
			t.browse(Game.pid, "lib", 1 if m[1] == "card" else await _amount(m[2]))
			while t.browser.has("root") and is_instance_valid(t.browser.root) and not t.browser.root.is_queued_for_deletion():
				await get_tree().process_frame
		"damagex":
			var n := await _worth(m[1], "¿Cuánto daño? %s" % m[1])
			if n > 0:
				await _do("damage", PackedStringArray([m[0], str(n), m[2]]))
		"gainx", "losex":
			var n := await _worth(m[m.size() - 1], "¿Cuántas vidas? %s" % m[m.size() - 1])
			if n > 0:
				var whom := await _who(m[1])
				tally = n * whom.size()
				for q in whom:
					_send(q, {"act": "life", "n": n if k == "gainx" else -n})
		"topyard":
			var got := await cards("¿Cuál va encima de la biblioteca?", Game.me.zones.gy.filter(func(c): return Watch.TYPES.filter(func(x): return m[1].contains(x)).all(func(x): return str(Cards.db.get(c.s, {}).get("type", "")).to_lower().contains(x))).map(func(c): return [Game.pid, c]))
			if got.size() > 0:
				Game.move([got[0][1].u], "lib")
		"cost":
			if m[1] == "x life":
				Game.set_life(int(Game.me.life) - await _x())
			elif await _pick_one("¿Pagas %s?" % m[1], [Lang.x("Pagar")], true, "No pagar") == "":
				did = false
			elif m[1].ends_with("life"):
				Game.set_life(int(Game.me.life) - int(m[1]))
			else:
				Game.mark()
				Purse.owe(m[1].to_upper(), 0, src, true)
				Game._commit()
		"draw", "mill", "gain", "lose", "discard":
			var pre := m[1].strip_edges()
			var n: int = await _amount(m[2], m[3] if m.size() > 3 else "")
			if n <= 0:
				return
			var whom := await _who(pre)
			tally = n * whom.size()
			for q in whom:
				if k == "draw":
					_send(q, {"act": "draw", "n": n})
				elif k == "mill":
					_send(q, {"act": "mill", "n": n})
				elif k == "gain":
					_send(q, {"act": "life", "n": n})
				elif k == "lose":
					_send(q, {"act": "life", "n": -n})
				elif q == Game.pid:
					var l := await cards("¿Qué descartas? (%d)" % n, Game.me.zones.hand.map(func(c): return [Game.pid, c]), n)
					if l.size() > 0:
						Game.move(l.map(func(x): return x[1].u), "gy")
				else:
					_send(q, {"act": "discard", "n": n})
		"drawx":
			var n := await _worth(m[2], "¿Cuántas cartas? %s" % m[2])
			if n > 0:
				for q in await _who(m[1]):
					_send(q, {"act": "draw", "n": n})
		"damage":
			var n: int = await _amount(m[1], "", "¿Cuánto daño?")
			var w := m[2]
			if w in ["any other target", "that permanent or player"]:
				w = "any target"
			if w.begins_with("each of"):
				_hit(await cards("¿A cuáles? (%d de daño)" % n, _table("creature"), _many(w)), n)
			elif w.begins_with("each creature"):
				for x in _table("creature"):
					if Combat.pt(x[1]).y <= n:
						_send(x[0], {"act": "gy", "u": [x[1].u]})
			elif w == "any target" or Combat.rx("\\b(player|opponent)s?\\b").search(w) and Combat.rx("planeswalker|creature|battle").search(w) and w.begins_with("target "):
				# a un jugador o a algo de la mesa: se elige primero a cuál de los dos
				var nouns: Array = ["creature", "planeswalker", "battle"].filter(func(x): return w == "any target" or w.contains(x))
				var foe := w.contains("opponent") and not w.contains("player")
				var q := await _any(nouns, n, foe)
				if q != "":
					lastp = q
					if q != Game.pid:
						Watch._fire("crime", Game.pid, {})
					_send(q, {"act": "life", "n": -n, "dmg": true})
			elif w.begins_with("target ") and w.contains("creature") or w.contains("planeswalker"):
				_hit(await _one(w, "¿A cuál? (%d de daño)" % n), n)
			else:
				for q in await _who(w):
					_send(q, {"act": "life", "n": -n, "dmg": true})
		"scry", "surveil":
			var n: int = await _amount(m[1])
			var had: Array = t.get_children()
			t.peek(n, k == "surveil")
			for c in t.get_children():
				if not had.has(c) and c is ColorRect:
					while is_instance_valid(c) and not c.is_queued_for_deletion():
						await get_tree().process_frame
		"prolif":
			Watch._fire("prolif", Game.pid, {})
			if not _twice and Extra.said().contains("if you would proliferate, proliferate twice instead"):
				_twice = true
				await _do("prolif", m)
				_twice = false
			var l: Array = Game.me.zones.bf.filter(func(c): return c.get("c", {}).keys().any(func(x): return x != "-1/-1"))
			if l.is_empty():
				t.show_toast("No tienes contadores que proliferar")
				return
			Game.edit(l.map(func(c): return c.u), func(c):
				for x in c.c.keys():
					if x != "-1/-1":
						c.c[x] = int(c.c[x]) + 1, "prolifera: %s.")
			Game.act("counter", l.size())
		"clue":
			await _token("clue", 1)
		"token":
			var n: int = await _amount(m[1], m[4] if m.size() > 4 else "") if m.size() < 6 or m[5] == "" else await _worth(m[5], "¿Cuántas? %s" % m[5])
			n *= mult
			mult = 1
			n = _more_of("token", n)
			if n > 0:
				await _token(m[2] + (" with " + m[3] if m.size() > 3 and m[3] != "" else ""), n)
		"copy":
			_was = Game.me.zones.bf.map(func(c): return c.u)
			var n: int = maxi(1, int(Watch.NUM.get(m[1], 1)) if m[1] != "" else 1)
			if m[2].begins_with("that card") or m[2].begins_with("the exiled card"):
				var g := await cards("¿De cuál haces la copia?", _pairs(Game.me.zones.gy.slice(-12) + Game.me.zones.ex.slice(-6)))
				if g.size() > 0:
					Game.copy_card(g[0][1], await _more_of("token", n))
			elif m[2] in ["~", "it"] and last.size() == 0 and born != "" and born != src.get("u", ""):
				var f := Game.find_any(born)
				if not f.is_empty():
					Game.copy_card(f[1], await _more_of("token", n))
			elif m[2] in ["~", "it"]:
				Game.copy_card(src, n)
			else:
				var l := await _one(m[2] if m[2].contains("target") else "permanent", "¿De cuál haces la copia?")
				if l.size() > 0:
					Game.copy_card(l[0][1], n)
		"count":
			var n: int = await _amount(m[1], m[4] if m.size() > 4 else "", "¿Cuántos contadores?") if m.size() < 6 or m[5] == "" else await _worth(m[5], "¿Cuántos contadores? %s" % m[5])
			var kind: String = KINDS.get(m[2], m[2])
			var u := _mine(m[3], "")
			if u.is_empty() and not m[3] in ["~", "it"]:
				var l := await _one(m[3].trim_prefix("a "), "¿A cuál?", _many(m[3]))
				for x in l:
					if x[0] == Game.pid:
						u.append(x[1].u)
					else:
						_send(x[0], {"act": "count", "u": [x[1].u], "kind": kind, "n": n})
			if u.size() > 0 and n > 0:
				Game.counter(u, kind, _more_of(kind, n))
		"pump", "give":
			var kw: Array = Aura.KW.map(func(x): return x[0]).filter(func(x): return (m[4] if k == "pump" and m.size() > 4 else (m[2] if k == "give" else "")).contains(x))
			if kw.has("double strike"):
				kw.erase("first strike")
			var p := 0
			var q := 0
			if k == "pump":
				var x := 0
				if m[2].contains("x") or m[3].contains("x"):
					x = await _x()
				p = int(m[2]) if not m[2].contains("x") else (x if m[2].begins_with("+") else -x)
				q = int(m[3]) if not m[3].contains("x") else (x if m[3].begins_with("+") else -x)
			elif kw.is_empty():
				return
			var u := _mine(m[1], "")
			if u.is_empty() and not m[1] in ["~", "it"]:
				var l := await _one(m[1] if m[1].contains("target") else "creature you control", "¿A cuál?")
				if l.size() > 0:
					if l[0][0] == Game.pid:
						u = [l[0][1].u]
					elif q < 0:
						_hit(l, -q)
			if u.size() > 0:
				Game.grant(u, p, q, kw, false)
		"zap":
			await _zap(m)
		"back":
			# "elige una carta de tu cementerio... devuélvela": es esa, no esta
			var pick: Array = last.filter(func(x): return x[0] == Game.pid and not Game.find(x[1].u).is_empty() and Game.find(x[1].u)[0] in ["gy", "ex"])
			if m[1] == "it" and pick.size() > 0:
				_put(pick.map(func(x): return x[1].u), "battlefield" if m[2] == "the battlefield" else "hand")
			elif not Game.find(src.get("u", "")).is_empty():
				Game.move([src.u], "bf" if m[2] == "the battlefield" else "hand", ({"put": true, "with": {"f": 1}} if cur.contains("battlefield transformed") else {"put": true}) if m[2] == "the battlefield" else {})
		"wipe":
			for q in Game.players():
				_send(q, {"act": "wipe", "to_ex": m[1] == "exile"})
		"untap":
			var u: Array = (_it() if m[1] == "it" else _me()) if m[1] in ["~", "it"] else Game.me.zones.bf.filter(func(c): return Watch._types(c).contains("Land") if m[1].contains("land") else Game.is_creature(c)).map(func(c): return c.u)
			Game.edit(u, func(c): c.t = false, "endereza %s.")
			Game.act("tap", u.size())
		"tapme":
			Game.edit(_me(), func(c): c.t = true, "gira %s.")
			Game.act("tap")
		"search":
			Game.seek = cur
			Game.seek_at = Game.now()
			t.browse(Game.pid, "lib", 0, Combat.rx("\\b(land|forest|plains|island|swamp|mountain)").search(m[1]) != null)
			while t.browser.has("root") and is_instance_valid(t.browser.root) and not t.browser.root.is_queued_for_deletion():
				Game.seek_at = Game.now()
				await get_tree().process_frame
			Game.seek = ""
		"sac":
			var pre := m[1].strip_edges()
			if m[2] in ["~", "it"]:
				Game.move(_it() if m[2] == "it" else _me(), "gy", {"sac": true})
				return
			for q in await _who(pre):
				if q != Game.pid:
					var what := (m[3] if m.size() > 3 and m[3] != "" else " creature").strip_edges()
					if what == "creature" and m[2] in ["a", "an", "one"]:
						_send(q, {"act": "sac", "n": 1})
					else:
						_send(q, {"act": "eff", "eff": "sacrifice %s %s" % [str(await _x()) if m[2] == "x" else m[2], what]})
					continue
				var l: Array = _table((m[3] if m.size() > 3 and m[3] != "" else "creature").strip_edges().trim_suffix("s") + " you control").filter(func(x): return m[2] != "another" or x[1].u != src.get("u", ""))
				var got := await cards("¿Qué sacrificas?", l, 99 if m[2].begins_with("any") else (await _x() if m[2] == "x" else (int(m[2]) if m[2].is_valid_int() else int(Watch.NUM.get(m[2], 1)))))
				tally = got.size()
				if got.size() > 0:
					Game.move(got.map(func(x): return x[1].u), "gy", {"sac": true})
		"top":
			Game.top_to(1 if m[1] == "card" else await _amount(m[2]), "ex")
		"monarch":
			Game.set_me({"monarch": true})
			Game.act("stat")
			Game.say("es el monarca.")
		"energy":
			for i in m[1].count("{e}"):
				Game.stat("energy", 1)
		"stop":
			var l: Array = Game.stack_all().filter(func(e): return e.u != src.get("u", "")).map(func(e): return [e.p, e])
			var kind := (m[1] if m.size() > 1 else "").strip_edges()
			if kind != "":
				l = l.filter(func(x): return x[1].get("kind", "") != "" or _spell_fits(x[1], kind))
			l.reverse()
			Game.set_hold(true)
			var got := await cards("¿Qué contrarrestas?", l)
			Game.set_hold(false)
			if got.size() > 0 and str(got[0][1].get("kind", "")) == "" and Rules.sure(Game, got[0][0], got[0][1]):
				Game.say("intenta contrarrestar %s, pero no se puede." % Game.tag(got[0][1]))
				t.show_toast("Ese hechizo no se puede contrarrestar")
			elif got.size() > 0:
				Game.say("contrarresta %s." % Game.tag(got[0][1]))
				if got[0][0] == Game.pid:
					Game.obey({"act": "counter", "id": got[0][1].id})
				else:
					_send(got[0][0], {"act": "counter", "id": got[0][1].id, "n": 1})
		"flip":
			if _me().size() > 0:
				t._transform(_me())

## Doubling Season, Parallel Lives, Hardened Scales... Solo para lo que hace el programa.
func _more_of(kind: String, n: int) -> int:
	if n <= 0:
		return n
	for c in Game.me.zones.bf:
		var x := Combat.text(c)
		if kind == "token":
			for l in x.split("\n"):
				if Combat.rx("creature tokens would be created under your control, three times that many").search(l):
					n *= 3
				elif Combat.rx("(?:would create|would be created)[^.]*tokens?|tokens? would be created").search(l) and not l.contains("opponent"):
					if l.contains("twice that many"):
						n *= 2
					elif l.contains("three times that many"):
						n *= 3
		else:
			if Combat.rx("counters? would be (?:put|placed) on [^.]*, (?:twice that many|it puts twice)|would put one or more [^.]*counters? on [^.]*, (?:it|you|they) puts? twice that many").search(x) and (kind == "+1/+1" or not Combat.rx("more \\+1/\\+1 counters would").search(x)):
				n *= 2
			elif kind == "+1/+1" and Combat.rx("\\+1/\\+1 counters would be put on [^.]*, that many plus one").search(x):
				n += 1
	return n

func _put(ids: Array, where: String) -> void:
	if ids.is_empty():
		return
	if where.contains("hand"):
		Game.move(ids, "hand")
	elif where.contains("battlefield"):
		Game.move(ids, "bf", {"put": true, "tapped": true} if where.contains("tapped") else {"put": true})
	elif where.contains("graveyard"):
		Game.move(ids, "gy")
	elif where.contains("bottom"):
		Game.move(ids, "lib", {"bottom": true})
	else:
		ids.reverse()
		Game.move(ids, "lib")

func _pairs(l: Array) -> Array:
	return l.map(func(c): return [Game.pid, c])

## Los efectos añadidos después, uno por frase que se repite en muchas cartas.
func _more(k: String, m: PackedStringArray) -> bool:
	if k.begins_with("d_"):
		return await Deeds.run(self, k, m)
	if await _rule(k, m):
		return true
	match k:
		"fetch":
			var most := 99 if m[1].contains("any number") else maxi(1, int(Watch.NUM.get(m[1].replace("up to ", "").strip_edges(), 1)))
			if m[1].contains("x"):
				most = await _x()
			var where := m[4] if m.size() > 4 else ""
			if where == "" and not m[0].contains("on top"):
				return false
			var n := {}
			var l: Array = Extra.hunt().filter(func(c):
				if not More.fits(c, m[2], m[3]):
					return false
				n[c.n] = int(n.get(c.n, 0)) + 1
				return n[c.n] <= most)
			l.sort_custom(func(a, b): return str(a.n) < str(b.n))
			Game.say("busca en su biblioteca.")
			var got: Array = (await cards("¿Qué buscas? %s" % (m[2] + m[3]).strip_edges(), _pairs(l), most)).map(func(x): return x[1])
			var ids: Array = got.map(func(c): return c.u)
			if m[0].contains("reveal") and got.size() > 0:
				Game.say("encuentra %s." % ", ".join(got.map(func(c): return Game.tag(c))))
			if m[0].contains("on top"):
				Game.shuffle_library()
				_put(ids, "top")
			elif where.contains("one onto"):
				if ids.size() == 2:
					var a: Array = await cards("¿Cuál va a la mesa?", _pairs(got))
					var u: String = a[0][1].u if a.size() > 0 else ids[0]
					_put([u], "battlefield tapped")
					_put(ids.filter(func(x): return x != u), "hand")
				else:
					_put(ids, "battlefield tapped")
				Game.shuffle_library()
			else:
				_put(ids, where)
				Game.shuffle_library()
			did = ids.size() > 0
		"dig":
			var n: int = await _amount(m[1])
			var top: Array = Game.me.zones.lib.slice(0, n)
			var noun := m[2] + m[4] + m[5]
			var ok: Array = top.filter(func(c): return More.fits(c, noun, ""))
			var most := maxi(1, int(Watch.NUM.get(m[3].replace("up to ", "").strip_edges(), 1)))
			if (m[0]).contains("any number") or m[3].begins_with("all"):
				most = n
			if m[0].begins_with("reveal"):
				Game.reveal(top, "las %d de arriba" % top.size())
			var got: Array = (await cards("¿Con cuál te quedas? (%d)" % most, _pairs(ok), most)).map(func(x): return x[1].u)
			_put(got, m[6])
			var left: Array = top.map(func(c): return c.u).filter(func(u): return not got.has(u))
			if m[7] != "":
				if m[7].contains("random"):
					left.shuffle()
				_put(left, m[7])
		"topif":
			if Game.me.zones.lib.size() > 0:
				var c: Dictionary = Game.me.zones.lib[0]
				if More.fits(c, m[1], m[2]):
					Game.reveal([c], "la de arriba")
					_put([c.u], m[3])
				else:
					if m[0].begins_with("reveal"):
						Game.reveal([c], "la de arriba")
					else:
						t.show_toast("La de arriba no es lo que pide")
					if m[4] != "":
						_put([c.u], m[4])
		"extop":
			var n: int = 1 if m[1] != "" else await _amount(m[2])
			var who: String = {"each player's": "each player", "each opponent's": "each opponent", "that player's": "that player", "defending player's": "that player"}.get(m[3], "target opponent")
			for q in await _who(who):
				_send(q, {"act": "extop", "n": n})
		"half":
			for q in await _who(m[1]):
				var v := int(Game.state(q).get("life", 40))
				_send(q, {"act": "life", "n": -(v / 2 if m[0].contains("rounded down") else ceili(v / 2.0))})
		"regrow":
			var most := 99 if m[1] in ["all", "any number of"] else maxi(1, int(Watch.NUM.get(m[1].replace("up to ", ""), 1)))
			var l: Array = Game.me.zones.gy.filter(func(c): return More.fits(c, m[2], ""))
			var got: Array = l if m[1] == "all" else (await cards("¿Cuál vuelve del cementerio?", _pairs(l), most)).map(func(x): return x[1])
			_put(got.map(func(c): return c.u), m[3])
		"cascade":
			var mv := int(Cards.db.get(str(src.get("s", "")), {}).get("cmc", 0))
			t.dig("Cascada %d" % mv, func(k): return not t._land(k) and int(k.get("cmc", 0)) < mv)
		"explore":
			var u := _mine(m[1], "")
			if m[1].contains("target"):
				u = (await _one(m[1], "¿A cuál?")).map(func(x): return x[1].u)
			for one in u:
				if Game.me.zones.lib.is_empty():
					break
				var c: Dictionary = Game.me.zones.lib[0]
				Game.reveal([c], "la de arriba")
				if Cards.is_type(c.s, "Land"):
					_put([c.u], "hand")
				else:
					Game.counter([one], "+1/+1", _more_of("+1/+1", 1))
					if await _pick_one("Explorar: %s" % Cards.display_name(c.s, c.n), [Lang.x("Al cementerio")], true, "Dejarla arriba") != "":
						_put([c.u], "graveyard")
		"damageto":
			var n := await _worth(m[2], "¿Cuánto daño? %s" % m[2])
			if n > 0:
				await _do("damage", PackedStringArray([m[0], str(n), m[1]]))
		"discardx":
			var n := await _worth(m[1], "¿Cuántas cartas? %s" % m[1])
			if n > 0:
				await _do("discard", PackedStringArray([m[0], "", str(n), ""]))
		"fastenit":
			var a := await cards("¿Qué anexas?", _table(m[1] + " you control"))
			if a.size() > 0:
				var to: Array = [[Game.pid, src]] if m[2] in ["~", "it"] else await cards("¿A quién?", _table("creature you control"))
				if to.size() > 0:
					Game.attach([a[0][1].u], to[0][1].u)
		"lastto":
			var ids: Array = last.filter(func(x): return x[0] == Game.pid and not Game.find(x[1].u).is_empty()).map(func(x): return x[1].u)
			if ids.is_empty() and Game.me.zones.ex.size() > 0 and m[0].contains("that card"):
				ids = [Game.me.zones.ex[-1].u]
			for x in last:
				if x[0] != Game.pid and m[2].contains("battlefield"):
					_send(x[0], {"act": "takegy", "u": [x[1].u], "who": Game.pid})
			if ids.is_empty() and last.is_empty() and m[1] == "it" and _me().size() > 0:
				ids = _me()
			_put(ids, m[2])
		"foreach":
			mult = maxi(1, (await _who("each opponent")).size())
		"until":
			var seen: Array = []
			var hit := ""
			for c in Game.me.zones.lib:
				seen.append(c)
				if More.fits(c, m[1], m[2]):
					hit = c.u
					break
			Game.reveal(seen, "%d cartas" % seen.size())
			if hit != "" and m[3].begins_with("without"):
				var hc: Dictionary = Game.find(hit)[2]
				if await _pick_one("¿Lanzas %s sin pagarla?" % Cards.display_name(hc.s, hc.n), [Lang.x("Lanzarla")], true, "No lanzarla") != "":
					if spell(hc) != "":
						_put([hit], "graveyard")
						var keep := [src, cur, xtext]
						await run(hc, spell(hc))
						src = keep[0]
						cur = keep[1]
						xtext = keep[2]
					else:
						_put([hit], "battlefield")
				else:
					hit = ""
			elif hit != "":
				_put([hit], m[3])
			var left: Array = seen.map(func(c): return c.u).filter(func(u): return u != hit)
			left.shuffle()
			_put(left, m[4])
		"topcard":
			if Game.me.zones.lib.size() > 0:
				var c: Dictionary = Game.me.zones.lib[0]
				Game.reveal([c], "la de arriba")
				_put([c.u], m[1])
				Game.say("se lleva %s." % Game.tag(c))
		"blink":
			var l: Array = [[Game.pid, src]] if m[1] in ["~", "it"] else await _one(m[1], "¿Cuál sale y vuelve?", 2 if m[1].contains("two") else 1)
			for x in l:
				if m.size() > 3 and m[3] != "":
					_send(x[0], {"act": "ex", "u": [x[1].u]})
					t.show_toast("Vuelve al empezar el próximo paso final")
				else:
					_send(x[0], {"act": "blink", "u": [x[1].u], "tap": m[2] != "", "flip": cur.contains("battlefield transformed") or cur.contains("battlefield tapped and transformed")})
		"mana":
			var got := Purse.made(m[0].replace("adds ", "add "))
			if got.is_empty():
				got = [Purse.ANY]
			if m[0].contains(" x mana") or m[0].contains("amount") or m[0].contains("that much"):
				var one = got[0]
				got = []
				for i in (await _x("¿Cuánto maná?")):
					got.append(one)
			Game.mark()
			Purse.earn(got)
			Game._commit()
			Game.act("mana")
		"note":
			Game.say("%s: %s" % [Game.tag(src), m[0]])
		"goad":
			var l: Array = _table("creature you don't control") if m[1].begins_with("each") or m[1].begins_with("all") else await _one(m[1] if m[1].contains("target") else "creature you don't control", "¿A cuál provocas?")
			for x in l:
				Game.highlight(x[1].u)
			if l.size() > 0:
				Game.say("provoca a %s: tiene que atacar, y a otro si puede." % ", ".join(l.map(func(x): return Game.tag(x[1]))))
		"exp":
			Game.stat("exp", await _amount(m[1]))
		"fasten":
			var to := await cards("¿A quién?", _table("creature you control"))
			if to.size() > 0 and _me().size() > 0:
				Game.attach(_me(), to[0][1].u)
		"wheel":
			var n := 0
			if m[2] != "":
				n = Game.players().map(func(p): return Game.me.zones.hand.size() if p == Game.pid else int(Game.state(p).get("n_hand", 0))).max()
			elif m[3] != "":
				n = int(m[3]) if m[3].is_valid_int() else int(Watch.NUM.get(m[3], 0))
				if n == 0:
					n = await number("¿Cuántas roba cada uno?", Game.me.zones.hand.size())
			for q in await _who(m[1]):
				if q == Game.pid:
					if Game.me.zones.hand.size() > 0:
						Game.move(Game.me.zones.hand.map(func(c): return c.u), "gy")
				else:
					_send(q, {"act": "discard", "n": 99})
				if n > 0:
					_send(q, {"act": "draw", "n": n})
		"reshuffle":
			var ids: Array = Game.me.zones.hand.map(func(c): return c.u) if m[1].contains("hand") else []
			if m[1].contains("graveyard"):
				ids += Game.me.zones.gy.map(func(c): return c.u)
			if ids.size() > 0:
				Game.move(ids, "lib")
			Game.shuffle_library()
		"untapn":
			var n: int = await _amount(m[1])
			var got := await cards("¿Cuáles enderezas?", _table(m[2].trim_suffix("s") + " you control").filter(func(x): return x[1].t), n)
			if got.size() > 0:
				Game.edit(got.map(func(x): return x[1].u), func(c): c.t = false, "endereza %s.")
				Game.act("tap", got.size())
		"pumpq":
			var u := (_it() if m[1] == "it" else _me()) if m[1] in ["~", "it"] else (await _one(m[1], "¿A cuál?")).filter(func(x): return x[0] == Game.pid).map(func(x): return x[1].u)
			if u.size() > 0:
				Game.pump(u, int(m[2]), int(m[3]))
				Game.edit(u, func(c): c["gt"] = m[4].trim_suffix(",").capitalize().left(1) + m[4].trim_suffix(",").substr(1) + ".")
		"rolls":
			var sides: int = {"four": 4, "six": 6, "eight": 8, "ten": 10, "twelve": 12, "twenty": 20}.get(m[2], int(m[5]) if m.size() > 5 else 6)
			var n := 1
			if m[3] != "":
				n = 1 + await number("¿Cuántos dados de más?", 0)
			else:
				n = maxi(1, await _amount(m[1] if m[1] != "" else (m[4] if m.size() > 4 else "a")))
			Game.roll(sides, mini(n, 40))
		"upkeeps":
			var n: int = tally if m[0].contains("that many") and tally > 0 else await number("¿Cuántos mantenimientos extra?", maxi(1, Combat.pt(Game.find(src.u)[2] if not Game.find(src.get("u", "")).is_empty() else src).x))
			t.extra_upkeeps.call_deferred(n)
		"turn":
			if t._opponents().any(func(p): return Extra.said(p).contains("if an opponent would begin an extra turn, that player skips that turn instead")):
				Game.say("se salta el turno extra.")
				return true
			Game.me["xt"] = int(Game.me.get("xt", 0)) + 1
			Game._commit()
			Game.say("tendrá un turno extra después de este.")
		"phase":
			if m[1].contains("combat"):
				Game.me["xc"] = int(Game.me.get("xc", 0)) + 1
			Game.say("tiene %s adicional." % ("un combate" if m[1].contains("combat") else "una fase"))
			t.show_toast("Cuando toque, vuelve a pulsar esa fase")
			Game.act("step")
		"copyspell":
			var l: Array = Game.stack_all().filter(func(e): return e.kind == "" and spell(e) != "").map(func(e): return [e.p, e])
			for c in Game.me.zones.gy.slice(-6):
				if spell(c) != "" and not l.any(func(x): return x[1].u == c.u):
					l.append([Game.pid, c])
			var got: Array = l if l.size() == 1 else await cards("¿Qué hechizo copias?", l)
			if got.size() > 0:
				var keep := [src, cur, xtext]
				var c: Dictionary = got[0][1]
				Game.say("copia %s." % Game.tag(c))
				if not await run(c, spell(c)):
					t.show_toast("Haz tú el efecto de la copia")
				src = keep[0]
				cur = keep[1]
				xtext = keep[2]
		"raise":
			var l: Array = []
			for p in Game.players():
				for c in Game.state(p).get("zones", {}).get("gy", []):
					if More.fits(c, m[1], "") and not (m[0].contains("opponent") and p == Game.pid):
						l.append([p, c])
			var got := await cards("¿Cuál pones en tu mesa?", l)
			if got.size() > 0:
				if got[0][0] == Game.pid:
					Game.move([got[0][1].u], "bf", {"put": true})
				else:
					_send(got[0][0], {"act": "takegy", "u": [got[0][1].u], "who": Game.pid})
		"mass":
			var kw := More.kws(m[2] + " " + m[5])
			var p := 0
			var q := 0
			if m[3] != "":
				var x := await _x() if (m[3] + m[4]).contains("x") else 0
				p = (x if m[3].begins_with("+") else -x) if m[3].contains("x") else int(m[3])
				q = (x if m[4].begins_with("+") else -x) if m[4].contains("x") else int(m[4])
			var u: Array = _table(m[1].trim_prefix("each ").trim_prefix("all ")).filter(func(x): return x[0] == Game.pid and (not m[1].contains("other") or x[1].u != src.get("u", ""))).map(func(x): return x[1].u)
			if u.size() > 0 and (p != 0 or q != 0 or kw.size() > 0):
				Game.grant(u, p, q, kw, false)
		"shrink":
			var x := await _x() if (m[2] + m[3]).contains("x") else 0
			var q := -x if m[3].contains("x") else int(m[3])
			var p := -x if m[2].contains("x") else int(m[2])
			for y in _table("creature"):
				if m[1].contains("opponent") and y[0] == Game.pid or m[1].contains("other") and y[1].u == src.get("u", ""):
					continue
				if q < 0 and Combat.pt(y[1]).y <= -q:
					_send(y[0], {"act": "gy", "u": [y[1].u]})
				elif y[0] == Game.pid:
					Game.grant([y[1].u], p, q, [], false)
		"base":
			var p := await _x() if m[2] == "x" else int(m[2])
			var q := p if m[3] == "x" else int(m[3])
			var u := _mine(m[1], "")
			if m[1].contains("target"):
				u = (await _one(m[1], "¿A cuál?")).filter(func(x): return x[0] == Game.pid).map(func(x): return x[1].u)
			if u.size() > 0:
				Game.set_base(u, p, q, cur.contains("until end of turn"))
		"fight":
			var a: Array = [[Game.pid, src]] if m[1] in ["~", "it"] else await _one("creature you control", "¿Cuál lucha?")
			if a.is_empty() or a[0][1].is_empty():
				return true
			var b := await _one(m[3], "¿Contra cuál?")
			if b.size() > 0:
				_hit(b, Combat.pt(a[0][1]).x)
				if m[2].begins_with("fight"):
					_hit(a, Combat.pt(b[0][1]).x)
		"double":
			var u := _mine(m[1], "")
			if m[1].contains("target"):
				u = (await _one(m[1], "¿A cuál?")).filter(func(x): return x[0] == Game.pid).map(func(x): return x[1].u)
			if u.size() > 0:
				Game.double_counters(u, "+1/+1" if m[0].contains("+1/+1") else "")
		"doublep":
			var w := (m[1] + m[2]).trim_suffix("'s")
			var u := _mine(w, "")
			if w.contains("target"):
				u = (await _one(w, "¿A cuál?")).filter(func(x): return x[0] == Game.pid).map(func(x): return x[1].u)
			if u.size() > 0:
				Game.double_power(u, true, m[0].contains("toughness"))
		"self":
			if _me().size() > 0:
				if m[0].begins_with("shuffle"):
					Game.move(_me(), "lib")
					Game.shuffle_library()
				else:
					Game.move(_me(), "ex" if m[0].begins_with("exile") else "lib", {"bottom": m[0].contains("bottom")})
		"hastelast":
			var u: Array = fresh if fresh.size() > 0 else (last.filter(func(x): return x[0] == Game.pid).map(func(x): return x[1].u) if last.size() > 0 else _me())
			if u.size() > 0:
				Game.grant(u, 0, 0, More.kws(m[1]), not m[0].contains("until"))
		"theirs":
			for q in await _who("its controller"):
				if q == Game.pid:
					await _token(m[2], maxi(1, int(Watch.NUM.get(m[1], 1))))
				else:
					var pt := Combat.rx("(\\d+)/(\\d+)").search(m[2])
					var nm := Combat.rx("(\\d+/\\d+|\\b(?:white|blue|black|red|green|colorless|and|artifact|creature|tapped|legendary)\\b)").sub(m[2], "", true).strip_edges().capitalize()
					_send(q, {"act": "mktoken", "n": maxi(1, int(Watch.NUM.get(m[1], 1))), "x": {"n": nm, "type": "Token Creature " + nm if pt else "Token Artifact " + nm, "text": "", "p": pt.get_string(1) if pt else "", "t": pt.get_string(2) if pt else ""}})
		"back2":
			t.peek(await _amount(m[1]), false)
			var had: Array = t.get_children().filter(func(c): return c is ColorRect and not c.is_queued_for_deletion())
			if had.size() > 0:
				while is_instance_valid(had[-1]) and not had[-1].is_queued_for_deletion():
					await get_tree().process_frame
		"handlib":
			var n: int = await _amount(m[1])
			var got := await cards("¿Cuáles pones en la biblioteca? (%d)" % n, _pairs(Game.me.zones.hand), n)
			_put(got.map(func(x): return x[1].u), m[2])
		"coin":
			for i in maxi(1, await _amount(m[1])):
				Game.say("lanza una moneda: %s." % ["cara", "cruz"].pick_random())
		"grow":
			var n: int = await _amount(m[2])
			var u := _me()
			if m[1] in ["bolster", "support"]:
				u = (await cards("¿A cuál?", _table("creature you control"), n if m[1] == "support" else 1)).map(func(x): return x[1].u)
				n = 1 if m[1] == "support" else n
			if u.size() > 0 and n > 0:
				Game.counter(u, "+1/+1", n)
		"populate":
			var got := await cards("¿Qué ficha copias?", _table("creature you control").filter(func(x): return x[1].get("k", false)))
			if got.size() > 0:
				Game.copy_card(got[0][1])
		"that":
			var l: Array = last.map(func(x): return [x[0], x[1].u])
			if m[2].contains("enchanted") or m[2].contains("equipped"):
				l = [[Game.find_any(src.a)[0], src.a]] if src.has("a") and not Game.find_any(src.a).is_empty() else []
			for x in l:
				if m[1] in ["tap", "untap"]:
					var f := Game.find_any(x[1])
					if f.is_empty() or bool(f[1].get("t", false)) == (m[1] == "tap"):
						continue
				_send(x[0], {"act": {"destroy": "gy", "sacrifice": "gy", "exile": "ex", "return": "hand", "tap": "tap", "untap": "tap"}[m[1]], "u": [x[1]]})
		"uncount":
			var l: Array = [[Game.pid, src]] if m[3] in ["~", "it"] else await _one(m[3], "¿A cuál?")
			for x in l:
				var have: Dictionary = x[1].get("c", {})
				for kind in ([KINDS.get(m[2].strip_edges(), m[2].strip_edges())] if m[2] != "" else have.keys()):
					var n: int = int(have.get(kind, 0)) if m[1] == "all" else mini(int(have.get(kind, 0)), await _amount(m[1]))
					if n > 0:
						_send(x[0], {"act": "count", "u": [x[1].u], "kind": kind, "n": -n})
						if m[1] != "all":
							break
		"cmdhand":
			if Game.me.zones.cmd.size() > 0:
				Game.move([Game.me.zones.cmd[0].u], "hand")
		"split":
			var n: int = await _amount(m[1], "", "¿Cuánto daño?")
			while n > 0:
				var got := await cards("¿A cuál? (quedan %d de daño)" % n, _table("creature"))
				if got.is_empty():
					break
				var h := clampi(await number("¿Cuánto daño a esta?", n), 0, n)
				_hit(got, h)
				n -= maxi(1, h)
		"mark":
			if m[1].contains("graveyard"):
				var l: Array = []
				for p in Game.players():
					if m[1].contains("your graveyard") and p != Game.pid or m[1].contains("opponent") and p == Game.pid:
						continue
					for c in Game.state(p).get("zones", {}).get("gy", []):
						if More.fits(c, m[1].get_slice(" card", 0).replace("target ", ""), ""):
							l.append([p, c])
				await cards("¿Cuál?", l, _many(m[1]))
			else:
				await _one(m[1], "¿Cuál?", _many(m[1]))
			marked = last.duplicate()
		"later", "watcht":
			if fresh.size() > 0:
				Game.edit(fresh, func(c): c["note"] = Lang.x("Hasta el final"))
			t.show_toast("Al empezar el próximo paso final: %s" % m[0])
		"all":
			await _all(m)
		"play":
			t.show_toast("Puedes jugarla: clic derecho sobre ella, Jugar o Lanzar")
		_:
			return false
	return true

func _all(m: PackedStringArray) -> void:
	var verb := m[1]
	var noun := m[2]
	if noun.contains("graveyard"):
		var bare := noun.get_slice(" card", 0)
		var u: Array = Game.me.zones.gy.filter(func(c): return More.fits(c, bare, "")).map(func(c): return c.u)
		if verb == "return" and m[0].contains("battlefield"):
			_put(u, "battlefield")
		elif verb == "return":
			_put(u, "hand")
		elif verb == "exile":
			for p in Game.players():
				var o: Array = Game.state(p).get("zones", {}).get("gy", []).map(func(c): return c.u)
				if o.size() > 0:
					_send(p, {"act": "exgy", "u": o})
		return
	var by := {}
	for x in _table(noun.replace("other ", "").trim_suffix("s")):
		if noun.contains("other ") and x[1].u == src.get("u", ""):
			continue
		if verb == "tap" and x[1].t or verb == "untap" and not x[1].t or verb == "destroy" and Combat.has(x[1], "indestructible"):
			continue
		if not by.has(x[0]):
			by[x[0]] = []
		by[x[0]].append(x[1].u)
	for p in by:
		_send(p, {"act": {"destroy": "gy", "exile": "ex", "return": "hand", "tap": "tap", "untap": "tap"}[verb], "u": by[p]})

func _hit(l: Array, n: int) -> void:
	_drain(n * l.size())
	for x in l:
		if Watch._types(x[1]).contains("Planeswalker") and not Game.is_creature(x[1]):
			_send(x[0], {"act": "hurt", "u": [x[1].u], "n": n})
			Game.say("hace %d de daño a %s." % [n, Game.tag(x[1])])
			continue
		if n > 0:
			_send(x[0], {"act": "hurt", "u": [x[1].u], "n": n})
		if Combat.pt(x[1]).y <= n and not Combat.has(x[1], "indestructible"):
			_send(x[0], {"act": "gy", "u": [x[1].u]})
		else:
			Game.say("hace %d de daño a %s." % [n, Game.tag(x[1])])

## "Any target", "target player or planeswalker"...: un jugador, o una carta de las que valgan.
func _any(nouns: Array, n: int, foe := false) -> String:
	var k := _again("a")
	if batch > 1 and memo.has(k) and memo[k] != "@":
		return memo[k]
	var l: Array = []
	for w in nouns:
		for x in _table(w):
			if not l.any(func(y): return y[1].u == x[1].u) and (Game.me.mode == "manual" or not Extra.shielded(x, src)):
				l.append(x)
	var v := UI.dialog(t, "¿A quién? (%d de daño)" % n, 520, false)
	var st := {"done": false, "v": ""}
	_why(v)
	var who: Array = Game.players().filter(func(x): return x != Game.pid and not Game.state(x).get("dead", false))
	if not foe:
		who.append(Game.pid)
	for p in who:
		v.add_child(UI.button(Lang.x("A ti") if p == Game.pid else Game.pname(p), func():
			st.v = p
			st.done = true
			UI.close(v)))
	if l.size() > 0:
		var cr: bool = nouns.has("creature")
		var pw: bool = l.any(func(x): return Watch._types(x[1]).contains("Planeswalker"))
		v.add_child(UI.button("A una criatura o planeswalker..." if cr and pw else ("A una criatura..." if cr else "A un planeswalker..."), func():
			st.v = "@"
			st.done = true
			UI.close(v)))
	_all_box(v)
	v.add_child(UI.button("A nadie", func():
		st.done = true
		UI.close(v)))
	var r: String = await _wait(v, st)
	memo[k] = r
	if r == "@":
		var o: Array = []
		for x in await cards("¿A cuál? (%d de daño)" % n, l):
			if x[0] != Game.pid:
				Watch._fire("crime", Game.pid, {})
				if Game.me.mode != "manual" and not await _ward(x):
					continue
			o.append(x)
		_hit(o, n)
		return ""
	return r

## "noncreature", "instant or sorcery", "blue"...
func _spell_fits(c: Dictionary, w: String) -> bool:
	var ty := str(Cards.db.get(str(c.get("s", "")), {}).get("type", "")).to_lower()
	return Purse._covers(w + " ", c, ty, {}) if not w.contains("triggered") and not w.contains("activated") else true

func _many(w: String) -> int:
	if w.contains("any number") or w.contains("up to x"):
		return 99
	for k in [["four", 4], ["three", 3], ["two", 2]]:
		if w.contains(k[0] + " ") and w.find(k[0]) < w.find("target"):
			return k[1]
	return 1

func _zap(m: PackedStringArray) -> void:
	var verb := m[1]
	var noun := m[2]
	var most := _many(noun)
	var yard: bool = m[0].contains("from your graveyard") or noun.contains("graveyard")
	if yard:
		var bare := noun.replace("target ", "").replace(" card", "")
		var types: Array = Watch.TYPES.filter(func(x): return bare.contains(x) and not bare.contains("non" + x))
		# "de un cementerio", "del cementerio de un rival": vale el de los demás
		var full := noun + " " + m[0]
		var any: bool = Combat.rx("from (?:a|any|all|each|target player's|target opponent's|an opponent's|defending player's) (?:single )?graveyard").search(full) != null
		var foes: bool = any and full.contains("opponent's graveyard")
		var where: Array = Game.players().filter(func(p): return not foes or p != Game.pid) if any else [Game.pid]
		bare = Combat.rx("\\bcards?\\b").sub(bare, "", true).replace("another ", "").replace("other ", "").get_slice(" from ", 0)
		bare = Combat.rx("^(?:up to (?:one|two|three|four|x)|any number of|two|three|one|an?) ").sub(bare.strip_edges(), "").strip_edges()
		var pw := Combat.rx("(power|toughness) (\\d+) or (less|greater)").search(bare)
		var l: Array = []
		var loose: Array = []
		for p in where:
			for c in Game.state(p).get("zones", {}).get("gy", []):
				if types.is_empty() or types.any(func(x): return str(Cards.db.get(c.s, {}).get("type", "")).to_lower().contains(x)):
					loose.append([p, c])
					if not More.fits(c, bare, ""):
						continue
					if pw:
						var v := Combat.num(Cards.face(c.s, 0).get("p" if pw.get_string(1) == "power" else "t", "0"))
						if v > int(pw.get_string(2)) if pw.get_string(3) == "less" else v < int(pw.get_string(2)):
							continue
					l.append([p, c])
		# solo si no se entiende lo que pide se enseñan todas
		if l.is_empty() and Combat.rx(" with | that | of | named ").search(bare) and not bare.contains("mana value") and pw == null:
			l = loose
		var got := await cards("¿Cuál vuelve del cementerio?" if verb == "return" else "¿Cuál?", l, most)
		missed = got.is_empty()
		last = got
		for x in got.filter(func(x): return x[0] != Game.pid):
			if verb == "exile":
				_send(x[0], {"act": "exgy", "u": [x[1].u]})
			elif m[0].contains("battlefield"):
				_send(x[0], {"act": "takegy", "u": [x[1].u], "who": Game.pid})
		got = got.filter(func(x): return x[0] == Game.pid)
		if got.size() > 0:
			var ids: Array = got.map(func(x): return x[1].u)
			if verb == "exile":
				Game.move(ids, "ex")
			elif m[0].contains("battlefield"):
				Game.move(ids, "bf", {"put": true})
			else:
				Game.move(ids, "hand")
		return
	var what: String = {"destroy": "¿Cuál destruyes?", "exile": "¿Cuál exilias?", "gain control of": "¿Cuál controlas?", "return": "¿Cuál vuelve a la mano?", "tap": "¿Cuál giras?", "untap": "¿Cuál enderezas?"}[verb]
	for x in await _one(noun, what, most):
		var act: String = {"destroy": "gy", "exile": "ex", "gain control of": "take", "return": "hand", "tap": "tap", "untap": "tap"}[verb]
		if act == "tap" and bool(x[1].t) == (verb == "tap"):
			continue
		if act == "take":
			if x[0] != Game.pid:
				_send(x[0], {"act": "take", "u": [x[1].u], "who": Game.pid})
		else:
			_send(x[0], {"act": act, "u": [x[1].u]})

var quoted := ""
var _was: Array = []
## Las copias que entran atacando.
func _copied(tx: String) -> void:
	fresh = Game.me.zones.bf.filter(func(c): return c.get("k", false) and not _was.has(c.u)).map(func(c): return c.u)
	if not tx.contains("tapped and attacking token") or fresh.is_empty():
		return
	var at := str(Game.find(str(src.get("u", "")))[2].get("atk", "")) if not Game.find(str(src.get("u", ""))).is_empty() else ""
	Game.edit(Game.me.zones.bf.filter(func(c): return c.get("k", false) and not _was.has(c.u)).map(func(c): return c.u), func(c):
		c.t = true
		if at != "":
			c["atk"] = at)

var say := ""
var doing: Array = []
var _plus := false
var _twice := false
func _token(what: String, n: int) -> void:
	if not _plus:
		var kinds := ["treasure", "food", "clue"]
		var said := Extra.said()
		if said.contains("would create a clue, food, or treasure token, instead create one of each") and kinds.any(func(k): return what.contains(k)):
			_plus = true
			var all: Array = []
			for k in kinds:
				await _token(k, n)
				all.append_array(fresh)
			fresh = all
			_plus = false
			return
		var ad := Combat.rx("those tokens plus (an additional|that many) ([^.]*?) tokens? are created instead").search(said)
		if ad:
			_plus = true
			await _token(what, n)
			var had: Array = fresh.duplicate()
			await _token(ad.get_string(2), n if ad.get_string(1) == "that many" else 1)
			fresh = had + fresh
			_plus = false
			return
	var tapped := what.contains("tapped")
	var had: Array = Game.me.zones.bf.map(func(c): return c.u)
	var done := false
	for tk in Cards.db.get(src.get("s", ""), {}).get("tk", []):
		if what.contains(str(tk.n).to_lower()) or (what.contains("creature") and str(tk.type).contains("Creature") and Cards.db.get(src.s, {}).get("tk", []).size() == 1):
			await Game.add_token(tk.id, tk.n, n)
			done = true
			break
	if not done:
		var m := Combat.rx("(\\d+|x)/(\\d+|x)").search(what)
		var x := {"n": "Ficha", "type": "Token Artifact", "text": "", "p": "", "t": ""}
		for k in [["treasure", "Tesoro", "Treasure"], ["clue", "Pista", "Clue"], ["food", "Comida", "Food"], ["blood", "Sangre", "Blood"], ["map", "Mapa", "Map"], ["powerstone", "Piedra de poder", "Powerstone"]]:
			if what.contains(k[0]):
				x.n = k[1]
				x.type = "Token Artifact " + k[2]
		if m:
			var v := [m.get_string(1), m.get_string(2)]
			if v.has("x"):
				var q := str(await _x())
				v = v.map(func(y): return q if y == "x" else y)
			var nm: String = Combat.rx("(\\d+/\\d+|x/x|\\b(white|blue|black|red|green|colorless|and|artifact|creature|tapped|legendary|attacking)\\b)").sub(what, "", true).strip_edges().capitalize()
			nm = nm.get_slice(" With ", 0)
			x = {"n": nm if nm != "" else "Ficha", "type": "Token Creature " + nm, "text": what.get_slice(" with ", 1).capitalize() if what.contains(" with ") else "", "p": v[0], "t": v[1]}
		if quoted != "":
			x.text = (x.text + "\n" + quoted.left(1).to_upper() + quoted.substr(1)).strip_edges()
		await Game.add_token("", x.n, n, x)
	fresh = Game.me.zones.bf.filter(func(c): return not had.has(c.u)).map(func(c): return c.u)
	if tapped and fresh.size() > 0:
		Game.edit(fresh, func(c): c.t = true)


# ---------------------------------------------------------------- reglas de más

func _rule(k: String, m: PackedStringArray) -> bool:
	match k:
		"dly":
			_wait_for(delays[int(m[1])])
		"spec":
			await _spec(m[1])
		"addty":
			var tgt: Array = []
			if m[1].contains("target"):
				tgt = await _one(m[1], "¿Cuál?")
				last = tgt
			elif m[1] == "~":
				tgt = _me().map(func(u): return [Game.pid, Game.find(u)[2]])
			else:
				tgt = last
			for x in tgt:
				_send(x[0], {"act": "aty", "u": [x[1].u], "ty": m[2].capitalize(), "perm": m[3] == "" and not cur.contains("until end of turn")})
		"ignite":
			var who := await _one("target creature you control", "¿Cuál hace el daño?")
			var pw := maxi(0, Combat.pt(who[0][1]).x) if who.size() > 0 else 0
			for p in Game.players() if pw > 0 else []:
				_send(p, {"act": "burnall", "n": pw, "but": who[0][1].u})
				if m[1] != "" and p != Game.pid:
					_send(p, {"act": "life", "n": -pw, "dmg": true})
		"earthb":
			var l := await cards("¿Qué tierra?", Game.me.zones.bf.filter(func(c): return Watch._types(c).contains("Land")).map(func(c): return [Game.pid, c]))
			if l.size() > 0:
				var n := await _amount(m[1])
				Game.edit([l[0][1].u], func(c):
					c["bp"] = [0, 0]
					c["gt"] = "When this land dies, return it to the battlefield tapped under your control.")
				Game.counter([l[0][1].u], "+1/+1", n)
				Game.grant([l[0][1].u], 0, 0, ["haste"], false)
		"millx":
			var n := await _worth(m[2], "¿Cuántas cartas? %s" % m[2])
			for q in await _who(m[1]):
				_send(q, {"act": "mill", "n": n})
		"other":
			var to: Array = []
			match m[1]:
				"you and target opponent each", "you and that player each":
					to = [Game.pid] + await _who("target opponent" if m[1].contains("target") else "that player")
				"two target players each":
					for i in 2:
						var p := await player("¿A quién?", false)
						if p != "" and not to.has(p):
							to.append(p)
				"its owner":
					to = await _who("its controller")
				"an opponent":
					to = await _who("target opponent")
				_:
					to = await _who(m[1])
			for p in to:
				if p == Game.pid:
					var keep := [cur, xtext, xval, did]
					await run(src, m[2])
					cur = keep[0]
					xtext = keep[1]
					xval = keep[2]
					did = keep[3]
				else:
					_send(p, {"act": "eff", "eff": m[2]})
		"phaseout":
			if m[1].contains("you control") and not m[1].contains("target"):
				var l: Array = Game.me.zones.bf if m[1].contains("permanent") else Game.me.zones.bf.filter(Game.is_creature)
				Game.phase_out(l.map(func(c): return c.u))
			elif m[1] in ["~", "it"]:
				Game.phase_out(_me())
			else:
				for x in (last if m[1].begins_with("that") else await _one(m[1], "¿Qué sale de fase?", _many(m[1]))):
					_send(x[0], {"act": "phase", "u": [x[1].u]})
		"evade":
			var u: Array = (_it() if m[1] == "it" else _me()) if m[1] in ["~", "it"] else []
			if m[1].begins_with("creatures you control"):
				u = Game.me.zones.bf.filter(Game.is_creature).map(func(c): return c.u)
			elif m[1] in ["equipped creature", "enchanted creature"] and src.has("a"):
				u = [src.a]
			elif u.is_empty() and m[1] not in ["~", "it"]:
				var l: Array = last if m[1].begins_with("that") or m[1].begins_with("those") else await _one(m[1], "¿A cuál?", _many(m[1]))
				for x in l:
					if x[0] != Game.pid:
						_send(x[0], {"act": "flag", "f": "ub", "u": [x[1].u]})
					else:
						u.append(x[1].u)
			var key := Game._turn_key()
			Game.edit(u, func(c): c["ub"] = key, "este turno nadie puede bloquear a %s.")
		"noblock":
			var l: Array = last if m[1].begins_with("that") else (_table("creature you don't control") if m[1].begins_with("creatures") else await _one(m[1], "¿Cuál no puede bloquear?", _many(m[1])))
			for x in l:
				_send(x[0], {"act": "flag", "f": "nb", "u": [x[1].u]})
		"ban":
			var who: Array = t._opponents() if m[1].contains("opponent") and not m[1].contains("target") else await _who(m[1])
			Game.set_me({"ban": [Game._turn_key(), m[2].strip_edges(), who]})
			Game.say("%s: %s no puede lanzar hechizos%s este turno." % [Game.tag(src), ", ".join(who.map(Game.pname)), "" if m[2] == "" else " (%s)" % m[2].strip_edges()])
		"sure":
			Game.set_me({"sure": Game._turn_key()})
			Game.say("%s: este turno no se le puede contrarrestar nada." % Game.tag(src))
		"flashy":
			Purse._heard(m[0])
			Game.say("%s: este turno puede lanzar en cualquier momento." % Game.tag(src))
		"nomax":
			Game.set_me({"nomax": true})
		"poison":
			var n: int = maxi(1, await _amount(m[2]))
			for p in await _who(m[1]):
				_send(p, {"act": "poison", "n": n})
		"peekhand":
			for p in await _who(m[1]):
				_send(p, {"act": "show", "who": Game.pid})
		"emblem":
			var tx := m[1].replace("“", "\"").replace("”", "\"")
			Game.add_token("", "Emblema", 1, {"n": "Emblema", "type": "Emblem", "text": "\n".join(Combat.rx("\"([^\"]+)\"").search_all(tx).map(func(q): return q.get_string(1))), "pt": ""})
		"ring":
			await _ring()
		"handover":
			var p: Array = await _who("target opponent" if m[1].contains("opponent") and not m[1].contains("that") else m[1])
			if p.size() > 0 and _me().size() > 0:
				Game.give(src.u, p[0])
		"selfput":
			if not Game.find(src.u).is_empty():
				Game.move([src.u], "bf", {"put": true})
		"again":
			loops += 1
			if loops < 40 and await _pick_one("¿Lo repites?", [Lang.x("Repetir")], true, "No, ya está") != "":
				await run(src, cur)
		"become":
			var l: Array = last if m[2].begins_with("that") else await _one(m[2], "¿De cuál se hace copia?")
			if l.size() > 0 and _me().size() > 0:
				Game.become(src.u, l[0][1], m[0].contains("until end of turn"))
		"livingdeath":
			for p in Game.players():
				_send(p, {"act": "livingdeath"})
		_:
			return false
	return true

var loops := 0

## El Anillo te tienta: portador y ventajas que se van sumando.
const RING := ["The Ring-bearer is legendary and can't be blocked by creatures with greater power.", "Whenever this creature attacks, draw a card, then discard a card.", "Whenever this creature becomes blocked by a creature, that creature's controller sacrifices it at end of combat.", "Whenever this creature deals combat damage to a player, each opponent loses 3 life."]
func _ring() -> void:
	var n := mini(4, int(Game.me.get("ring", 0)) + 1)
	Game.set_me({"ring": n})
	var l: Array = Game.me.zones.bf.filter(Game.is_creature)
	if l.size() > 0:
		var got := await cards("El Anillo te tienta: ¿quién lo lleva?", l.map(func(c): return [Game.pid, c]))
		if got.size() > 0:
			var u: String = got[0][1].u
			Game.edit(Game.me.zones.bf.filter(func(c): return c.has("rb") and c.u != u).map(func(c): return c.u), func(c):
				c.erase("rb")
				c.erase("gp"))
			Game.edit([u], func(c):
				c["rb"] = true
				c["note"] = Lang.x("Portador")
				c["gp"] = "\n".join(RING.slice(0, n)))
	Game.say("es tentado por el Anillo (%d de 4)." % n)
	Watch.happened(Game.pid, {"e": "ring"})

## Se hará solo cuando llegue ese momento. Recuerda a qué cartas se refería.
func _wait_for(d: Array) -> void:
	var u: Array = fresh.map(func(x): return [Game.pid, x]) if fresh.size() > 0 else last.map(func(x): return [x[0], x[1].u])
	if d[1].begins_with("draw") or d[1].begins_with("pay"):
		u = []
	Game.set_me({"dly": Game.me.get("dly", []) + [{"w": d[0], "eff": d[1], "u": u, "src": {"s": src.get("s", ""), "n": src.get("n", ""), "u": src.get("u", "")}, "key": Game._turn_key(), "ph": int(Game.table.phase)}]})
	t.show_toast("Se hará solo más adelante")

var marked: Array = []

func _spec(k: String) -> void:
	if k in ["echo", "cumul", "fabr"]:
		await Deeds.run(self, "d_" + k, PackedStringArray([k]))
		return
	if k in ["pact", "vault", "rack", "iter", "home", "recruit", "omnath", "choco", "okinec", "firebend"]:
		await Deeds.run(self, "d_" + k, PackedStringArray([k]))
		return
	if k == "timesx":
		var eff := cur.substr(cur.find("@timesx") + 7).strip_edges()
		var keep := src
		for i in maxi(0, await _x() - 1):
			await run(keep, eff)
		src = keep
		return
	match k:
		"warp":
			var l := await _one("target permanent", "¿Qué se baraja?")
			for x in l:
				_send(x[0], {"act": "warp", "u": [x[1].u]})
		"safe":
			Game.set_me({"safe": Game.table.turn})
			Game.say("%s: hasta su próximo turno no recibe daño." % Game.tag(src))
		"sylvan":
			if await _pick_one("¿Robas dos más?", [Lang.x("Robar dos")], true, "No") == "":
				return
			Game.draw_cards(2)
			var l := await cards("Elige dos de las que has robado este turno", Game.me.zones.hand.map(func(c): return [Game.pid, c]), 2)
			for x in l:
				if int(Game.me.life) > 4 and await _ask_one("%s: ¿qué haces?" % Cards.display_name(x[1].s, x[1].n), [Lang.x("Pagar 4 vidas")], true, "Devolverla arriba") != "":
					Game.set_life(int(Game.me.life) - 4)
				else:
					Game.move([x[1].u], "lib", {"quiet": true})
		"animate":
			var l: Array = []
			for p in Game.players():
				for c in Game.state(p).get("zones", {}).get("gy", []):
					if Game.is_creature(c):
						l.append([p, c])
			var got := await cards("¿Qué criatura vuelve?", l)
			if got.is_empty():
				return
			var u: String = got[0][1].u
			if got[0][0] != Game.pid:
				_send(got[0][0], {"act": "takegy", "u": [u], "who": Game.pid})
				for i in 100:
					if not Game.find(u).is_empty():
						break
					await get_tree().create_timer(0.1).timeout
			if Game.find(u).is_empty():
				t.show_toast("Cuando te la den, ponla en la mesa y anéxale el aura")
				return
			if Game.find(u)[0] != "bf":
				Game.move([u], "bf", {"put": true})
			if _me().size() > 0:
				Game.attach([src.u], u)
				Game.edit([u], func(c): c["bind"] = src.u)
		"consult":
			var name := await _word("¿Qué carta nombras? (en inglés o como la ves)")
			if name == "":
				return
			Game.top_to(6, "ex")
			var lib: Array = Game.me.zones.lib
			var at := -1
			for i in lib.size():
				if name in [str(lib[i].n).to_lower(), Cards.display_name(lib[i].s, lib[i].n).to_lower()]:
					at = i
					break
			if at < 0:
				Game.top_to(lib.size(), "ex")
				t.show_toast("No quedaba ninguna: se exilia toda la biblioteca")
				return
			var hit: String = lib[at].u
			if at > 0:
				Game.top_to(at, "ex")
			Game.move([hit], "hand")
		"living":
			for p in Game.players():
				_send(p, {"act": "livingdeath"})
		"selflib":
			if not Game.find(str(src.get("u", ""))).is_empty():
				Game.move([src.u], "lib", {"quiet": true})
				Game.shuffle_library()
		"marked":
			var u: Array = marked.map(func(x): return x[1].u).filter(func(x): return not Game.find(x).is_empty() and Game.find(x)[0] == "gy")
			if u.size() > 0:
				Game.move(u, "bf", {"put": true, "tapped": true})
		"fog":
			for p in Game.players():
				_send(p, {"act": "fog"})
			Game.say("%s: este turno no hay daño de combate." % Game.tag(src))
		"retarget":
			var l: Array = Game.stack_all().filter(func(e): return e.u != src.get("u", "") and str(e.get("kind", "")) == "").map(func(e): return [e.p, e])
			var got := await cards("¿A qué hechizo le cambias el objetivo?", l)
			if got.is_empty():
				return
			var it: Dictionary = got[0][1]
			var ef := spell(it)
			if not ef.contains("target"):
				t.show_toast("Ese hechizo no tiene objetivos")
				return
			if got[0][0] != Game.pid:
				_send(got[0][0], {"act": "counter", "id": it.id, "u": []})
			else:
				Game.countered[it.id] = true
				Game.unstack(it.id)
			Game.say("cambia los objetivos de %s." % Game.tag(it))
			var keep := src
			await run(it, ef)
			src = keep
		"win":
			if await t.ask_yes("¿Ganas la partida?", Lang.x("%s dice que ganas. Los demás la pierden.") % Cards.display_name(src.get("s", ""), src.get("n", "")), "Sí, gano", "Aún no"):
				Game.say("gana la partida con %s." % Game.tag(src))
				for p in t._opponents():
					_send(p, {"act": "lose"})
		"youlose":
			if await t.ask_yes("¿Pierdes la partida?", Lang.x("Lo dice %s.") % Cards.display_name(src.get("s", ""), src.get("n", "")), "Sí, pierdo", "No"):
				Game.concede()
		"foelose":
			for p in await _who("target opponent"):
				_send(p, {"act": "lose"})
		"regen", "regent":
			var u: Array = _me() if k == "regen" and not src.has("a") else ([src.a] if k == "regen" else [])
			if k == "regent":
				u = (await _one("target creature you control", "¿A cuál proteges?")).map(func(x): return x[1].u)
			var key := Game._turn_key()
			Game.edit(u, func(c): c["rg"] = key, "%s se regenerará si fuera a morir este turno.")
		"venture":
			await _venture("")
		"initiative":
			Game.set_me({"ini": true})
			Game.say("tiene la iniciativa.")
			await _venture("Undercity")
		"manifest":
			Game.top_to(1, "bf", true)
		"shufgy":
			Game.move(Game.me.zones.gy.map(func(c): return c.u), "lib", {"quiet": true})
			Game.shuffle_library()
		"peektop":
			for p in await _who("target player"):
				_send(p, {"act": "showtop", "who": Game.pid})
		"frozen":
			for x in last:
				_send(x[0], {"act": "nu1", "u": [x[1].u]})
		"fbone":
			var l: Array = Game.me.zones.gy.filter(func(c): return Combat.rx("Instant|Sorcery").search(Watch._types(c)) != null).map(func(c): return [Game.pid, c])
			for x in await cards("¿Cuál gana retrospectiva?", l):
				Game.set_me({"fbk": [Game._turn_key(), x[1].u]})
				t.show_toast("Clic derecho en ella, en tu cementerio, para lanzarla")
		"fball":
			Game.set_me({"fbk": [Game._turn_key(), "all"]})
			t.show_toast("Este turno puedes lanzarlos desde el cementerio con clic derecho")
		"urza":
			Game.edit(_me(), func(c): c["ga"] = "{2}, {T}: Create a construct.")
		"level":
			var f := Game.find(src.u)
			if not f.is_empty():
				Game.counter([src.u], "nivel", 1 if f[2].get("c", {}).has("nivel") else 2)
		"constr":
			await Game.add_token("", "Constructo", _more_of("token", 1), {"n": "Constructo", "type": "Token Artifact Creature Construct", "text": "This creature gets +1/+1 for each artifact you control.", "p": "0", "t": "0"})
		"station":
			var l: Array = Game.me.zones.bf.filter(func(c): return Game.is_creature(c) and not c.t and c.u != src.u).map(func(c): return [Game.pid, c])
			for x in await cards("¿Cuál giras?", l):
				Game.edit([x[1].u], func(c): c.t = true)
				Game.counter([src.u], "carga", maxi(0, Combat.pt(x[1]).x))
		"evolve":
			var f := Game.find(born)
			if not f.is_empty() and _me().size() > 0 and (Combat.pt(f[2]).x > Combat.pt(Game.find(src.u)[2]).x or Combat.pt(f[2]).y > Combat.pt(Game.find(src.u)[2]).y):
				Game.counter(_me(), "+1/+1", _more_of("+1/+1", 1))
		"dethrone":
			var at := str(Game.find(src.u)[2].get("atk", "")) if _me().size() > 0 else ""
			if at != "" and Game.players().all(func(p): return int(Game.state(p).get("life", 0)) <= int(Game.state(at).get("life", 0))):
				Game.counter(_me(), "+1/+1", _more_of("+1/+1", 1))
		"training":
			if _me().size() > 0 and Game.me.zones.bf.any(func(c): return c.has("atk") and c.u != src.u and Combat.pt(c).x > Combat.pt(Game.find(src.u)[2]).x):
				Game.counter(_me(), "+1/+1", _more_of("+1/+1", 1))
		"melee":
			var hit := {}
			for c in Game.me.zones.bf:
				if c.has("atk"):
					hit[c.atk] = true
			Game.grant(_me(), hit.size(), hit.size(), [], true)
		"exalted":
			var al: Array = Game.me.zones.bf.filter(func(c): return c.has("atk"))
			if al.size() == 1:
				Game.grant([al[0].u], 1, 1, [], true)
		"hideaway":
			var hn := Combat.rx("hideaway (\\d+)").search(Combat.text(src))
			var l: Array = Game.me.zones.lib.slice(0, int(hn.get_string(1)) if hn else 4)
			var got := await cards("¿Cuál guardas boca abajo?", l.map(func(c): return [Game.pid, c]))
			if got.size() > 0:
				Game.move([got[0][1].u], "ex", {"fd": true, "quiet": true})
			var low: Array = l.map(func(c): return c.u).filter(func(u): return got.is_empty() or u != got[0][1].u)
			low.shuffle()
			Game.move(low, "lib", {"bottom": true, "quiet": true})
		"speed":
			if Game.table.active == Game.pid and Game.me.get("spk", "") != Game._turn_key() and int(Game.me.get("speed", 1)) < 4:
				Game.set_me({"spk": Game._turn_key(), "speed": int(Game.me.get("speed", 1)) + 1})
				Game.say("acelera: velocidad %d." % int(Game.me.speed))
		"gytop":
			var l: Array = []
			for p in Game.players():
				for c in Game.state(p).get("zones", {}).get("gy", []):
					l.append([p, c])
			for x in await cards("¿Cuál vuelve arriba?", l):
				_send(x[0], {"act": "gytop", "u": [x[1].u]})
		"gybot":
			for p in await _who("target player"):
				_send(p, {"act": "gybot"})
		"exlast":
			if Game.me.zones.gy.size() > 0:
				Game.move([Game.me.zones.gy[-1].u], "ex")

## Avanza una sala. Si no hay mazmorra empezada, se elige.
func _venture(which: String) -> void:
	var d: Dictionary = Game.me.get("dun", {})
	if d.is_empty() or Extra.DUNGEONS[d.n][int(d.i)][2].is_empty():
		var n := which
		if n == "":
			n = await _ask_one("¿En qué mazmorra entras?", ["Lost Mine of Phandelver", "Tomb of Annihilation", "Dungeon of the Mad Mage"], false)
		if n == "":
			return
		d = {"n": n, "i": 0}
	else:
		var nx: Array = Extra.DUNGEONS[d.n][int(d.i)][2]
		var to: int = nx[0]
		if nx.size() > 1:
			var pick := await _ask_one("¿A qué sala vas?", nx.map(func(i): return Extra.DUNGEONS[d.n][i][0]), false)
			for i in nx:
				if Extra.DUNGEONS[d.n][i][0] == pick:
					to = i
		d = {"n": d.n, "i": to}
	Game.set_me({"dun": d})
	var room: Array = Extra.DUNGEONS[d.n][int(d.i)]
	Game.say("entra en %s (%s)." % [room[0], d.n])
	var keep := [cur, xtext, xval, did, src]
	await run({"s": "", "n": room[0], "u": ""}, room[1])
	src = keep[4]
	cur = keep[0]
	xtext = keep[1]
	xval = keep[2]
	did = keep[3]

func _word(title: String) -> String:
	var v := UI.dialog(t, title, 520, false)
	var st := {"done": false}
	var e := LineEdit.new()
	v.add_child(e)
	e.grab_focus()
	e.text_submitted.connect(func(_x): st.done = true)
	v.add_child(UI.button("Seguir", func(): st.done = true, true))
	while is_instance_valid(v) and v.is_inside_tree() and not st.done:
		await get_tree().process_frame
	var o := e.text.strip_edges().to_lower() if is_instance_valid(e) else ""
	if is_instance_valid(v):
		UI.close(v)
	return o
