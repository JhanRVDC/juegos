class_name XEs
## El registro y las preguntas del motor, en español. Lo que no se reconoce se queda en inglés.

const NUMS := {"a": "1", "an": "1", "one": "1", "two": "2", "three": "3", "four": "4", "five": "5", "six": "6", "seven": "7", "eight": "8", "nine": "9", "ten": "10"}
const ZONES := {"hand": "la mano", "stack": "la pila", "library": "la biblioteca", "graveyard": "el cementerio", "battlefield": "la mesa", "exile": "el exilio", "exile zone": "el exilio", "command": "la zona de mando", "command zone": "la zona de mando", "sideboard": "fuera de la partida", "outside": "fuera de la partida"}
const COUNT := {"loyalty": "lealtad", "charge": "carga", "lore": "capítulo", "shield": "escudo", "stun": "aturdimiento", "time": "tiempo", "oil": "aceite", "poison": "veneno", "energy": "energía", "experience": "experiencia", "finality": "final", "verse": "verso", "quest": "misión", "flying": "volar"}

static func de(t: String) -> String:
	return ("de " + t).replace("de el ", "del ")

static func a_(t: String) -> String:
	return ("a " + t).replace("a el ", "al ")

static func token(t: String) -> String:
	return Combat.rx("([A-Z][\\w'-]*(?: [A-Z][\\w'-]*)*) Token\\b").sub(t, "ficha de $1", true)

## «targeting A, B» → « → A, B»
static func _aim(t: String) -> String:
	return " → " + token(t) if t != "" else ""

static func _src(t: String) -> String:
	return " (por %s)" % token(t) if t != "" else ""

## Una línea del registro. Vacío = no hace falta enseñarla.
static func log(t: String) -> String:
	t = t.strip_edges()
	if t.begins_with("A mano: "):
		return t.replace(" a el ", " al ")
	var by := ""
	var m := Combat.rx("^(.*?) \\(source: (.+)\\)$").search(t)
	if m:
		t = m.get_string(1)
		by = _src(m.get_string(2))
	if Combat.rx("^The game carries on from").search(t):
		return ""
	if Combat.rx("^Game resumed at").search(t):
		return "Sigue la partida guardada"
	if Combat.rx("(?i)^match score|mulligan type|^\\d+ games? .*started|game has started").search(t):
		return ""
	if Combat.rx(" from (stack|hand) onto the Battlefield$| from stack into their graveyard$|^(.+) catch connection problems| did \\d+ combat damage to .+ during the game| paid for |has lost the game$| removed from combat$|'s library is shuffled").search(t):
		return ""
	for q in LOG:
		m = Combat.rx(q[0]).search(t)
		if m:
			return (q[1] as Callable).call(m) + by
	return t + by

static func _g(m: RegExMatch, i: int) -> String:
	return m.get_string(i)

static func _n(t: String) -> String:
	return NUMS.get(t.to_lower(), t)

static func _z(t: String) -> String:
	return ZONES.get(t.strip_edges().to_lower().trim_prefix("the ").trim_prefix("their "), t)

static func _cards(n: String) -> String:
	return "una carta" if _n(n) == "1" else _n(n) + " cartas"

static func _kind(t: String) -> String:
	return COUNT.get(t.to_lower(), t)

static var LOG: Array = [
	["^TURN (\\d+) for (.+?) \\((.+)\\)$", func(m): return "— Turno %s: %s (vidas: %s)" % [_g(m, 1), _g(m, 2), _g(m, 3)]],
	["^(.+?) draws (\\w+) cards?$", func(m): return "%s roba %s" % [_g(m, 1), _cards(_g(m, 2))]],
	["^(.+?) plays (.+)$", func(m): return "%s juega %s" % [_g(m, 1), _g(m, 2)]],
	["^(.+?) casts (.+?)(?: as (.+?))?( without paying its mana costs?)?( with .+?)?(?: targeting (.+?))?(?: from (hand|graveyard|exile|exile zone|library|command|command zone))?(?: from (?:hand|graveyard|exile|exile zone|library|command|command zone))?$", func(m):
		return "%s lanza %s%s%s%s" % [_g(m, 1), _g(m, 2), "" if _g(m, 7) in ["hand", ""] else " desde " + _z(_g(m, 7)), " sin pagarlo" if _g(m, 4) != "" else (_g(m, 5).replace(" with ", " con ")), _aim(_g(m, 6))]],
	["^(.+?) activates: (.+) from (.+?)(?: targeting (.+))?$", func(m): return "%s usa %s%s" % [_g(m, 1), _g(m, 3), _aim(_g(m, 4))]],
	["^(.+?) - Ability triggers: (.+?) - (.*?)(?: targeting ([^.]+))?$", func(m): return "Se dispara %s, de %s%s" % [token(_g(m, 2)), _g(m, 1), _aim(_g(m, 4))]],
	["^Ability triggers: (.+?) - (.*?)(?: targeting ([^.]+))?$", func(m): return "Se dispara %s%s" % [token(_g(m, 1)), _aim(_g(m, 3))]],
	["^(.+?) puts (.+?) from (.+?) onto the Battlefield$", func(m): return "%s pone %s en la mesa desde %s" % [_g(m, 1), _g(m, 2), _z(_g(m, 3))]],
	["^(.+?) puts a card from (.+?) to the (top|bottom) of their library$", func(m): return "%s pone una carta %s de su biblioteca" % [_g(m, 1), "encima" if _g(m, 3) == "top" else "en el fondo"]],
	["^(.+?) puts (.+?) from (.+?) to the (top|bottom) of (?:their|his or her) library$", func(m): return "%s pone %s %s de su biblioteca" % [_g(m, 1), _g(m, 2), "encima" if _g(m, 4) == "top" else "en el fondo"]],
	["^(.+?) puts (.+?) from (.+?)  ?(?:into|to|on) (?:their|the|his or her) (hand|graveyard|command zone|library|exile zone)$", func(m): return "%s pone %s en %s" % [_g(m, 1), _g(m, 2), _z(_g(m, 4))]],
	["^(.+?) puts (.+?) from (.+?) into (?:its|their) owner's hand$", func(m): return "%s vuelve a la mano de su dueño" % token(_g(m, 2))],
	["^(.+?) puts (\\w+) (.+?) counters? on (.+?) as it enters the battlefield.*$", func(m): return "%s entra con %s de %s" % [token(_g(m, 4)), _n(_g(m, 2)), _kind(_g(m, 3))]],
	["^(.+?) puts (\\w+) (.+?) counters? on (.+?)(?:, (?:remaining|now) (-?\\d+))?$", func(m): return "%s pone %s contador%s de %s en %s" % [_g(m, 1), _n(_g(m, 2)), "" if _n(_g(m, 2)) == "1" else "es", _kind(_g(m, 3)), token(_g(m, 4))]],
	["^(.+?) removes (\\w+) (.+?) counters? from (.+?)(?:, remaining (-?\\d+))?$", func(m): return "%s quita %s contador%s de %s a %s%s" % [_g(m, 1), _n(_g(m, 2)), "" if _n(_g(m, 2)) == "1" else "es", _kind(_g(m, 3)), token(_g(m, 4)), ("; quedan " + _g(m, 5)) if _g(m, 5) != "" else ""]],
	["^(.+?) moves a face down object from (.+?) to (?:the )?exile zone$", func(m): return "%s exilia una carta boca abajo" % _g(m, 1)],
	["^(.+?) moves (.+?) from (.+?) to the exile zone$", func(m): return "%s, de %s, va al exilio" % [token(_g(m, 2)), _g(m, 1)]],
	["^(.+?) has moved (.+?) to the command zone instead of .*$", func(m): return "%s vuelve a la zona de mando de %s" % [_g(m, 2), _g(m, 1)]],
	["^(.+?) creates (?:a |an )?(.+?) Token(?: token)?s?$", func(m): return "%s crea una ficha de %s" % [_g(m, 1), _g(m, 2)]],
	["^(.+?) creates (\\w+) (.+?) Token(?: token)?s?$", func(m): return "%s crea %s fichas de %s" % [_g(m, 1), _n(_g(m, 2)), _g(m, 3)]],
	["^(.+?) loses (\\d+) life at combat from (.+)$", func(m): return "%s pierde %s por el ataque de %s" % [_g(m, 1), _life(_g(m, 2)), token(_g(m, 3))]],
	["^(.+?) loses (\\d+) life(?: from (.+))?$", func(m): return "%s pierde %s%s" % [_g(m, 1), _life(_g(m, 2)), (" por " + token(_g(m, 3))) if _g(m, 3) != "" else ""]],
	["^(.+?) gains (\\d+) life$", func(m): return "%s gana %s" % [_g(m, 1), _life(_g(m, 2))]],
	["^(.+?) pays (\\d+) life(.*)$", func(m): return "%s paga %s" % [_g(m, 1), _life(_g(m, 2))]],
	["^(.+?) deals (\\d+) damage to (.+)$", func(m): return "%s hace %s de daño a %s" % [token(_g(m, 1)), _g(m, 2), token(_g(m, 3))]],
	["^(.+?) skips (?:the )?(.+?) step$", func(m): return "%s se salta el paso de %s" % [_g(m, 1), {"Draw": "robar", "Untap": "enderezar", "Upkeep": "mantenimiento"}.get(_g(m, 2), _g(m, 2))]],
	["^(.+?) skips attack$", func(m): return "%s no ataca" % _g(m, 1)],
	["^(.+?) attacks (.+?) with (\\w+) creatures?$", func(m): return "%s ataca a %s con %s criatura%s" % [_g(m, 1), _g(m, 2), _n(_g(m, 3)), "" if _n(_g(m, 3)) == "1" else "s"]],
	["^Attacked player: (.+)$", func(m): return "Ataque a %s:" % _g(m, 1)],
	["^Attacker: (.+?) \\((-?\\d+/-?\\d+)\\) unblocked$", func(m): return "  %s (%s), sin bloquear" % [token(_g(m, 1)), _g(m, 2)]],
	["^Attacker: (.+?) \\((-?\\d+/-?\\d+)\\) blocked by (.+)$", func(m): return "  %s (%s), bloqueada por %s" % [token(_g(m, 1)), _g(m, 2), token(_g(m, 3))]],
	["^(.+?) died by (.+)$", func(m): return "Muere %s por %s" % [token(_g(m, 1)), _g(m, 2)]],
	["^(.+?) died$", func(m): return "Muere %s" % token(_g(m, 1))],
	["^(.+?) was destroyed(?: by (.+))?$", func(m): return "Se destruye %s%s" % [token(_g(m, 1)), (" por " + _g(m, 2)) if _g(m, 2) != "" else ""]],
	["^(.+?) is countered by (.+)$", func(m): return "%s contrarresta %s" % [_g(m, 2), _g(m, 1)]],
	["^(.+?) sacrificed (.+)$", func(m): return "%s sacrifica %s" % [_g(m, 1), token(_g(m, 2))]],
	["^(.+?) discards down to (\\d+) hand cards$", func(m): return "%s descarta hasta quedarse con %s cartas" % [_g(m, 1), _g(m, 2)]],
	["^(.+?) discards (.+)$", func(m): return "%s descarta %s" % [_g(m, 1), _g(m, 2)]],
	["^(.+?) reveals (.+)$", func(m): return "%s enseña %s" % [_g(m, 1), _g(m, 2)]],
	["^(.+?) searches their library$", func(m): return "%s busca en su biblioteca" % _g(m, 1)],
	["^(.+?) shuffles (\\w+) cards? into their library$", func(m): return "%s baraja %s en su biblioteca" % [_g(m, 1), _cards(_g(m, 2))]],
	["^(.+?) surveils (\\w+)$", func(m): return "%s vigila %s" % [_g(m, 1), _g(m, 2)]],
	["^(.+?) scries (\\w+)$", func(m): return "%s adivina %s" % [_g(m, 1), _g(m, 2)]],
	["^(.+?) is the monarch$", func(m): return "%s es el monarca" % _g(m, 1)],
	["^(.+?) has won the game$", func(m): return "%s ha ganado la partida" % _g(m, 1)],
	["^(.+?) lost the game due to (.+)$", func(m): return "%s pierde la partida%s" % [_g(m, 1), " por quedarse sin vidas" if _g(m, 2).contains("life") else (" por robar sin biblioteca" if _g(m, 2).contains("draw") or _g(m, 2).contains("library") else (" por daño de comandante" if _g(m, 2).contains("ommander") else ""))]],
	["^(.+?) has conceded.*$", func(m): return "%s se rinde" % _g(m, 1)],
	["^(.+?) mulligans? (?:to|down to) (\\d+) cards?$", func(m): return "%s cambia la mano (se queda con %s)" % [_g(m, 1), _g(m, 2)]],
	["^(.+?) keeps (?:hand|their hand).*$", func(m): return "%s se queda la mano" % _g(m, 1)],
	["^(.+?): (.+?) has chosen (.+)$", func(m): return "%s: %s elige %s" % [_g(m, 1), _g(m, 2), Lang.x(_g(m, 3))]],
	["^(.+?) transforms? into (.+)$", func(m): return "%s se transforma en %s" % [_g(m, 1), _g(m, 2)]],
]

static func _life(n: String) -> String:
	return "1 vida" if n == "1" else n + " vidas"

const PLAIN := {"any target": "criatura, planeswalker o jugador", "opponent": "rival", "opponents": "rivales", "player": "jugador", "creature token": "ficha de criatura", "token": "ficha", "player or planeswalker": "jugador o planeswalker", "creature or player": "criatura o jugador", "creature, planeswalker, or player": "criatura, planeswalker o jugador", "damage source": "lo que hace el daño", "mode": "una opción", "card name": "un nombre de carta", "creature type": "un tipo de criatura", "color": "un color", "number": "un número"}

## Qué se pide elegir, en español si se entiende entero.
static func what(t: String) -> String:
	var tail := ""
	var m := Combat.rx("^(.*?)( ?\\(.*\\)| ?\\[.*\\])$").search(t)   # «(selected 1 of 2)» y parecidos
	if m:
		t = m.get_string(1)
		tail = m.get_string(2).replace("selected", "llevas").replace(" of ", " de ").replace("min:", "mínimo").replace("max:", "máximo").replace("discard cost", "como coste")
	var low := Combat.rx("\\btarget ").sub(t.strip_edges().trim_suffix(".").to_lower(), "", true)
	low = Combat.rx("^(a|an|the|one) ").sub(low, "")
	var other := low.begins_with("another ") or low.begins_with("other ")
	low = low.trim_prefix("another ").trim_prefix("other ")
	var r: String = PLAIN.get(low, "")
	if r == "":
		r = Explain.noun(low)
		if r == low or r.contains("/") and not low.contains("/"):
			return t + tail
		if low.contains("cards") and r.begins_with("carta "):
			r = "cartas " + r.trim_prefix("carta ")
	return r + (" (otra distinta)" if other else "") + tail
