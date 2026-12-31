class_name More
extends RefCounted
## Frases de cartas que se repiten mucho: cómo se leen y cuánto valen sus cuentas.

const KW := "flying|haste|trample|vigilance|lifelink|deathtouch|first strike|double strike|menace|reach|hexproof|indestructible|infect|shroud"
const OTHER_KW := "prowess|ward \\{[^}]+\\}|protection from [a-z ]+|changeling|defender|decayed|toxic \\d+|flash|wither|skulk|fear|intimidate|persist|undying|myriad|exalted|annihilator \\d+"
const N := "(an?|one|two|three|four|five|six|seven|eight|nine|ten|\\d+|x|that many|that much|a number of|any number of)"
const IT := "(?:it|them|that card|those cards|that creature|that permanent)"

static func words() -> String:
	var k := "(?:" + KW + "|" + OTHER_KW + ")"
	return k + "(?:(?:, and |, | and )" + k + ")*"

static func kws(t: String) -> Array:
	var o: Array = Aura.KW.map(func(q): return q[0]).filter(func(q): return t.contains(q))
	if o.has("double strike") and not t.replace("double strike", "").contains("first strike"):
		o.erase("first strike")
	return o

static var _rules: Array = []

static func rules() -> Array:
	if _rules.size() > 0:
		return _rules
	var w := words()
	_rules = Deeds.RULES + [
		["fetch", "(?:you may )?search your library(?: and/or graveyard| and graveyard)? for (up to (?:one|two|three|four|five|x) |an? |any number of |two |three |x |that many )?([^.]*?)\\bcards?((?: with | that | named )(?:(?! and (?:put|reveal|exile)|, )[^.])+)?(?:,|\\.| and)? ?(?:reveal (?:it|them|that card|those cards)(?:,? and|,)? ?)?(?:then )?(put (?:it|them|that card|those cards) (?:into your hand|onto the battlefield(?: tapped)?(?: under your control)?|into your graveyard)|put one onto the battlefield tapped and the other into your hand|exile it)?(?:(?:,|\\.)? ?(?:and )?(?:then )?shuffle(?: your library)?)?(?:,? and put (?:that card|it|them|those cards) on top(?: of (?:your library|it))?(?: in any order)?)?"],
		["regrow", "(?:you may )?return (an?|up to (?:one|two|three)|one|two|three|all|any number of) ((?!target)[^.]*?)cards?(?: with [^.]*?)? from your graveyard to (your hand|the battlefield(?: tapped)?)"],
		["regrow", "(?:you may )?put (up to one|up to two|an?|one|two|any number of|all) ([^.]*?)cards? (?:milled|discarded|revealed|exiled) this way (into your hand|onto the battlefield(?: tapped)?)"],
		["cascade", "exile the top cards"],
		["explore", "(~|it|that creature|target [^.,]+|each [^.,]*?creatures? you control) explores?(?:, then (?:it )?explores? again)?"],
		["damageto", "deals? damage to (any target|each opponent|target [^.,]+?|that player|each player) equal to ([^.,]+)"],
		["discardx", "discards? cards equal to ([^.,]+)"],
		["fastenit", "attach (?:up to one )?target ([^.,]*?)(?: you control)? to (~|it|target creature you control)"],
		["lastto", "(?:you may )?(?:put|return) (that card|them|those cards|it(?! from)) (into your hand|to your hand|onto the battlefield(?: tapped)?|to the battlefield(?: tapped)?|on the bottom of your library|on top of your library|into your graveyard)"],
		["dig", "(?:look at|reveal) the top " + N + " cards of your library(?:, then|\\.| and|,)? ?(?:you may )?(?:reveal (?:an?|up to (?:one|two)|any number of) ([^.]*?)cards? from among them and )?put (up to (?:one|two|three)|one|two|three|an?|any number of|all|that card|it|them) ?(?:of them |of those cards |([^.]*?)cards?(?: with [^.]*?)? from among them |([^.]*?)cards? revealed this way )?(into your hand|onto the battlefield(?: tapped)?|on top(?: of your library)?|back on top[^.,]*)(?:[ .,]*(?:and |then )*(?:put )?the (?:rest|other|others) (on the bottom of your library(?: in (?:a random|any) order)?|into your graveyard|on top of your library in any order))?"],
		["until", "(?:reveal|exile) cards from the top of your library until you (?:reveal|exile) an? ([^.]*?)cards?( with [^.]*?)?\\. (?:you may )?(?:put (?:that card|it) |cast (?:that card|it) )(into your hand|onto the battlefield(?: tapped)?|without paying its mana cost)(?:[ .,]*(?:and |then )*(?:put |shuffle )?(?:the rest|all other cards revealed this way|the exiled cards that weren't cast this way) (on the bottom of your library(?: in (?:a random|any) order)?|into your graveyard|into your library))?"],
		["topcard", "reveal the top card of your library(?:,| and|\\.)? ?(?:then )?put (?:that card|it) (into your hand)"],
		["topif", "(?:look at|reveal) the top card of your library\\. if (?:it's|that card is) an? ([^.,]*?)(?:cards?)?( with [^.,]*?)?(?: of the chosen type)?, (?:you may )?(?:reveal (?:it|that card) and )?put (?:it|that card) (into your hand|onto the battlefield(?: tapped)?)(?:(?:\\. (?:otherwise|if you don't(?: put the card [^,]*)?),|, otherwise,) ?(?:you may )?put (?:it|that card) (into your hand|on the bottom of your library|into your graveyard))?"],
		["extop", "exile the top (?:(card)|" + N + " cards) of (each player's|their|that player's|each opponent's|target opponent's|target player's|defending player's) library"],
		["half", "(you|each opponent|that player|target opponent|target player|each player) loses? half (?:their|your) life(?:, rounded (?:up|down))?"],
		["foreach", "for each opponent,"],
		["theirs", "its controller creates? " + N + " ([^.]*?) tokens?[^.,]*"],
		["back2", "look at the top " + N + " cards of your library(?:, then|\\.| and|,)? ?(?:you may )?(?:then )?put them back(?: on top[^.,]*)?(?: in any order)?"],
		["handlib", "put " + N + " cards? from your hand (?:on |back on )?(?:the )?(top|bottom) of your library(?: in any order)?"],
		["coin", "flips? " + N + " coins?"],
		["grow", "(monstrosity|adapt|bolster|support) (\\d+|x)"],
		["populate", "populate"],
		["that", "(destroy|sacrifice|exile|return|tap|untap) ((?:that|those|the) (?:creatures?|permanents?|artifacts?|lands?|tokens?)|them|(?:enchanted|equipped) (?:creature|permanent|land))(?: to (?:its|their) owner'?s?'? hands?)?"],
		["uncount", "removes? (?:up to )?(all|" + N.trim_prefix("(") + " ((?!counters?)[^ ]+ )?counters? from (~|it|target [^.,]+)"],
		["cmdhand", "put your commander into your hand from the command zone"],
		["split", "deals? " + N + " damage divided as you choose among [^.]*"],
		["mark", "choose ((?:up to (?:one|two|three) |two |three |any number of )?(?:other )?target [^.,]+)"],
		["blink", "(?:you may )?exile (~|it|(?:up to (?:one|two) )?(?:another |other )?(?:other )?target [^.,]+?)(?:, then|\\.| and) ?return (?:it|them|that card|those cards|the exiled card|~) to the battlefield( tapped)?(?: under (?:your|its owner's|their owner's|their owners') control)?( at the beginning of the next end step)?"],
		["ifdo", "(?:if|when) (?:you|they|that player|he or she|it) (?:do|does|did)(?: so)?,"],
		["ifnot", "(?:if (?:you|they|that player|the player|no one) (?:don't|doesn't|do not|does not|can't),|otherwise,)"],
		["cond", "(?:then |and |but )?if ((?!you do\\b|you don't|you can't|you would)(?:you|it|~|a|an|that|there|this|its|no|your|they|the|any|two|three) ?[^.,]*?),"],
		["mana", "adds? (?:(?:an additional |an amount of )?(?:(?:an?|one|two|three|x|that much) (?:additional )?mana (?:of|in) [^.,]+|(?:\\{[wubrgcs]\\})+(?:(?:,|,? or) (?:\\{[wubrgc]\\})+)*)|an amount of \\{[wubrgc]\\}[^.]*)(?: for each [^.,]+)?"],
		["millx", "(target player |each opponent |target opponent |that player )?(?:you )?mills? cards equal to ([^.,]+)"],
		["phaseout", "((?:up to (?:one|two|three) |any number of )?(?:other )?target [^.,]*?|~|it|(?:all )?permanents you control|(?:each|all) creatures? you control|that creature|that permanent) phases? out"],
		["evade", "((?:up to (?:one|two) |one or two |any number of )?target [^.,]*?|~|it|enchanted creature|equipped creature|creatures you control|those creatures|that creature) can't be blocked(?: this turn| this combat)?(?=[.,]|$| and)"],
		["noblock", "((?:up to (?:one|two|three|x) |one or two |any number of |two )?target [^.,]*?|that creature|creatures(?: your opponents control| without flying)?) can't block(?: this turn| this combat| ~ this turn)?(?=[.,]|$| and)"],
		["ban", "(your opponents|each opponent|target player|target opponent|that player|players) can't cast (noncreature |creature |instant or sorcery )?spells this turn"],
		["sure", "(?:the next spell|spells) you (?:cast|control)(?: this turn)? can't be countered(?: this turn)?"],
		["flashy", "you may cast (?:[a-z]+ )?spells (?:this turn )?as though they had flash(?: this turn| until end of turn)?"],
		["nomax", "you have no maximum hand size(?: for the rest of the game)?"],
		["poison", "(each opponent|that player|defending player|target player|target opponent|that opponent) gets? (an?|one|two|three|four|five|x|\\d+) poison counters?"],
		["peekhand", "look at (target player|target opponent|that player|an opponent|each opponent)'?s? hand|(target player|target opponent|that player|each opponent) reveals? their hand(?=\\.|$)"],
		["emblem", "(?:you )?get an emblem with ((?:[“\"][^”\"]*[”\"](?: and )?)+)"],
		["ring", "the ring tempts you"],
		["handover", "(target opponent|an opponent|that player) gains control of ~"],
		["selfput", "put ~ from your hand onto the battlefield"],
		["again", "you may repeat this process(?: any number of times)?|repeat this process"],
		["become", "(~|it) becomes a copy of ((?:another )?target [^.,]*?|that [a-z]+)(?: until end of turn)?(?=[.,]|$)(?:, except [^.]*)?"],
		["livingdeath", "each player exiles all creature cards from their graveyard, then sacrifices all creatures they control, then puts all cards they exiled this way onto the battlefield"],
		["note", "each (?:player|opponent) gets [^.]*counters?|(?:each opponent |target opponent |you )?(?:may )?blights? (?:\\d+|x)|you may move [^.]*?counters? [^.]*|copy all spells you control[^.]*|you lose the game|(?:you may )?change the targets? of [^.]*|until your next turn, your life total can't change[^.]*|incubate [^.,]+|detain [^.,]+|(?:its owner shuffles|shuffle) their graveyard into their library|each creature deals \\d+ damage to its controller|(?:permanents|creatures) your opponents control lose [^.]*|[^.,]*? becomes? (?:a copy|copies) of [^.]*|(?:you )?(?:may )?take the initiative|venture into (?:the dungeon|undercity)|prevent all (?:combat )?damage that would be dealt[^.]*|regenerate [^.,]+|[^.,]*? can't (?:block|attack)[^.,]*?(?:this turn|you)[^.,]*|you gain protection from [^.]*|(?:earthbend|airbend|firebend|waterbend) [^.,]+|it becomes (?:day|night)|day becomes night[^.]*|(?:you )?get an emblem with [^.]*(?:\\.\")?|manifest dread|manifest the top [^.,]*|(?:~|it|target creature you control) explores|suspect [^.,]+|open an attraction|copy (?:that|target)(?: [a-z]+| [a-z]+ or [a-z]+)? ability|roll to visit your attractions|(?:target creature|it|~) becomes prepared|target player gets? [^.,]*poison counters?|(?:each opponent|that player|defending player) gets? [^.,]*(?:poison|rad) counters?|[^.,]*? attacks? (?:each|this) (?:combat|turn) if able[^.]*|[^.,]*?doesn't untap during [^.]*|(?:you win|that player loses|target (?:player|opponent) loses) the game|each player who can't[^.]*"],
		["goad", "goads? (target [^.,]+|each [^.,]+|all [^.,]+|it|that creature)"],
		["exp", "you get " + N + " experience counters?"],
		["fasten", "attach (?:~|it) to (target [^.,]+|it|that creature|that token)"],
		["wheel", "(each player |each opponent |target player |target opponent |that player )?(?:you )?(?:may )?discards? (?:their|your|his or her) hands?(?:,? (?:and |then )*draws? (?:cards equal to the (greatest number)[^.]*|" + N.replace("(", "(?:").replace("(?:an?", "(an?").replace("any number of)", "any number of)") + " cards?))?"],
		["reshuffle", "shuffles? (your hand(?: and graveyard)?|your graveyard|your hand and your graveyard) into your library"],
		["untapn", "untap (?:up to )?(one|two|three|four|five|six|seven|x) ((?:target )?(?:lands?|artifacts?|creatures?|permanents?|nonland permanents?))(?: you control)?"],
		["pumpq", "(~|it|target [^.,]+?) gets? ([+-]\\d+)/([+-]\\d+),? (?:and )?gains? \"([^\"]*)\"[^.]*"],
		["rolls", "rolls? (?:(an?|one|two|three|four|five|six|x|\\d+) )?(four|six|eight|ten|twelve|twenty)-sided (?:die|dice)( plus an additional [^.]*)?|rolls? (an?|one|two|three|four|five|\\d+) d(\\d+)s?"],
		["upkeeps", "you get (?:that many|" + N.trim_prefix("(").trim_suffix(")") + ") additional upkeep steps? after this phase"],
		["turn", "takes? an extra turn after this one"],
		["phase", "(?:after this (?:main )?(?:phase|one|combat phase),? )?(?:there is|there's|you get|and there is) an additional ([a-z ]*?)(?:phase|step)[^.]*"],
		["copyspell", "copy (?:that spell|it|~|this spell|target [^.,]*?spell)(?: you control)?(?: (?:twice|that many times|for each [^.,]+))?"],
		["raise", "(?:put|return) (?:up to one )?target ([^.]*?)cards?(?: with [^.]*?)? (?:from|in) (?:a|an opponent's|any|target opponent's|defending player's) graveyard (?:on)?to the battlefield(?: tapped)? under (?:your|its owner's) control"],
		["mass", "((?:each |other |all |each other )?[a-z'-]+(?: [a-z'-]+){0,3} you control)(?: with [^.,]*?)?(?: gains? (" + w + "))?(?: and)?(?: gets? ([+-](?:\\d+|x))/([+-](?:\\d+|x)))(?:(?:,)? and (?:gains? |have )(" + w + "))? until end of turn"],
		["mass", "(?:until end of turn, )?((?:each |other |all |each other )?[a-z'-]+(?: [a-z'-]+){0,3} you control)(?: with [^.,]*?)?(?: gains? (" + w + "))()()()(?: until (?:end of turn|your next turn))?"],
		["mass", "(all creatures|all other creatures|all [a-z]+s) gains? (" + w + ")()()()(?: until end of turn)?"],
		["mass", "until end of turn, ((?:each |other |all |each other )?[a-z'-]+(?: [a-z'-]+){0,3} you control)()(?: gets? ([+-](?:\\d+|x))/([+-](?:\\d+|x)))(?:(?:,)? and (?:gains? |have )(" + w + "))?"],
		["shrink", "(creatures your opponents control|all creatures|each creature|all other creatures|each other creature|each creature an opponent controls|creatures you don't control) gets? ([+-](?:\\d+|x))/([+-](?:\\d+|x)) until end of turn"],
		["base", "(~|it|that creature|target [^.,]*?|creatures you control|each creature you control)(?: each)? (?:becomes? an? |ha(?:s|ve) base power and toughness )(\\d+|x)/(\\d+|x)(?: [^.]*?creatures?[^.]*)?(?: until end of turn)?"],
		["fight", "(~|it|target creature you control|that creature|enchanted creature|equipped creature) (fights|deals damage equal to its power to) ((?:up to one )?(?:another |other )?target [^.,]+)"],
		["double", "(?:you may )?double the number of (?:\\+1/\\+1 |each kind of |loyalty |[a-z]+ )?counters? on (~|it|target [^.,]+|enchanted creature|equipped creature|each (?:other )?(?:creature|permanent) you control|that creature)"],
		["doublep", "double (?:the power(?: and (?:the )?toughness)? of (~|it|each (?:other )?creature you control|target [^.,]*?)|(~'s|its|target creature's|that creature's|target creature you control's) power(?: and toughness)?)(?: until end of turn)"],
		["self", "exile (?:~|it)(?=[.,]|$)|shuffle (?:~|it) into (?:its owner's|your|their owner's) library|put (?:~|it) (?:on top|on the bottom) of (?:its owner's|your) library|put (?:~|it) into (?:its owner's|your) library [^.]*|(?:~'s|its) owner shuffles (?:it|~) into their library"],
		["later", "(?:at the beginning of the next end step, )?(?:exile|sacrifice|return) (?:it|them|that token|those tokens|the token|that creature|~|the tokens)(?: to its owner's hand)? at (?:the beginning of (?:the|your) next end step|end of combat)|at the beginning of the next end step, (?:exile|sacrifice|return) [^.]+|at the beginning of (?:the|your) next [^.]+"],
		["hastelast", "(?:that token|those tokens|the token|it|they|that creature|those creatures|the tokens) (?:gains?|ha(?:s|ve)) (" + w + ")(?: until (?:end of turn|your next turn))?"],
		["all", "(destroy|exile|return|tap|untap) (?:all|each) ([^.,]+?(?: from (?:your|all) graveyards?)?)(?: to (?:its owner's|their owner's|their owners'|your) hands?| to the battlefield(?: under your control)?)?(?=[.,]|$| and )"],
		["play", "(?:until [^.,]+, )?(?:for as long as [^.,]+, )?you may (?:play|cast) (?!cards|spells)(?:up to |any number of )?[^.]+|(?:until [^.,]+, )?you may (?:play|cast) (?:cards|spells) [^.]*(?:exiled|from among)[^.]*"],
		["watcht", "(?:when|whenever) [^.,]*?(?:this turn|next)[^.,]*, [^.]+"],
	]
	# lo que no hay que hacer: aclaraciones y recordatorios
	for z in ["until end of turn,", ", if able", " and each (?:planeswalker|battle) [^.,]*", "without paying (?:its|their) mana costs?", "if you don't cast (?:it|that card)[^.,]*,?", "for the first time each turn", "(?:tapped )?and attacking(?: that (?:player|opponent)[^.]*)?", ",? except (?:it's|its|they're|the token is|it has|that)[^.]*", "with \"[^\"]*\"?", "(?:,? except )?(?:(?:that|the|those|a) (?:token|copy|copies|tokens)|it|they|~) (?:isn't|aren't|is not) legendary[^.]*", "at random", "\\btransformed\\b", "face down", "round(?:ed)? (?:up|down)(?: each time)?", "(?:exile it )?instead of putting it (?:into|anywhere)[^.]*", "(?:until|through) (?:your next turn|the end of your next turn),?", "(?:each opponent attacking|other players attacking) that player[^.]*", "if ~ was kicked,", "(?:and )?(?:activate |do this |activate this ability )?only (?:as a sorcery|once each turn|during your turn|if [^.]+|any time you could cast a sorcery|once)", "this ability triggers only [^.]+", "do this only once each turn", "(?:it|they|those creatures|those permanents|that creature|a creature destroyed this way) can't be regenerated(?: this turn)?",
		"~ can't be countered[^.]*", "(?:and )?(?:you )?may choose (?:a )?new targets? for [^.]+", "as an additional cost to cast ~,?", "(?:~|this ability|it) costs? \\{[^.]+", "mana of any type can be spent[^.]*", "(?:and )?you may spend mana as though [^.]*", "spend this mana only [^.]+",
		"until end of turn, you don't lose this mana[^.]*", "(?:it's|they're|it is|that's|that are) still (?:a )?lands?", "(?:it's|they're|~ is|it is) [^.]*in addition to (?:its|their) other[^.]*", "(?:it's|~ is|they're) an? (?:enchantment|artifact|creature)[^.]*", "(?:,? then|and|,)? ?shuffle(?: your library)?", "in any order|in a random order", "(?:and )?reveals? (?:it|them|that card|those cards)",
		"that's tapped and attacking|(?:that are|they're|it's|that's) (?:tapped and )?attacking[^.,]*|tapped and attacking[^.,]*", "you may choose the same mode more than once", "(?:for as long as|as long as) [^.]+", "until ~ leaves the battlefield", "under (?:your|its owner's|their owner's|their owners'|that player's) control", "with (?:" + w + ")", "that's (?:all|every) colors?", "choose (?:a creature type|a color|a card type|an opponent|a player|one that hasn't been chosen[^.]*|an? [a-z]+ type)", "(?:that|if a) (?:spell|card) would be put into [^.]*", "if you (?:search|searched) your library this way,?", "if that spell would be put into [^.]*", "gift [^.,]+", "you may have"]:
		_rules.append(["-", z])
	return _rules

## ¿Encaja esa carta con "creature", "basic Forest or Plains", "artifact or enchantment"...?
static func fits(c: Dictionary, noun: String, extra: String) -> bool:
	var k: Dictionary = Cards.db.get(c.get("s", ""), {})
	var ty := str(k.get("type", c.get("x", {}).get("type", ""))).to_lower().replace("—", " ")
	var mv := float(k.get("cmc", 0))
	var m := Combat.rx("mana value (\\d+) or (less|greater)").search(noun + extra)
	if m and (mv > int(m.get_string(1)) if m.get_string(2) == "less" else mv < int(m.get_string(1))):
		return false
	if (noun + extra).contains("with mana value less than that spell"):
		if mv >= Game.last_mv:
			return false
	m = Combat.rx("mana value (\\d+)(?! or)").search(noun + extra)
	if m and mv != float(m.get_string(1)):
		return false
	m = Combat.rx("named ([^.,]+)").search(extra)
	if m and not str(c.n).to_lower().begins_with(m.get_string(1).strip_edges()):
		return false
	noun = noun.get_slice(" with ", 0).strip_edges()
	if noun in ["", "a", "an", "other", "of those"]:
		return true
	var basic := noun.contains("basic") and not noun.contains("nonbasic")
	if basic and not ty.contains("basic"):
		return false
	var cols := Watch._colors(c)
	for part in Combat.rx(",? and/or |,? or |, ").sub(noun, "|", true).split("|", false):
		var good := true
		for w in part.split(" ", false):
			if w in ["basic", "a", "an", "and", "target", "other", "another", "up", "to", "one", "two", "of", "those"]:
				continue
			if w.begins_with("non"):
				if ty.contains(w.substr(3)):
					good = false
			elif Watch.COLORS.has(w):
				if not Watch.COLORS[w] in cols:
					good = false
			elif w == "permanent":
				if ty.contains("instant") or ty.contains("sorcery"):
					good = false
			elif w == "historic":
				if not (ty.contains("artifact") or ty.contains("legendary") or ty.contains("saga")):
					good = false
			elif not ty.contains(w) and not ty.contains(one(w)):
				good = false
		if good:
			return true
	return false

static func one(w: String) -> String:
	return Aura.ODD.get(w, w.trim_suffix("s"))

const KNOWN := ["target", "up", "to", "one", "two", "three", "other", "another", "you", "control", "controls", "opponent", "opponents", "your", "don't", "an", "a", "the", "nonland", "noncreature", "nontoken", "token", "tokens", "legendary", "nonlegendary", "creature", "creatures", "artifact", "artifacts", "enchantment", "enchantments", "land", "lands", "permanent", "permanents", "planeswalker", "planeswalkers", "attacking", "blocking", "tapped", "untapped", "nonbasic", "basic", "and", "or", "each", "all", "any", "number", "of", "player", "players", "spell", "ability", "that", "defending", "commander", "historic", "multicolored", "colorless", "monocolored", "nonartifact", "nonenchantment", "battle", "white", "blue", "black", "red", "green", "nonblack", "nonwhite", "nonblue", "nonred", "nongreen", "it", "~", "this", "those", "active", "they", "their", "controlled", "by"]

## Los tipos de criatura que pide un texto como "target goblin you control".
static func kinds(noun: String) -> Array:
	var c := Combat.rx(" (?:with|that|who|if|from|until|of the chosen|named|unless|when|and gain|and put)\\b.*$").sub(noun, "")
	return Array(c.replace(",", " ").split(" ", false)).filter(func(w): return not w in KNOWN and not w.is_valid_int() and w.length() > 2 and not w.contains("/")).map(func(w): return one(w))

## Cuánto vale "the number of creatures you control", "~'s power"... o -1 si no se sabe.
static func value(t: String, src: Dictionary, who := "") -> int:
	var st: Dictionary = Game.me if who in ["", Game.pid] else Game.state(who)
	if not st.has("zones"):
		return -1
	t = t.strip_edges().trim_prefix("equal to ")
	var m := Combat.rx("^(twice|half) (.+?)(, rounded (?:up|down))?$").search(t)
	if m:
		var v := value(m.get_string(2), src, who)
		return -1 if v < 0 else (v * 2 if m.get_string(1) == "twice" else (ceili(v / 2.0) if m.get_string(3).contains("up") else v / 2))
	m = Combat.rx("^(\\w+) plus (.+)$").search(t)
	if m and (m.get_string(1).is_valid_int() or Watch.NUM.has(m.get_string(1))):
		var v := value(m.get_string(2), src, who)
		return -1 if v < 0 else v + (int(m.get_string(1)) if m.get_string(1).is_valid_int() else int(Watch.NUM[m.get_string(1)]))
	var here := Game.find(str(src.get("u", "")))
	var me_: Dictionary = src if here.is_empty() else here[2]
	if t in ["~'s power", "its power"]:
		return maxi(0, Combat.pt(me_).x)
	if t in ["~'s toughness", "its toughness"]:
		return maxi(0, Combat.pt(me_).y)
	if t in ["~'s mana value", "its mana value"]:
		return int(Cards.db.get(str(src.get("s", "")), {}).get("cmc", 0))
	if t == "your life total":
		return maxi(0, int(st.life))
	if Combat.rx("^the number of opponents you have$").search(t):
		return Game.players().filter(func(p): return p != (who if who != "" else Game.pid) and not Game.state(p).get("dead", false)).size()
	if Combat.rx("^the (?:total )?number of cards in your hand$").search(t):
		return (st.zones.hand.size() if st.zones.has("hand") else int(st.get("n_hand", 0)))
	m = Combat.rx("^the (?:total )?number of (.*?)cards in (your|all) graveyards?$").search(t)
	if m:
		var n := 0
		for p in (Game.players() if m.get_string(2) == "all" else [who if who != "" else Game.pid]):
			n += Game.state(p).get("zones", {}).get("gy", []).filter(func(c): return fits(c, m.get_string(1), "")).size()
		return n
	m = Combat.rx("^the number of ([+-]?[^ ]+) counters on (?:~|it)$").search(t)
	if m:
		return int(me_.get("c", {}).get(Resolver.KINDS.get(m.get_string(1), m.get_string(1)), 0))
	m = Combat.rx("^your devotion to ([a-z]+)$").search(t)
	if m and Watch.COLORS.has(m.get_string(1)):
		var n := 0
		for c in st.zones.bf:
			for q in Combat.rx("\\{([^}]+)\\}").search_all(str(Cards.db.get(str(c.get("s", "")), {}).get("mana", ""))):
				if q.get_string(1).contains(Watch.COLORS[m.get_string(1)]):
					n += 1
		return n
	m = Combat.rx("^the (greatest|total) (power|toughness) (?:among|of) ((?:other )?creatures you control)$").search(t)
	if m:
		var l: Array = st.zones.bf.filter(func(c): return Game.is_creature(c) and (not m.get_string(3).begins_with("other") or c.u != src.get("u", ""))).map(func(c): return maxi(0, Combat.pt(c).x if m.get_string(2) == "power" else Combat.pt(c).y))
		return l.reduce(func(a, b): return a + b if m.get_string(1) == "total" else maxi(a, b), 0)
	m = Combat.rx("^the number of basic land types among lands you control$").search(t)
	if m:
		return Lands.NAMES.values().filter(func(b): return st.zones.bf.any(func(c): return Watch._types(c).contains(b))).size()
	m = Combat.rx("^the number of ((?:other )?[a-z ]+?) you control$").search(t)
	if m and not m.get_string(1).contains(" with "):
		return st.zones.bf.filter(func(c): return (not m.get_string(1).contains("other") or c.u != src.get("u", "")) and _board(c, m.get_string(1))).size()
	m = Combat.rx("^the number of ([a-z ]+?) (?:on the battlefield|your opponents control)$").search(t)
	if m:
		var n := 0
		for p in Game.players():
			if not (t.contains("opponents") and p == (who if who != "" else Game.pid)):
				n += Game.state(p).get("zones", {}).get("bf", []).filter(func(c): return _board(c, m.get_string(1))).size()
		return n
	return -1

## "*/*": lo que diga el texto. {} si no se sabe.
static func star(c: Dictionary) -> Dictionary:
	var f: Dictionary = Cards.face(str(c.get("s", "")), int(c.get("f", 0)))
	if c.has("x") or not (str(f.get("p", "")).contains("*") or str(f.get("t", "")).contains("*")) or not c.has("u"):
		return {}
	var tx := Combat.text(c)
	var who := Lands._whose(c)
	var o := {}
	var m := Combat.rx("power and toughness are each equal to ([^.]+)").search(tx)
	if m:
		var v := value(m.get_string(1), c, who)
		if v >= 0:
			o = {"p": v, "t": v}
	else:
		for k in [["power", "p"], ["toughness", "t"]]:
			m = Combat.rx("'s " + k[0] + " is equal to ([^.]+?)(?: and its toughness is equal to (that number plus \\d+))?(?:\\.|$)").search(tx)
			if m:
				var v := value(m.get_string(1), c, who)
				if v >= 0:
					o[k[1]] = v
					if m.get_string(2) != "":
						o["t"] = v + int(m.get_string(2).get_slice("plus ", 1))
	for k in o:
		var add := Combat.rx("(\\d+)\\+\\*").search(str(f.get(k, "")))
		if add:
			o[k] = int(o[k]) + int(add.get_string(1))
	return o

## Contadores con los que entra: {kind, n} con n -1 si hay que preguntar.
static func comes_with(c: Dictionary) -> Dictionary:
	for l in Resolver._lines(c):
		var m := Combat.rx("^~ enters(?: the battlefield)?(?: tapped)? with (an?|one|two|three|four|five|six|seven|eight|nine|ten|x|twice x|\\d+|a number of) (?:additional )?([+-]\\d/[+-]\\d|[a-z]+) counters? on it(?: for each ([^.,]+)| equal to ([^.,]+))?(, where x is [^.]+| if [^.]+)?").search(l)
		if m:
			var kind: String = Resolver.KINDS.get(m.get_string(2), m.get_string(2))
			if m.get_string(5).begins_with(" if"):
				return {"kind": kind, "n": -1}
			var e := m.get_string(4) if m.get_string(4) != "" else (m.get_string(5).trim_prefix(", where x is ") if m.get_string(5) != "" else "")
			if e != "":
				return {"kind": kind, "n": value(e, c)}
			if m.get_string(1).contains("x"):
				return {"kind": kind, "n": -1}
			var n := int(m.get_string(1)) if m.get_string(1).is_valid_int() else int(Watch.NUM.get(m.get_string(1), 1))
			if m.get_string(3) != "":
				var v := value("the number of " + m.get_string(3), c)
				return {"kind": kind, "n": -1 if v < 0 else n * v}
			return {"kind": kind, "n": n}
	return {}

static func _board(c: Dictionary, noun: String) -> bool:
	if noun.contains("nontoken") and c.get("k", false) or noun.contains("token") and not noun.contains("nontoken") and not c.get("k", false):
		return false
	if noun.contains("untapped") and c.t or noun.contains(" tapped") and not c.t or noun.begins_with("tapped") and not c.t:
		return false
	var ty := Watch._types(c).to_lower()
	for part in noun.split(" and/or "):
		if Array(part.split(" ", false)).all(func(w): return w in ["other", "untapped", "tapped", "nontoken", "token", "tokens", "permanent", "permanents", "and"] or ty.contains(one(w)) or w.begins_with("creature") and Game.is_creature(c)):
			return true
	return false
