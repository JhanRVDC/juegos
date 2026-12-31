class_name Explain
extends RefCounted
## Explica una carta: cuándo se juega, qué hace cada línea y qué parte hace el juego.
## En español se explica con palabras propias; en los demás idiomas, con el texto en inglés.

static func es() -> bool:
	return Lang.now == "es"

static func _t(a: String, b: String) -> String:
	return a if es() else b

# ---------------------------------------------------------------- palabras clave

const WORDS := {
	"flying": ["Volar", "Solo la pueden bloquear criaturas con volar o alcance.", "Can only be blocked by creatures with flying or reach."],
	"reach": ["Alcance", "Puede bloquear criaturas con volar.", "Can block creatures with flying."],
	"haste": ["Prisa", "Puede atacar y girarse el mismo turno en que entra.", "Can attack and tap the turn it enters."],
	"trample": ["Arrollar", "Si la bloquean, el daño que sobra tras matar a la bloqueadora pasa al jugador.", "Excess combat damage goes through to the player."],
	"vigilance": ["Vigilancia", "No se gira al atacar, así que luego puede bloquear.", "Attacking doesn't cause it to tap."],
	"lifelink": ["Vínculo vital", "Ganas tantas vidas como daño haga.", "You gain life equal to the damage it deals."],
	"deathtouch": ["Toque mortal", "Cualquier daño suyo mata a la criatura que lo recibe.", "Any damage it deals to a creature destroys it."],
	"first strike": ["Dañar primero", "Hace su daño antes; si mata a la otra, no recibe el golpe.", "Deals combat damage before creatures without it."],
	"double strike": ["Dañar dos veces", "Hace su daño de combate dos veces: antes y a la vez que las demás.", "Deals both first-strike and regular damage."],
	"menace": ["Amenaza", "Para bloquearla hacen falta dos criaturas o más.", "Must be blocked by two or more creatures."],
	"hexproof": ["Antimaleficio", "Tus rivales no pueden hacerla objetivo.", "Can't be the target of opponents' spells or abilities."],
	"shroud": ["Velo", "Nadie puede hacerla objetivo, ni tú.", "Can't be the target of any spell or ability."],
	"indestructible": ["Indestructible", "No muere por daño ni por efectos que digan 'destruye'. Sí por sacrificio, exilio o resistencia 0.", "Damage and 'destroy' effects don't destroy it."],
	"defender": ["Defensor", "No puede atacar.", "Can't attack."],
	"flash": ["Destello", "La puedes lanzar en cualquier momento, como un instantáneo.", "You may cast it any time you could cast an instant."],
	"ward": ["Protección (ward)", "Si un rival la hace objetivo, tiene que pagar lo que dice o su hechizo se contrarresta.", "Opponents must pay the cost or their spell is countered."],
	"infect": ["Infectar", "Daña a las criaturas con contadores -1/-1 y a los jugadores con veneno. Con 10 de veneno se pierde.", "Deals damage as -1/-1 counters and poison counters."],
	"toxic": ["Tóxico", "Al hacer daño de combate a un jugador le da ese veneno. Con 10 se pierde.", "Combat damage to a player also gives that many poison counters."],
	"wither": ["Marchitar", "Daña a las criaturas con contadores -1/-1.", "Deals damage to creatures as -1/-1 counters."],
	"protection from": ["Protección contra", "Lo que tenga esa cualidad no puede dañarla, encantarla o equiparla, bloquearla ni hacerla objetivo.", "Can't be damaged, enchanted, equipped, blocked or targeted by that."],
	"prowess": ["Destreza", "Cada vez que lanzas un hechizo que no sea criatura, +1/+1 hasta final de turno.", "+1/+1 until end of turn whenever you cast a noncreature spell."],
	"cascade": ["Cascada", "Al lanzarla, exilias cartas de arriba hasta dar con una que no sea tierra y cueste menos: puedes lanzarla gratis.", "Exile from the top until a cheaper nonland card; you may cast it free."],
	"discover": ["Descubrir", "Exilias de arriba hasta una que no sea tierra de ese coste o menos: la lanzas gratis o te la quedas en la mano.", "Exile until a nonland card of that value or less; cast it free or put it in hand."],
	"convoke": ["Convocar", "Puedes girar criaturas tuyas para ayudar a pagar: cada una paga 1 o un maná de su color.", "Your creatures can help pay for it."],
	"delve": ["Excavar", "Cada carta que exilies de tu cementerio paga 1.", "Each card you exile from your graveyard pays for {1}."],
	"improvise": ["Improvisar", "Cada artefacto que gires paga 1.", "Your artifacts can help pay for it."],
	"affinity": ["Afinidad", "Cuesta 1 menos por cada permanente tuyo de ese tipo.", "Costs {1} less for each of those you control."],
	"evoke": ["Evocar", "Puedes pagar su coste de evocar: entra, hace su efecto de entrada y se sacrifica.", "Cast it cheaper; it's sacrificed when it enters."],
	"kicker": ["Estímulo", "Puedes pagar un coste extra al lanzarla para un efecto mayor.", "Pay an extra cost for a bigger effect."],
	"flashback": ["Retrospectiva", "La puedes lanzar desde el cementerio por ese coste; luego se exilia.", "Cast it from your graveyard for this cost, then exile it."],
	"escape": ["Escapar", "La puedes lanzar desde el cementerio pagando eso y exiliando otras cartas.", "Cast it from your graveyard by paying and exiling other cards."],
	"unearth": ["Desenterrar", "Vuelve del cementerio con prisa y se exilia al final del turno.", "Returns with haste; exile it at end of turn."],
	"overload": ["Sobrecarga", "Si pagas ese coste, afecta a todos los que encajen en vez de a un objetivo.", "Affects each instead of one target."],
	"cycling": ["Ciclo", "Pagas, la descartas y robas una carta.", "Pay and discard it to draw a card."],
	"equip": ["Equipar", "Pagas y la anexas a una criatura tuya. Solo en tu fase principal.", "Attach to a creature you control, sorcery speed."],
	"crew": ["Tripular", "Giras criaturas con esa fuerza en total y el vehículo es criatura este turno.", "Tap creatures with that total power to animate it."],
	"enchant": ["Encantar", "Se anexa a eso. Si desaparece, el aura va al cementerio.", "Attaches to that; goes to the graveyard if it leaves."],
	"scry": ["Adivinar (scry)", "Miras esas cartas de arriba y dejas cada una arriba o la mandas al fondo.", "Look at the top cards; keep them on top or put them on the bottom."],
	"surveil": ["Vigilar (surveil)", "Miras esas cartas de arriba y dejas cada una arriba o la mandas al cementerio.", "Look at the top cards; keep them on top or put them in your graveyard."],
	"mill": ["Moler", "Esas cartas de arriba de la biblioteca van al cementerio.", "Put that many cards from the library into the graveyard."],
	"proliferate": ["Proliferar", "Eliges permanentes y jugadores con contadores y cada uno recibe uno más de cada tipo que ya tenga.", "Add another counter of each kind already there."],
	"explore": ["Explorar", "Enseñas la de arriba: si es tierra, a la mano; si no, +1/+1 a la criatura y decides si la dejas o al cementerio.", "Reveal the top card: land to hand, otherwise a +1/+1 counter."],
	"connive": ["Conspirar", "Robas una y descartas una; si no era tierra, +1/+1.", "Draw then discard; if nonland, +1/+1 counter."],
	"amass": ["Amasar", "Pones esos +1/+1 en tu ficha de Ejército; si no tienes, creas una 0/0 antes.", "Put +1/+1 counters on your Army, creating a 0/0 first if needed."],
	"investigate": ["Investigar", "Creas una ficha de Pista: pagas 2, la sacrificas y robas una.", "Create a Clue token."],
	"treasure": ["Tesoro", "Artefacto que giras y sacrificas para un maná de cualquier color.", "Tap and sacrifice for one mana of any color."],
	"food": ["Comida", "Pagas 2, la giras y sacrificas: ganas 3 vidas.", "{2}, tap, sacrifice: gain 3 life."],
	"clue": ["Pista", "Pagas 2 y la sacrificas: robas una carta.", "{2}, sacrifice: draw a card."],
	"goad": ["Provocar (goad)", "Hasta tu próximo turno esa criatura tiene que atacar, y a otro jugador si puede.", "It must attack, and attack someone else if able."],
	"monarch": ["Monarca", "Robas una carta extra en tu paso final. Quien te haga daño de combate te quita el título.", "Draw an extra card at your end step; combat damage steals it."],
	"initiative": ["La iniciativa", "Te adentras en la Undercity al cogerla y en cada mantenimiento tuyo. Quien te haga daño de combate te la quita.", "Venture into the Undercity; combat damage steals it."],
	"the ring tempts you": ["El Anillo te tienta", "Eliges a tu Portador del Anillo, que va ganando ventajas cada vez que te tienta.", "Choose your Ring-bearer; it gets better each time."],
	"fight": ["Luchar", "Cada una hace a la otra daño igual a su fuerza.", "Each deals damage equal to its power to the other."],
	"extort": ["Extorsionar", "Al lanzar un hechizo puedes pagar 1: cada rival pierde 1 vida y tú ganas lo perdido.", "Pay {W/B} when you cast: drain 1 from each opponent."],
	"persist": ["Persistir", "Si muere sin contadores -1/-1, vuelve con uno.", "Returns with a -1/-1 counter if it had none."],
	"undying": ["Imperecedero", "Si muere sin contadores +1/+1, vuelve con uno.", "Returns with a +1/+1 counter if it had none."],
	"annihilator": ["Aniquilador", "Cuando ataca, el defensor sacrifica ese número de permanentes.", "Defending player sacrifices that many permanents."],
	"myriad": ["Miríada", "Al atacar crea una copia atacando a cada otro rival; se exilian al acabar el combate.", "Attacking copies for each other opponent."],
	"exalted": ["Exaltado", "Si atacas con una sola criatura, +1/+1 por cada exaltado.", "+1/+1 to a creature attacking alone."],
	"adapt": ["Adaptarse", "Si no tiene contadores +1/+1, pones ese número.", "If it has no +1/+1 counters, put that many."],
	"monstrosity": ["Monstruosidad", "Una sola vez: pones esos +1/+1 y se vuelve monstruosa.", "Once: put that many +1/+1 counters."],
	"morph": ["Metamorfosis", "La puedes jugar boca abajo por 3 como 2/2 y darle la vuelta pagando su coste.", "Cast face down as a 2/2 for {3}."],
	"suspend": ["Suspender", "La exilias con contadores de tiempo; quitas uno por turno y al acabar se lanza gratis.", "Exile with time counters; cast free when the last is removed."],
	"foretell": ["Predecir", "Pagas 2 para exiliarla boca abajo y otro turno la lanzas por su coste de predecir.", "Exile face down for {2}; cast later for less."],
	"storm": ["Tormenta", "Se copia una vez por cada hechizo lanzado antes este turno.", "Copy it for each spell cast before it this turn."],
	"populate": ["Poblar", "Creas una copia de una ficha de criatura tuya.", "Copy a creature token you control."],
	"landfall": ["Aterrizaje", "Salta cada vez que entra una tierra tuya.", "Triggers whenever a land you control enters."],
	"magecraft": ["Magia", "Salta al lanzar o copiar un instantáneo o conjuro.", "Triggers when you cast or copy an instant or sorcery."],
	"eminence": ["Eminencia", "Funciona también desde la zona de mando.", "Works from the command zone too."],
	"partner": ["Compañero", "Puedes llevar dos comandantes si los dos tienen compañero.", "You can have two commanders with partner."],
	"changeling": ["Cambiante", "Es de todos los tipos de criatura a la vez.", "It's every creature type."],
	"regenerate": ["Regenerar", "La próxima vez que fuera a morir este turno, se gira y sobrevive.", "Next time it would be destroyed, tap it instead."],
	"phases out": ["Salir de fase", "Es como si no existiera hasta el próximo turno de su dueño. No cuenta como irse ni como entrar.", "Treated as if it doesn't exist until its controller's next turn."],
	"experience counter": ["Contadores de experiencia", "Los tienes tú, no la carta: se quedan aunque ella muera.", "You keep them even if the card dies."],
	"sacrifice": ["Sacrificar", "Lo mandas tú al cementerio. No es destruir: indestructible no lo evita.", "Put your own permanent into the graveyard; indestructible doesn't stop it."],
	"dredge": ["Dragar", "En vez de robar, mueles ese número y la devuelves del cementerio a la mano.", "Instead of drawing, mill and return it to hand."],
	"rebound": ["Rebote", "Si la lanzas desde la mano, la vuelves a lanzar gratis en tu próximo mantenimiento.", "Cast it again free next upkeep."],
	"shadow": ["Sombra", "Solo bloquea y la bloquean criaturas con sombra.", "Can only block or be blocked by creatures with shadow."],
	"riot": ["Riot", "Al entrar eliges: contador +1/+1 o prisa.", "Enters with your choice of a +1/+1 counter or haste."],
	"skulk": ["Escabullirse", "No la pueden bloquear criaturas de más fuerza que ella.", "Can't be blocked by creatures with greater power."],
	"firebending": ["Fuego control", "Al atacar da ese maná rojo, que dura hasta el final del combate.", "Adds that much {R} when it attacks."],
	"ninjutsu": ["Ninjutsu", "Pagas y devuelves a la mano una atacante sin bloquear: esta entra atacando en su lugar.", "Swap it in for an unblocked attacker."],
	"mobilize": ["Movilizar", "Al atacar crea ese número de guerreros 1/1 atacando, que se sacrifican al final.", "Creates attacking 1/1 Warriors for the turn."],
	"living weapon": ["Arma viviente", "Al entrar crea un Germen 0/0 y se le anexa.", "Creates a 0/0 Germ and attaches."],
	"undaunted": ["Impávido", "Cuesta 1 menos por cada rival.", "Costs {1} less for each opponent."],
	"legendary": ["Legendaria", "Solo puedes tener una con ese nombre: si entra otra, eliges una y la otra va al cementerio.", "You can only control one with that name."],
}

## Las que salen en la carta, para el apartado de palabras.
static func words(c: Dictionary) -> Array:
	var tx := Combat.text(c)
	var bare := Combat.rx("\\([^)]*\\)").sub(tx, "", true)
	var o: Array = []
	for k in WORDS:
		if k == "legendary":
			if Watch._types(c).contains("Legendary"):
				o.append(WORDS[k])
			continue
		var hit := Combat.rx("\\b" + k + "(?:s|d|ed|es|ing)?\\b").search(bare) != null
		if hit:
			o.append(WORDS[k])
	return o.map(func(w): return [w[0], w[1]] if es() else [_en(w), w[2]])

static func _en(w: Array) -> String:
	for k in WORDS:
		if WORDS[k] == w:
			return k.capitalize()
	return w[0]

# ---------------------------------------------------------------- traducir trozos

const TYPES := {"creature": ["criatura", 1], "artifact": ["artefacto", 0], "enchantment": ["encantamiento", 0], "land": ["tierra", 1], "planeswalker": ["planeswalker", 0], "permanent": ["permanente", 0], "instant": ["instantáneo", 0], "sorcery": ["conjuro", 0], "equipment": ["equipo", 0], "aura": ["aura", 1], "vehicle": ["vehículo", 0], "token": ["ficha", 1], "card": ["carta", 1], "spell": ["hechizo", 0], "ability": ["habilidad", 1], "treasure": ["tesoro", 0], "food": ["comida", 1], "clue": ["pista", 1], "battle": ["batalla", 1], "saga": ["saga", 1], "player": ["jugador", 0], "commander": ["comandante", 0],
	"island": ["isla", 1], "forest": ["bosque", 0], "swamp": ["pantano", 0], "mountain": ["montaña", 1], "plains": ["llanura", 1]}
const NUMS := {"a": "un", "an": "un", "one": "un", "two": "dos", "three": "tres", "four": "cuatro", "five": "cinco", "six": "seis", "seven": "siete", "eight": "ocho", "nine": "nueve", "ten": "diez", "x": "X", "that many": "ese número de", "that much": "esa cantidad de", "any number of": "las que quieras de", "a number of": "varias", "all": "todas las"}

static func num(w: String, fem := true) -> String:
	w = w.strip_edges()
	if w in ["a", "an", "one", ""]:
		return "una" if fem else "un"
	return NUMS.get(w, w)

static func who(w: String) -> String:
	return {"each opponent": "cada rival", "each player": "cada jugador", "target player": "el jugador que elijas", "target opponent": "el rival que elijas", "that player": "ese jugador", "that opponent": "ese rival", "defending player": "quien defiende", "its controller": "su controlador", "any target": "el jugador o la criatura que elijas", "they": "ese jugador"}.get(w.strip_edges(), "tú")

static func _plural(w: String) -> String:
	if w.contains(" "):
		return _plural(w.get_slice(" ", 0)) + w.substr(w.find(" "))
	return w + ("s" if w[-1] in "aeiouáéíóú" else ("" if w == "planeswalker" else "es"))

const FEM := ["criatura", "tierra", "aura", "ficha", "carta", "habilidad", "comida", "pista", "batalla", "saga", "isla", "montaña", "llanura"]

static func _fem(w: String) -> bool:
	return w.get_slice(" ", 0) in FEM

## "legendaria" -> "legendario" / "legendarias"
static func _agree(adj: String, fem: bool, many: bool) -> String:
	var o := ""
	for w in adj.split(" ", false):
		if w in ["legendaria", "básica", "girada", "enderezada", "bloqueadora", "incolora", "histórica", "blanca", "negra", "roja"]:
			if not fem:
				w = w.trim_suffix("a") + ("o" if w != "bloqueadora" else "")
			if many:
				w = _plural(w)
		elif many and w in ["atacante", "multicolor", "azul", "verde"]:
			w = _plural(w)
		o += " " + w
	return o

## "up to two target creatures an opponent controls" -> "hasta dos criaturas de un rival, las que elijas"
static func noun(t: String) -> String:
	t = t.strip_edges().trim_suffix(",")
	if t in ["~", "it", "this card"]:
		return "esta carta"
	if t in ["that creature", "that permanent", "that card", "them", "those creatures", "those cards"]:
		return "lo elegido"
	if t == "equipped creature":
		return "la criatura equipada"
	if t in ["enchanted creature", "enchanted permanent", "enchanted land"]:
		return "lo que encanta"
	if t in ["any target", "any other target", "each opponent", "each player", "that player", "target player", "target opponent", "defending player"]:
		return who(t.replace("any other", "any"))
	var tail := ""
	for q in [[" an opponent controls", " de un rival"], [" your opponents control", " de tus rivales"], [" you don't control", " que no sea tuya"], [" you control", " de las tuyas"], [" that player controls", " de ese jugador"], [" they control", " suyas"], [" from your graveyard", " de tu cementerio"], [" in your graveyard", " de tu cementerio"], [" from a graveyard", " de cualquier cementerio"], [" you own", " de tu propiedad"]]:
		if t.contains(q[0]):
			tail += q[1]
			t = t.replace(q[0], "")
	var m := Combat.rx(" with mana value (\\d+|x) or (less|greater)").search(t)
	if m:
		tail += " de valor de maná %s o %s" % [m.get_string(1).to_upper(), "menos" if m.get_string(2) == "less" else "más"]
		t = t.replace(m.get_string(0), "")
	m = Combat.rx(" with (power|toughness) (\\d+) or (less|greater)").search(t)
	if m:
		tail += " de %s %s o %s" % ["fuerza" if m.get_string(1) == "power" else "resistencia", m.get_string(2), "menos" if m.get_string(3) == "less" else "más"]
		t = t.replace(m.get_string(0), "")
	m = Combat.rx(" with(out)? ([a-z ]+)$").search(t)
	if m:
		var kw := m.get_string(2)
		tail += (" sin " if m.get_string(1) != "" else " con ") + (WORDS[kw][0].to_lower() if WORDS.has(kw) else kw)
		t = t.replace(m.get_string(0), "")
	var picks := t.contains("target")
	var qty := ""
	m = Combat.rx("^(?:each of )?(up to )?(one or two|one|two|three|four|five|x|any number of|\\d+) ").search(t)
	if m:
		qty = ("hasta " if m.get_string(1) != "" else "") + {"one or two": "una o dos", "any number of": "las que quieras de"}.get(m.get_string(2), num(m.get_string(2)))
		t = t.substr(m.get_end())
	var many: bool = qty != "" and not qty.ends_with(" una") and qty != "una"
	var each := t.begins_with("each ") or t.begins_with("all ") or t.begins_with("other ") and not picks
	var names: Array = []
	var adj := ""
	var rest: Array = []
	for w in t.replace(",", "").split(" ", false):
		var one := More.one(w)
		if w in ["target", "a", "an", "each", "all", "the", "of", "and", "or", "and/or", "your", "choice"]:
			continue
		elif w in ["other", "another"]:
			adj += " (otra que no sea esta)" if w == "another" else " (menos esta)"
		elif w.begins_with("non") and TYPES.has(w.substr(3)):
			adj += " que no sea " + str(TYPES[w.substr(3)][0])
		elif TYPES.has(one):
			names.append(TYPES[one][0])
		elif w in ["legendary", "basic", "nonbasic", "tapped", "untapped", "attacking", "blocking", "colorless", "multicolored", "historic"]:
			adj += " " + {"legendary": "legendaria", "basic": "básica", "nonbasic": "no básica", "tapped": "girada", "untapped": "enderezada", "attacking": "atacante", "blocking": "bloqueadora", "colorless": "incolora", "multicolored": "multicolor", "historic": "histórica"}[w]
		elif Watch.COLORS.has(w):
			adj += " " + {"white": "blanca", "blue": "azul", "black": "negra", "red": "roja", "green": "verde"}[w]
		else:
			rest.append(Kin.shown(one))
	if names.has("carta") and names.size() > 1:
		names.erase("carta")
		names = ["carta de " + " o ".join(names)]
	if names.is_empty() and rest.is_empty():
		return t
	if rest.size() > 0:
		names = (names if names.size() > 0 else ["criatura"]).slice(0, 1)
		adj = " " + "/".join(rest) + adj
	var fem := _fem(names[0])
	if each or many:
		names = names.map(func(x): return _plural(x))
	adj = _agree(adj.replace(" (otra que no sea esta)", "").replace(" (menos esta)", ""), fem, each or many) + (" (que no sea esta)" if adj.contains("(") and not adj.contains("menos") else (" (menos esta)" if adj.contains("menos") else ""))
	var n := " o ".join(names)
	var own := tail.contains(" de las tuyas")
	tail = tail.replace(" de las tuyas", "")
	if each:
		return (("todas tus " if fem else "todos tus ") if own else ("todas las " if fem else "todos los ")) + n + adj + tail
	if own:
		adj += ((" tuya" if fem else " tuyo") + ("s" if many else ""))
	if qty != "":
		if not fem:
			qty = {"una": "un", "hasta una": "hasta un", "una o dos": "uno o dos", "las que quieras de": "los que quieras de"}.get(qty, qty)
		return qty + " " + n + adj + tail + (" que elijas" if picks else "")
	return (("la " if fem else "el ") if picks else "") + n + adj + tail + (" que elijas" if picks else "")

## Con "un" o "una" delante, salvo que ya lleve algo.
static func a(t: String) -> String:
	var n := noun(t)
	return n if n.get_slice(" ", 0) in ["el", "la", "todos", "todas", "esta", "lo", "hasta", "un", "una", "dos", "tres", "cada", "ese"] or n == t else ("una " if _fem(n) else "un ") + n

## Todas las que encajen, diga "each" o no.
static func every(t: String) -> String:
	t = t.strip_edges()
	return noun(t if t.contains("target") or t in ["~", "it"] or Combat.rx("^(each|all|that|those|them|equipped|enchanted|up to|one|two) ?").search(t) else "all " + t)

static func _x(w: String, xt: String, c: Dictionary) -> String:
	if not w.contains("x"):
		return w
	return w.to_upper()

static func _kws(t: String) -> String:
	return ", ".join(More.kws(t).map(func(k): return str(WORDS[k][0]).to_lower() if WORDS.has(k) else k))

## Un paso del efecto en una frase.
static func step(s: Dictionary, p: Dictionary, c: Dictionary) -> String:
	var raw: String = str(p.eff).substr(s.a, s.b - s.a).strip_edges()
	if s.k == "spec":
		for q in Resolver.SPEC:
			if q[0] == s.m[1]:
				return q[2] if es() else "the game handles this part"
	if s.k == "dly":
		var d: Array = Resolver.delays[int(s.m[1])]
		if not es():
			return "at the beginning of %s: %s" % [d[0], d[1]]
		var pay := Combat.rx("^pay (.+?)\\. if").search(d[1])
		return {"the next end step": "al empezar el próximo paso final", "your next end step": "al empezar tu próximo paso final", "end of combat": "al acabar el combate"}.get(d[0], "en el próximo mantenimiento" if d[0].contains("upkeep") else "en la próxima fase principal") + ": " + ("pagas %s o pierdes la partida" % pay.get_string(1).to_upper() if pay else "; ".join(_steps(d[1], c)).to_lower().trim_suffix("."))
	if not es():
		return raw.left(1).to_upper() + raw.substr(1)
	var m: PackedStringArray = s.m
	var g := func(i: int) -> String: return m[i] if m.size() > i else ""
	var may := "puedes " if raw.begins_with("you may") or raw.begins_with("may") else ""
	var x := func(w: String) -> String: return _x(num(w), p.x, c)
	var subj := func(w: String, yo: String, otro: String) -> String: return yo if w.strip_edges() in ["", "you"] else who(w) + " " + otro
	match s.k:
		"draw": return subj.call(g.call(1), "robas", "roba") + " " + x.call(g.call(2)) + (" carta" if num(g.call(2)) in ["una", "1"] else " cartas") + (" por cada " + noun(g.call(3)) if g.call(3) != "" else "")
		"drawx": return subj.call(g.call(1), "robas", "roba") + " tantas cartas como: " + amount(g.call(2), c)
		"discard": return subj.call(g.call(1), "descartas", "descarta") + " " + x.call(g.call(2)) + (" carta" if num(g.call(2)) in ["una", "1"] else " cartas")
		"discardx": return "descartas tantas cartas como: " + amount(g.call(1), c)
		"mill": return subj.call(g.call(1), "mueles", "muele") + " " + x.call(g.call(2)) + " (de la biblioteca al cementerio)"
		"gain": return subj.call(g.call(1), "ganas", "gana") + " " + x.call(g.call(2)) + (" vida" if num(g.call(2)) in ["una", "1"] else " vidas") + (" por cada " + noun(g.call(3)) if g.call(3) != "" else "")
		"lose": return subj.call(g.call(1), "pierdes", "pierde") + " " + x.call(g.call(2)) + (" vida" if num(g.call(2)) in ["una", "1"] else " vidas") + (" por cada " + noun(g.call(3)) if g.call(3) != "" else "")
		"gainx": return subj.call(g.call(1), "ganas", "gana") + " tantas vidas como: " + amount(m[m.size() - 1], c)
		"losex": return subj.call(g.call(1), "pierdes", "pierde") + " tantas vidas como: " + amount(m[m.size() - 1], c)
		"half": return subj.call(g.call(1), "pierdes", "pierde") + " la mitad de sus vidas"
		"damage": return "hace " + x.call(g.call(1)) + " de daño a " + noun(g.call(2))
		"damagex", "damageto": return "hace daño a %s, tanto como: %s" % [noun(g.call(2) if s.k == "damagex" else g.call(1)), amount(g.call(1) if s.k == "damagex" else g.call(2), c)]
		"split": return "reparte %s de daño entre los objetivos que elijas" % x.call(g.call(1))
		"scry": return "scry %s: miras las de arriba y dejas cada una arriba o al fondo" % x.call(g.call(1))
		"surveil": return "surveil %s: miras las de arriba y dejas cada una arriba o al cementerio" % x.call(g.call(1))
		"look": return "miras las de arriba de tu biblioteca"
		"token": return "creas " + x.call(g.call(1)) + " ficha%s: " % ("" if num(g.call(1)) == "una" else "s") + tok(g.call(2)) + (" con " + _kws(g.call(3)) if _kws(g.call(3)) != "" else "") + (" por cada " + noun(g.call(4)) if g.call(4) != "" else "") + (", tantas como: " + amount(g.call(5), c) if g.call(5) != "" else "")
		"theirs": return "su controlador crea " + num(g.call(1)) + " ficha: " + tok(g.call(2))
		"copy": return "creas una ficha que es copia de " + noun(g.call(2))
		"populate": return "creas una copia de una ficha de criatura tuya"
		"count":
			return "pones %s contador%s %s en %s" % [("un" if num(g.call(1)) == "una" else x.call(g.call(1))), "" if num(g.call(1)) == "una" else "es", Resolver.KINDS.get(g.call(2), g.call(2)), noun(g.call(3))] + (" por cada " + noun(g.call(4)) if g.call(4) != "" else "") + (", tantos como: " + amount(g.call(5), c) if g.call(5) != "" else "")
		"uncount": return "quitas contadores de " + noun(g.call(3))
		"double": return "doblas los contadores de " + noun(g.call(1))
		"doublep": return "doblas la fuerza%s de %s hasta final de turno" % [" y la resistencia" if raw.contains("toughness") else "", noun((g.call(1) + g.call(2)).trim_suffix("'s"))]
		"grow": return {"monstrosity": "monstruosidad", "adapt": "adaptarse", "bolster": "reforzar", "support": "apoyar"}.get(g.call(1), g.call(1)) + " %s: contadores +1/+1" % x.call(g.call(2))
		"prolif": return "proliferas: uno más de cada contador que ya haya"
		"pump", "pumpq": return "%s recibe %s/%s hasta final de turno" % [noun(g.call(1)), _x(g.call(2), p.x, c), g.call(3).to_upper()] + (" y gana " + _kws(g.call(4)) if s.k == "pump" and _kws(g.call(4)) != "" else "") + (" y gana una habilidad" if s.k == "pumpq" else "")
		"pumpall": return "%s reciben %s/%s hasta final de turno" % [every(g.call(1)), _x(g.call(3), p.x, c), g.call(4).to_upper()] + (" y ganan " + _kws(g.call(2) + " " + g.call(5)) if _kws(g.call(2) + " " + g.call(5)) != "" else "")
		"mass":
			var kw := _kws(g.call(2) + " " + g.call(5))
			return every(g.call(1)) + (" reciben %s/%s" % [_x(g.call(3), p.x, c), g.call(4).to_upper()] if g.call(3) != "" else "") + ((" y" if g.call(3) != "" else "") + " ganan " + kw if kw != "" else "") + " hasta final de turno"
		"shrink": return "%s: %s/%s hasta final de turno (si se queda a 0 de resistencia, muere)" % [every(g.call(1)), g.call(2).to_upper(), _x(g.call(3), p.x, c)]
		"give", "hastelast": return "%s gana %s" % [noun(g.call(1)) if s.k == "give" else "lo que acaba de entrar", _kws(g.call(2) if s.k == "give" else g.call(1))]
		"base": return "%s pasa a ser %s/%s de base" % [noun(g.call(1)), g.call(2).to_upper(), g.call(3).to_upper()]
		"zap", "all":
			var v: String = {"destroy": "destruyes", "exile": "exilias", "gain control of": "te quedas con", "return": "devuelves", "tap": "giras", "untap": "enderezas"}.get(g.call(1), g.call(1))
			var to := ""
			if g.call(1) == "return":
				to = " a la mesa" if raw.contains("battlefield") else (" a tu mano" if raw.contains("your hand") else " a la mano de su dueño")
			return v + " " + (noun(g.call(2)) if s.k == "zap" else noun("all " + g.call(2))) + to
		"wipe": return ("destruyes" if g.call(1) == "destroy" else "exilias") + " todas las criaturas"
		"that": return {"destroy": "destruyes", "sacrifice": "sacrificas", "exile": "exilias", "return": "devuelves a la mano", "tap": "giras", "untap": "enderezas"}.get(g.call(1), "") + " " + noun(g.call(2))
		"blink": return "exilias %s y vuelve a la mesa%s: cuenta como recién entrada" % [noun(g.call(1)), " en el próximo paso final" if g.call(3) != "" else ""]
		"back": return ("la carta elegida vuelve " if g.call(1) == "it" and str(p.eff).begins_with("choose") else "esta carta vuelve ") + ("a la mesa" if raw.contains("battlefield") else "a la mano")
		"regrow": return may + "recuperas %s %s del cementerio: %s" % [x.call(g.call(1).replace("up to ", "")), noun(g.call(2) + "card"), place(g.call(3))]
		"raise": return "pones en tu mesa %s de cualquier cementerio" % noun("target " + g.call(1) + "card")
		"lastto": return "lo elegido va " + place(g.call(2))
		"topyard": return "pones una carta de tu cementerio encima de tu biblioteca"
		"own": return "devuelves a la mano de su dueño %s %s tuya" % [num(g.call(1)), noun(g.call(2))]
		"fetch", "search":
			var q := g.call(1) as String
			var kind: String = (g.call(2) if s.k == "fetch" else g.call(1)) + ("card" if s.k == "fetch" else "")
			var qn := num(q.replace("up to ", "")) if s.k == "fetch" else "una"
			var w := "buscas en tu biblioteca " + ("hasta " if q.contains("up to") else "") + (a(kind) if qn == "una" else qn + " " + noun("all " + kind).trim_prefix("todas las ").trim_prefix("todos los "))
			if raw.contains("one onto the battlefield tapped and the other"):
				return w + ": una entra girada y la otra va a tu mano. Luego barajas"
			if raw.contains("on top"):
				return w + ", barajas y la pones arriba del todo"
			return w + (": va " + place(g.call(4)) if s.k == "fetch" and g.call(4) != "" else "") + ". Luego barajas"
		"dig": return "miras las %s de arriba, te quedas %s%s y el resto va %s" % [num(g.call(1)), num(g.call(3).replace("up to ", "")), " " + noun(g.call(2) + g.call(4) + g.call(5) + "card") if (g.call(2) + g.call(4) + g.call(5)) != "" else "", place(g.call(7)) if g.call(7) != "" else "donde diga"]
		"until": return "pasas cartas de arriba hasta que salga %s; esa %s y el resto va %s" % [noun(g.call(1) + "card"), "la puedes lanzar gratis" if g.call(3).begins_with("without") else "va " + place(g.call(3)), place(g.call(4)) if g.call(4) != "" else "al fondo"]
		"topcard": return "enseñas la carta de arriba y va a tu mano"
		"topif": return "miras la de arriba: si es %s, va %s" % [noun(g.call(1) + "card"), place(g.call(3))] + ("; si no, " + place(g.call(4)) if g.call(4) != "" else "")
		"top", "extop": return "se exilia" + ("n %s cartas" % num(g.call(2)) if g.call(1) == "" else " la carta") + " de arriba" + (" de la biblioteca de " + who(g.call(3).replace("'s", "")) if s.k == "extop" else " de tu biblioteca")
		"play": return "puedes jugar lo exiliado durante el tiempo que diga la carta"
		"hand": return "puedes poner en la mesa, sin pagarla, " + noun(g.call(1) + "card") + " de tu mano"
		"handex": return "exilias %s de tu mano" % noun(g.call(1) + "card")
		"handlib": return "pones %s de tu mano en la biblioteca" % num(g.call(1))
		"back2": return "miras las %s de arriba y las recolocas en el orden que quieras" % num(g.call(1))
		"wheel": return subj.call(g.call(1), "descartas", "descarta") + " toda la mano" + (" y roba otras" if raw.contains("draw") else "")
		"reshuffle": return "barajas eso en tu biblioteca"
		"sac":
			if g.call(2) in ["~", "it"]:
				return "sacrificas esta carta"
			return may + subj.call(g.call(1), "sacrificas", "sacrifica") + " " + sacn(g.call(2), g.call(3))
		"cost": return "puedes pagar " + g.call(1).to_upper().replace("LIFE", "vidas")
		"ifdo": return "SI LO HACES:"
		"ifnot": return "SI NO:"
		"cond": return "SOLO SI " + cond(g.call(1)) + ":"
		"foreach": return "por cada rival:"
		"stop": return "contrarrestas un hechizo de la pila: no hace nada y va al cementerio"
		"copyspell": return "copias ese hechizo; puedes cambiar los objetivos de la copia"
		"connive": return "conspira: robas una y descartas una; si no era tierra, +1/+1"
		"explore": return noun(g.call(1)) + " explora"
		"amass": return "amasas %s: contadores +1/+1 en tu Ejército" % x.call(g.call(1))
		"clue": return "investigas: creas una Pista"
		"discover": return "descubres %s: lanzas gratis o te quedas lo que salga" % g.call(1).to_upper()
		"cascade": return "cascada: lanzas gratis la primera carta más barata que salga"
		"monarch": return "eres el monarca"
		"energy": return "ganas energía"
		"exp": return "ganas %s contador de experiencia" % ("un" if num(g.call(1)) == "una" else x.call(g.call(1)))
		"fight": return "%s lucha con %s" % [noun(g.call(1)), noun(g.call(3))]
		"goad": return "provocas a %s: tiene que atacar, y a otro si puede" % noun(g.call(1))
		"fasten", "fastenit": return "se anexa a " + noun(g.call(1) if s.k == "fasten" else g.call(2))
		"mana": return "da maná: " + Combat.rx("adds? ").sub(raw, "").to_upper().replace("ONE MANA OF ANY COLOR", "uno de cualquier color").replace("MANA OF ANY ONE COLOR", "de un mismo color")
		"untap": return "enderezas " + noun(g.call(1))
		"untapn": return "enderezas hasta %s %s" % [num(g.call(1)), noun(g.call(2))]
		"tapme": return "se gira"
		"flip": return "se da la vuelta: pasa a su otra cara"
		"turn": return "juegas otro turno después de este"
		"phase": return "tienes " + ("un combate" if raw.contains("combat") else "una fase") + " de más este turno"
		"upkeeps": return "tienes tantos mantenimientos extra como daño haya hecho; en cada uno saltan tus triggers de mantenimiento"
		"rolls": return "tiras los dados"
		"coin": return "lanzas una moneda"
		"mark": return "eliges " + a(g.call(1)).replace(" que elijas", "")
		"self": return "esta carta " + ("se exilia" if raw.begins_with("exile") else "vuelve a la biblioteca")
		"later": return "más adelante: " + raw
		"watcht": return told(raw)
		"millx": return who(g.call(1)) + " muele tantas cartas como: " + amount(g.call(2), c)
		"note": return told(raw)
		"other": return who(g.call(1)).replace("tú", "su dueño") + ("" if not g.call(1).begins_with("you and") else " y tú") + ", con sus cartas: " + "; ".join(_steps(g.call(2), c)).to_lower().trim_suffix(".") if s.k == "other" else ""
		"phaseout": return a(g.call(1)) + " sale de fase: es como si no existiera hasta el próximo turno de su dueño"
		"evade": return a(g.call(1)) + " no se puede bloquear este turno"
		"noblock": return a(g.call(1)) + " no puede bloquear este turno"
		"ban": return {"your opponents": "tus rivales", "each opponent": "tus rivales", "players": "nadie"}.get(g.call(1), who(g.call(1))) + " no puede lanzar hechizos" + (" de ese tipo" if g.call(2) != "" else "") + " este turno"
		"sure": return "este turno no se te puede contrarrestar"
		"flashy": return "este turno puedes lanzar en cualquier momento"
		"nomax": return "no descartas por tener más de 7 cartas en la mano"
		"poison": return who(g.call(1)) + " recibe %s de veneno (con 10 se pierde)" % num(g.call(2), false)
		"peekhand": return "miras la mano de " + who(g.call(1) if g.call(1) != "" else g.call(2))
		"emblem": return "consigues un emblema, que se queda toda la partida: «" + g.call(1).replace("\"", "") + "»"
		"ring": return "el Anillo te tienta: eliges quién lo lleva y gana la siguiente ventaja"
		"handover": return "le das el control de esta carta a " + {"an opponent": "un rival"}.get(g.call(1), who(g.call(1)))
		"selfput": return "la pones en la mesa desde la mano"
		"again": return "puedes repetirlo las veces que quieras"
		"become": return "esta carta pasa a ser una copia de " + a(g.call(2))
		"livingdeath": return "cada jugador cambia sus criaturas de la mesa por las de su cementerio"
		"cmdhand": return "tu comandante va de la zona de mando a la mano"
	return raw

static func sacn(q: String, w: String) -> String:
	w = w if w.strip_edges() != "" else "creature"
	var n := noun(w)
	if q.strip_edges() in ["a", "an", "one", "another", ""]:
		return ("otra " if _fem(n) else "otro ") + n if q.contains("another") else a(w)
	return num(q) + " " + noun("all " + w).trim_prefix("todas las ").trim_prefix("todos los ")

static func place(t: String) -> String:
	if t.contains("hand"):
		return "a tu mano"
	if t.contains("battlefield"):
		return "a la mesa" + (", girada" if t.contains("tapped") else "")
	if t.contains("graveyard"):
		return "al cementerio"
	if t.contains("bottom"):
		return "al fondo de la biblioteca"
	return "arriba de la biblioteca"

static func tok(t: String) -> String:
	var m := Combat.rx("(\\d+|x)/(\\d+|x)").search(t)
	var o := (m.get_string(0).to_upper() + " ") if m else ""
	if t.contains("tapped"):
		o += "girada "
	var rest := Combat.rx("(\\d+/\\d+|x/x|\\b(white|blue|black|red|green|colorless|and|artifact|creature|tapped|legendary|enchantment|attacking)\\b)").sub(t, "", true).strip_edges()
	return o + " ".join(Array(rest.split(" ", false)).map(func(w): return {"treasure": "Tesoro", "food": "Comida", "clue": "Pista", "blood": "Sangre", "map": "Mapa"}.get(w, Kin.shown(w))))

## "the number of creatures you control" -> "las criaturas que tienes (ahora 4)"
static func amount(t: String, c: Dictionary) -> String:
	var v := More.value(t, c)
	var now := " (ahora %d)" % v if v >= 0 else ""
	var s := t.strip_edges()
	var m := Combat.rx("^the number of (.+?) you control$").search(s)
	if m:
		return "tus " + noun("all " + m.get_string(1)).trim_prefix("todas las ").trim_prefix("todos los ") + now
	m = Combat.rx("^the number of (.+? (?:your opponents control|on the battlefield|an opponent controls|that player controls))$").search(s)
	if m:
		return noun("all " + m.get_string(1).replace(" on the battlefield", "")) + (" de la mesa" if s.contains("on the battlefield") else "") + now
	for q in [["its power", "su fuerza"], ["~'s power", "la fuerza de esta carta"], ["its toughness", "su resistencia"], ["~'s toughness", "la resistencia de esta carta"], ["its mana value", "su valor de maná"], ["your life total", "tus vidas"], ["the number of cards in your hand", "las cartas de tu mano"], ["the number of opponents you have", "los rivales que tienes"], ["that creature's power", "la fuerza de esa criatura"], ["that creature's toughness", "la resistencia de esa criatura"]]:
		if s == q[0]:
			return q[1] + (now if not s.begins_with("its ") and not s.begins_with("that ") else "")
	m = Combat.rx("^the (?:total )?number of (.*?)cards in your graveyard$").search(s)
	if m:
		return "las cartas " + ("" if m.get_string(1) == "" else "de " + noun(m.get_string(1)) + " ") + "de tu cementerio" + now
	m = Combat.rx("^the (total|greatest) (power|toughness) (?:among|of) ").search(s)
	if m:
		return ("la suma de " if m.get_string(1) == "total" else "la mayor ") + ("fuerza" if m.get_string(2) == "power" else "resistencia") + " de tus criaturas" + now
	m = Combat.rx("^your devotion to ([a-z]+)$").search(s)
	if m:
		return "los símbolos de ese color en los costes de tus permanentes" + now
	return s + now

static func cond(t: String) -> String:
	var h = Watch.known(t)
	var now := "" if h == null else (" (ahora sí)" if h else " (ahora no)")
	var m := Combat.rx("^you control (an?|one|two|three|four|five|six|seven|eight|nine|ten) or more (.+)$").search(t)
	if m:
		return "tienes %s o más %s" % [num(m.get_string(1)), noun("all " + m.get_string(2)).trim_prefix("todas las ").trim_prefix("todos los ")] + now
	m = Combat.rx("^you control (an? .+)$").search(t)
	if m:
		return "tienes " + noun(m.get_string(1)) + now
	for q in [["you gained life this turn", "has ganado vidas este turno"], ["a creature died this turn", "ha muerto una criatura este turno"], ["you rolled 6 or higher", "has sacado un 6 o más"], ["that card's mana value is less than or equal to the number of experience counters you have", "su valor de maná no pasa de tus contadores de experiencia"], ["~ was kicked", "pagaste el estímulo"], ["you attacked this turn", "has atacado este turno"], ["you cast it", "la has lanzado (no si entra por otro efecto)"], ["it's your turn", "es tu turno"], ["you have no cards in hand", "no tienes cartas en la mano"], ["an opponent controls more lands than you", "un rival tiene más tierras que tú"], ["~ is in the command zone or on the battlefield", "está en la mesa o en la zona de mando"]]:
		if t == q[0]:
			return q[1] + now
	return "«" + t + "»" + now

# ---------------------------------------------------------------- cuándo salta

static func _f(f: Dictionary) -> String:
	var w: Array = []
	for t in f.get("types", []):
		w.append("instant or sorcery" if t == "spell" else t)
	var s := ("another " if f.get("other", false) else "a ") + ("nontoken " if f.get("nontoken", false) else "") + ("legendary " if f.get("legend", false) else "") + " ".join(f.get("sub", []).map(func(x): return str(x).to_lower())) + " " + " or ".join(w)
	if w.is_empty():
		s += "creature" if f.get("sub", []).size() > 0 else ("token" if f.get("token", false) else "permanent")
	return a(s.replace("  ", " ").strip_edges() + {"me": " you control", "opp": " an opponent controls"}.get(f.get("who", ""), "")).replace(" que elijas", "")

static func when(q: Dictionary) -> String:
	var l: Array = []
	for e in q.evs:
		var w: String = {"me": "tú", "opp": "un rival", "any": "cualquiera"}.get(e.get("who", ""), "")
		var f: String = _f(e.f) if e.has("f") else ""
		match e.e:
			"enter", "dies", "attack", "leave":
				var v: String = {"enter": "entra en la mesa", "dies": "muere (va de la mesa al cementerio)", "attack": "ataca", "leave": "se va de la mesa"}[e.e]
				if e.get("you", false):
					l.append("cuando atacas")
				elif e.get("self", false):
					l.append("cuando esta carta " + v)
				elif e.get("worn", false):
					l.append("cuando la criatura que lleva esta carta " + v)
				else:
					l.append("cada vez que " + f + " " + v)
			"cast": l.append("cuando la lanzas" if e.get("selfcast", false) else "cada vez que %s lanza%s %s" % [w if w != "tú" else "", "s" if w == "tú" else "", "un hechizo que no sea criatura" if e.get("non", false) else ("un hechizo" if e.f.types.is_empty() and e.f.sub.is_empty() else "un hechizo de " + f)])
			"cast2": l.append("con el segundo hechizo del turno de " + w.replace("tú", "ti"))
			"cast1n": l.append("con el primer hechizo que no sea criatura de cada turno de " + w)
			"draw": l.append("cada vez que %s roba%s una carta" % [w, "s" if w == "tú" else ""] + (", salvo el robo normal del turno" if e.get("extra", false) else ""))
			"draw2": l.append("con la segunda carta que robe %s en el turno" % w)
			"phase": l.append(("al empezar %s" % ["", "el mantenimiento", "el paso de robar", "la fase principal", "el combate", "la segunda fase principal", "el paso final"][e.ph]) + {"tú": " de tu turno", "un rival": " de cada rival", "cualquiera": " de cada jugador"}.get(w, ""))
			"land": l.append("cada vez que %s juega%s una tierra" % [w, "s" if w == "tú" else ""])
			"hit": l.append("cuando %s hace daño de combate a un jugador" % ("esta carta" if e.get("self", false) else ("la criatura que la lleva" if e.get("worn", false) else f)))
			"gain": l.append("cada vez que ganas vidas")
			"lose": l.append("cada vez que %s pierde%s vidas" % [w, "s" if w == "tú" else ""])
			"discard": l.append("cada vez que %s descarta%s una carta" % [w, "s" if w == "tú" else ""])
			"sac": l.append("cada vez que %s sacrifica%s %s" % [w, "s" if w == "tú" else "", f])
			"create": l.append("cada vez que creas " + f)
			"counter": l.append("cada vez que se ponen contadores" + (" en esta carta" if e.get("self", false) else ""))
			"togy": l.append("cuando una carta va a tu cementerio")
			"fromgy": l.append("cuando una carta sale de tu cementerio")
			"roll": l.append("cuando tiras un dado" + (" y sale %d o más" % int(e.min) if int(e.get("min", 1)) > 1 else ""))
			"tapped": l.append("cuando se gira")
			"cycle": l.append("cuando ciclas una carta")
			"search": l.append("cuando %s busca en su biblioteca" % w)
			"attacked": l.append("cuando te atacan")
			"chapter": l.append("al llegar al capítulo " + " y al ".join(e.n.map(func(x): return str(x))) + ". Avanza solo al empezar cada fase principal tuya")
			"ring": l.append("cuando el Anillo te tienta")
			"level": l.append("al subir a nivel %d" % int(e.lv))
	var o := ", o ".join(l).replace("  ", " ")
	return Combat.rx("\\btú (?=[a-z]+s )").sub(o, "", true)

# ---------------------------------------------------------------- la carta entera

## [[título, [líneas], estado, detalle], ...]; estado: "si", "parte", "no" o "".
static func card(c: Dictionary) -> Array:
	var o: Array = []
	var ty := Watch._types(c)
	var tx := Combat.text(c)
	# cuándo y cuánto
	if not ty.contains("Land") and not c.get("k", false):
		var fast: bool = ty.contains("Instant") or Combat.rx("(^|\\n|, )flash\\b").search(tx) != null
		var l: Array = [_t("En cualquier momento, también en el turno de otro y como respuesta.", "Any time, even on other turns or in response.") if fast else _t("Solo en tu fase principal, con la pila vacía.", "Only in your main phase, with an empty stack.")]
		var f := Game.find(str(c.get("u", "")))
		if not f.is_empty() and f[0] in ["hand", "cmd"]:
			var d := Purse.price(c, f[0])
			var n: int = int(d.gen) + d.pips.size()
			l.append(_t("Ahora mismo te costaría %d de maná%s%s.", "Right now it would cost you %d mana%s%s.") % [n, " + X" if int(d.x) > 0 else "", (_t(" (impuesto de comandante incluido)", " (commander tax included)") if f[0] == "cmd" and int(Game.me.tax.get(c.u, 0)) > 0 else "")])
			var need := Purse.suggest(d, c)
			l.append(_t("Con lo que tienes en mesa puedes pagarla.", "You can pay for it with what you have.") if int(Purse.solve(d, Purse._sum(Purse.sources(c, true))).miss) == 0 else _t("Con lo que tienes en mesa no te llega.", "You can't pay for it with what you have."))
		o.append([_t("Cuándo se juega", "When you can cast it"), l, "", ""])
	elif ty.contains("Land") and not c.get("k", false):
		var ways := Purse.options(c)
		var l: Array = [_t("Una por turno, en tu fase principal. No se lanza: no se puede responder.", "One per turn, in your main phase. It can't be responded to.")]
		for w in ways:
			l.append(_t("Al girarla: ", "Tapping it: ") + _mana(w))
		o.append([_t("Tierra", "Land"), l, "si" if ways.size() > 0 else "", ""])
	var en := Array(str(Cards.face(str(c.get("s", "")), int(c.get("f", 0))).get("or", tx)).split("\n")) if not c.has("x") else Array(tx.split("\n"))
	var pr := Array(Resolver.shown(c).split("\n"))
	var trig := {}
	for q in Watch.triggers(c):
		trig[int(q.i)] = q
	var acts := Resolver.abilities(c)
	var isp := Resolver.spell(c)
	if isp != "":
		var p := Resolver.plan(isp) if not isp.contains("•") else {}
		o.append([_t("Qué hace", "What it does"), _steps(isp, c), _state(isp), _left(isp)])
		return o
	for i in en.size():
		var line: String = str(en[i]).strip_edges()
		if line == "" or line.begins_with("•"):
			continue
		var head: String = pr[i] if pr.size() == en.size() else line
		if trig.has(i) and trig[i].evs.is_empty() and Combat.rx("tapped for mana|taps? an? .* for (?:mana|\\{c\\})|becomes tapped, it deals").search(line.to_lower()):
			trig.erase(i)
		if trig.has(i):
			var q: Dictionary = trig[i]
			var l: Array = []
			if es():
				l.append(("Salta " + when(q) + ".") if q.evs.size() > 0 else "El juego no puede saber cuándo pasa esto: hazlo con clic derecho > Hacer un trigger a mano.")
				if q.once:
					l.append("Solo una vez por turno.")
			elif q.evs.is_empty():
				l.append("The game can't detect this by itself: right-click > Run a trigger manually.")
			l.append_array(_steps(q.eff, c))
			o.append([head, l, _state(q.eff) if q.evs.size() > 0 else ("parte" if _state(q.eff) != "no" else "no"), _left(q.eff)])
			continue
		var hit: Array = acts.filter(func(a): return a.text == Combat.rx("\\([^)]*\\)").sub(head, "", true).strip_edges() or a.text.to_lower() == line.to_lower())
		if hit.size() > 0:
			var a: Dictionary = hit[0]
			var l: Array = [_cost(a.cost)]
			if line.to_lower().contains("only as a sorcery") or a.eff == "equip" or Combat.rx("^[+−-]?(\\d+|x)$").search(a.cost):
				l.append(_t("Solo en tu fase principal, con la pila vacía.", "Only in your main phase, with an empty stack."))
			else:
				l.append(_t("La puedes usar en cualquier momento, también en respuesta.", "You can use it any time, even in response."))
			if a.eff == "equip":
				l.append(_t("Se anexa a una criatura tuya.", "Attaches to a creature you control."))
				o.append([head, l, "si", ""])
			else:
				l.append_array(_steps(a.eff, c))
				o.append([head, l, _state(a.eff), _left(a.eff)])
			continue
		if Combat.rx("\\{t\\}[^:]*: (?:choose a color\\. add|for each color among [^.]*, add|add) ").search(line.to_lower()):
			o.append([head, [_t("Habilidad de maná: no usa la pila y nadie puede responder.", "Mana ability: it doesn't use the stack.")], "si", ""])
			continue
		var low := Resolver._lines(c)
		var st := _static(_tilde(line, c), c)
		if st.size() > 0:
			o.append([head, [st[0]], st[1], ""])
	return o

static func _tilde(l: String, c: Dictionary) -> String:
	l = l.to_lower()
	var n := str(c.get("n", "~~")).split(" // ")[0].to_lower()
	l = l.replace(n, "~")
	if n.contains(","):
		l = l.replace(n.get_slice(",", 0), "~")
	return Combat.rx("\\bthis (?:creature|artifact|enchantment|land|permanent|aura|saga|equipment|vehicle)\\b").sub(l, "~", true)

static func _mana(w: Dictionary) -> String:
	var g: Array = w.get.map(func(k): return _t("uno de cualquier color", "any color") if k.trim_suffix("p").length() >= 5 else " / ".join(Array(k.trim_suffix("p").split("")).map(func(x): return "{" + x + "}")))
	return (w.cost + ": " if w.cost != "" else "") + " + ".join(g) + (_t(", y pierdes %d de vida", ", and you lose %d life") % int(w.life) if int(w.get("life", 0)) > 0 else "") + (_t(" (el color te cuesta vida; el incoloro no)", " (colored mana costs life)") if int(w.get("pain", 0)) > 0 or str(w.get[0]).ends_with("p") else "")

static func _cost(t: String) -> String:
	if not es():
		return "Cost: " + t
	var l: Array = []
	var loy := Combat.rx("^([+−-]?)(\\d+|x)$").search(t)
	if loy:
		return "Coste: " + ("sumas" if loy.get_string(1) == "+" else ("quitas" if loy.get_string(1) != "" else "ni sumas ni quitas,")) + " %s de lealtad. Una vez por turno." % loy.get_string(2).to_upper()
	var mana := ""
	for m in Combat.rx("\\{[^}]+\\}").search_all(t):
		if m.get_string(0) == "{t}":
			l.append("la giras")
		else:
			mana += m.get_string(0).to_upper()
	if mana != "":
		l.push_front("pagas " + mana)
	for p in Combat.rx("\\{[^}]+\\}").sub(t, "", true).split(","):
		p = p.strip_edges()
		if p == "":
			continue
		if p.begins_with("sacrifice ~"):
			l.append("la sacrificas")
		elif p.begins_with("discard ~"):
			l.append("la descartas de tu mano")
		elif Combat.rx("^pay (\\d+) life").search(p):
			l.append("pierdes %s vida%s" % [p.split(" ")[1], "" if p.split(" ")[1] == "1" else "s"])
		elif p.begins_with("sacrifice "):
			l.append("sacrificas " + noun(p.trim_prefix("sacrifice ")))
		elif p.begins_with("discard "):
			l.append("descartas " + noun(p.trim_prefix("discard ")))
		elif p.begins_with("tap "):
			l.append("giras " + noun(p.trim_prefix("tap ")))
		else:
			l.append(p)
	return "Para usarla: " + ", ".join(l) + "."

static func _steps(eff: String, c: Dictionary) -> Array:
	if eff.contains("•"):
		var head := eff.get_slice("•", 0)
		var o: Array = [_t("Eliges %s de estas opciones:", "Choose %s:") % (_t("las que quieras", "any") if Combat.rx("one or both|one or more|any number|up to").search(head) else (_t("dos", "two") if head.contains("two") else (_t("tres", "three") if head.contains("three") else _t("una", "one"))))]
		for x in Array(eff.split("•")).slice(1):
			o.append("• " + "; ".join(_steps(x.strip_edges(), c)))
		return o
	var p := Resolver.plan(eff)
	var o: Array = []
	if p.toll != "":
		o.append(_t("Si le pagan %s, no pasa nada. Si no:", "If they pay %s, nothing happens. Otherwise:") % str(p.toll).to_upper())
	for s in p.steps:
		var t := step(s, p, c)
		if es() and Combat.rx("you may(?: have)? $").search(str(p.eff).left(s.a)) and not t.begins_with("puedes"):
			t = "si quieres, " + t
		o.append(t.left(1).to_upper() + t.substr(1) + ("" if t.ends_with(":") or t.ends_with(".") else "."))
	if p.x != "":
		o.append("X = " + (amount(p.x, c) if es() else p.x))
	return o

## Pasos que el juego solo anuncia en el chat: los hace la gente.
const TOLD := ["note", "watcht"]

const HALF := ["d_gifts", "d_perm", "d_tutorfoe"]   # lo hace, pero alguien tiene que ayudar
static func _state(eff: String) -> String:
	if eff.contains("•"):
		var l: Array = Array(eff.split("•")).slice(1).map(func(x): return _state(x.strip_edges()))
		return "si" if l.all(func(x): return x == "si") else ("no" if l.all(func(x): return x == "no") else "parte")
	var p := Resolver.plan(eff)
	var told: int = p.steps.filter(func(s): return s.k in TOLD).size()
	return "no" if p.steps.size() == told else ("si" if p.rest.is_empty() and told == 0 and not p.steps.any(func(s): return s.k in HALF) else "parte")

static func _left(eff: String) -> String:
	if eff.contains("•"):
		return ". ".join(Array(eff.split("•")).slice(1).map(func(x): return _left(x.strip_edges())).filter(func(x): return x != ""))
	var p := Resolver.plan(eff)
	return ". ".join(p.steps.filter(func(s): return s.k in TOLD).map(func(s): return told(str(p.eff).substr(s.a, s.b - s.a).strip_edges())) + p.rest)

static func told(t: String) -> String:
	if not es():
		return t
	for q in [["^the ring tempts you", "el Anillo te tienta: elige portador"], ["phases? out", "sale de fase: no existe hasta tu próximo turno"], ["your life total can't change", "hasta tu próximo turno tus vidas no cambian y tienes protección contra todo"], ["take the initiative", "coges la iniciativa"], ["^venture", "te adentras en la mazmorra"], ["^regenerate", "se regenera"], ["prevent all", "se previene ese daño"], ["can't be blocked", "no se puede bloquear este turno"], ["can't block", "no puede bloquear este turno"], ["change the targets?", "puedes cambiar los objetivos"], ["no maximum hand size", "no tienes límite de cartas en la mano"], ["you win the game", "ganas la partida"], ["lose the game", "pierdes la partida"], ["loses the game", "ese jugador pierde la partida"], ["get an emblem", "consigues ese emblema"], ["^manifest", "pones la carta de arriba boca abajo como 2/2"], ["attacks? .*if able", "tiene que atacar si puede"], ["untap during", "no se endereza en su próximo turno"], ["poison counter", "recibe contadores de veneno"], ["becomes? (a copy|copies) of", "se convierte en copia"], ["though they had flash", "puedes lanzar en cualquier momento este turno"], ["day|night", "cambia entre día y noche"]]:
		if Combat.rx(q[0]).search(t):
			return q[1]
	return t

## Lo que vale mientras la carta esté en la mesa: [explicación, estado]
static func _static(l: String, c: Dictionary) -> Array:
	var bare := Combat.rx("\\([^)]*\\)").sub(l, "", true).strip_edges()
	var only := true
	for w in bare.replace(";", ",").split(","):
		var k := w.strip_edges()
		if k != "" and not WORDS.keys().any(func(z): return Combat.rx("^" + z + "\\b").search(k) != null and not (z == "enchant")):
			only = false
	if only and not (Rules.ALT.has(bare.get_slice(" ", 0)) or Rules.PLUS.has(bare.get_slice(" ", 0))):
		return []   # ya sale en las palabras clave
	if bare.begins_with("as long as") and bare.contains(" isn't a creature"):
		pass
	elif Combat.rx("^(?:[a-z0-9 ]+ — )?(?:~|this creature|enchanted creature|enchanted permanent) can't (?:attack or block|attack)(?: unless (" + Extra.COND + "))?\\.?$").search(bare):
		return [_t("No puede hacerlo (o solo si se cumple eso). El juego no deja.", "The game stops it unless the condition is met."), "si"]
	for q in [["can be your commander\\.?$|^companion —|^doctor's companion", "Solo cuenta al hacer el mazo.", "Deck-building rule.", "si"], ["^you don't lose unspent (?:white|blue|black|red|green) mana|^if you would lose unspent mana, that mana becomes", "El maná no se pierde al cambiar de fase. El juego lo guarda.", "The game keeps that mana between phases.", "si"], ["maximum hand size is reduced by", "El juego lo cuenta al acabar el turno de cada uno.", "The game applies it at end of turn.", "si"], ["^if an opponent would mill one or more cards, they mill twice", "El juego les hace moler el doble.", "The game doubles their mill.", "si"], ["creature tokens would be created under your control, three times that many", "El juego crea el triple.", "The game creates three times as many.", "si"], ["damage (?:that would be dealt by creatures you control )?can't be prevented", "Las nieblas no la paran. El juego lo tiene en cuenta.", "Fogs don't stop it.", "si"], ["^each instant and sorcery card in your graveyard has flashback", "Puedes lanzarlas desde tu cementerio con clic derecho.", "Cast them from your graveyard.", "si"], ["^more than meets the eye", "Otra forma de lanzarla: ya transformada. El juego te da a elegir.", "You may cast it converted.", "si"], ["^living metal", "En tu turno también es criatura. El juego lo cambia solo.", "It's a creature on your turn.", "si"], ["^\\d+\\+ \\| (?:[a-z ]+,? ?)+$", "Vale a partir de tantos contadores de carga. El juego los cuenta.", "Active from that many charge counters.", "si"], ["^ward—\\{", "Quien la haga objetivo paga las dos cosas. El juego lo pregunta.", "The game asks opponents to pay.", "si"], ["^if you would lose unspent mana, that mana becomes black instead|^a player losing unspent mana causes that player to lose that much life", "El juego lo aplica al vaciarse el maná.", "The game applies it when mana empties.", "si"], ["^if a (?:nontoken )?creature an opponent controls would die, (?:instead )?exile it", "Lo que se le muera a un rival se exilia. El juego lo hace.", "Opponents' dying creatures are exiled.", "si"], ["^during your end step, [a-z]+ tokens you control have .this token can't be sacrificed", "En tu paso final el juego no las sacrifica.", "The game doesn't sacrifice them in your end step.", "si"], ["^[^.]* (?:has )?ward \\{x\\}, where x is", "Quien la haga objetivo paga eso. El juego lo cuenta y lo pregunta.", "The game counts it and asks.", "si"], ["^(?:[a-z ]+ — )?(?:equipped creature|enchanted creature|(?:other )?[a-z ]+? you control(?: with counters on them)?) ha(?:s|ve) \"?ward", "Quien quiera hacerla objetivo paga eso, o no le hace efecto. El juego lo pregunta.", "Opponents must pay to target it; the game asks.", "si"], ["^if an opponent would begin an extra turn, that player skips that turn instead", "Nadie más tiene turnos extra. El juego se los salta.", "Opponents' extra turns are skipped.", "si"], ["^(?:as|when) [^.]* enters, choose (?!a |an |two |any )[a-z]", "Al entrar eliges una de esas; el juego te lo pregunta y lo apunta en la carta.", "You choose as it enters; the game asks and notes it.", "si"], ["enters, choose a (?:number between|card type|permanent type)", "Al entrar lo eliges; el juego te lo pregunta y lo apunta en la carta.", "You choose as it enters; the game asks and notes it.", "si"], ["^you may activate abilities of creatures you control as though those creatures had haste", "El juego nunca te impide usar habilidades por mareo de invocación.", "The game never blocks abilities for summoning sickness.", "si"], ["^equipment you control have equip \\{|(?:activated abilities of [a-z ]+ you control|equip abilities you activate|abilities you activate) cost \\{\\d+\\} less", "El juego ya cobra el coste rebajado.", "The game charges the reduced cost.", "si"], ["(?:you|players) may spend mana as though it were mana of any color\\.?$", "Cualquier maná vale para cualquier color. El juego lo tiene en cuenta al pagar.", "Any mana pays any color.", "si"], ["^if an opponent would search a library, that player searches the top four|^spells and abilities your opponents control can't cause their controller to search", "El juego limita lo que pueden buscar los demás.", "The game limits opponents' searches.", "si"], ["^(?:creature|permanent) cards in graveyards(?: and libraries)? can't enter the battlefield", "El juego no deja que salgan de ahí.", "The game stops them.", "si"], ["^activated abilities of (?:artifacts|creatures)(?: your opponents control)? can't be activated", "El juego no deja usarlas.", "The game stops them.", "si"], ["^reconfigure", "Como equipar: se anexa a una criatura tuya y deja de ser criatura mientras.", "Like equip; it stops being a creature while attached.", "si"], ["^each creature gets \\+1/\\+1 for each other creature on the battlefield that shares at least one creature type", "El juego cuenta los tipos y lo suma.", "The game counts shared types.", "si"], ["^you may cast spells from your hand without paying their mana costs|^you may pay \\{0\\} rather than pay the mana cost for [a-z]+ creature spells", "Al lanzarla, elige «Sin pagar».", "Choose \"Free\" when casting.", "si"], ["^creatures don't untap during their controllers' untap steps", "El juego no las endereza.", "The game keeps them tapped.", "si"], ["^your opponents can't block with creatures with even mana values|^creatures with power less than [^.]* can't block creatures you control", "El juego no deja esos bloqueos.", "The game stops those blocks.", "si"], ["^prevent all damage that would be dealt to attacking creatures you control", "Tus atacantes no reciben daño. El juego lo aplica.", "Your attackers take no damage.", "si"], ["^you can't lose the game and your opponents can't win the game", "Mientras esté en la mesa el juego no te da por eliminado.", "The game won't eliminate you while it's out.", "si"], ["you may have [^.]* enter tapped as a copy of any land on the battlefield", "Al entrar eliges qué tierra copia; el juego te lo pregunta.", "Choose what it copies; the game asks.", "si"], ["attacks each combat if able", "Si no la mandas a atacar, el juego te lo recuerda antes de dejar el combate.", "The game reminds you before leaving combat.", "si"], ["source you control would deal (?:noncombat )?damage to [^.]*(?:deals|deal) (?:double|triple|that much damage plus)", "El juego ya sube el daño, a jugadores y en combate.", "The game already raises the damage.", "si"], ["^\\{.*: level \\d", "Pagas y sube de nivel: clic derecho en la carta. El juego lleva la cuenta.", "Pay to level up: right-click the card.", "si"], ["^choose a background|^partner", "Solo cuenta al hacer el mazo: deja llevar dos comandantes.", "Deck-building rule: allows two commanders.", "si"], ["^ascend", "Con diez permanentes tienes la bendición. El juego lo mira solo.", "With ten permanents you get the blessing; the game checks it.", "si"], ["^devoid", "No tiene color. El juego lo tiene en cuenta.", "It's colorless; the game knows.", "si"], ["(?:^|, )(?:nonbasic landwalk|islandwalk|swampwalk|forestwalk|mountainwalk|plainswalk)$", "No la bloquea quien tenga esa tierra. El juego no deja.", "Unblockable against that land; enforced.", "si"], ["^intimidate$", "Solo la bloquean artefactos o criaturas de su color. El juego no deja otra cosa.", "Only artifact or same-colour creatures can block it; enforced.", "si"], ["the .?legend rule.? doesn't apply", "El juego nunca te obliga a sacrificar legendarias, así que no hay que hacer nada.", "The game never forces the legend rule, so nothing to do.", "si"], ["spells?[^.]* costs? \\{\\d+\\} more to cast(?: except during its controller's turn)?\\.?$", "Encarece esos hechizos. El juego ya lo suma al pagar.", "Raises costs; the game adds it when paying.", "si"], ["^no more than two creatures can attack you each combat|^creatures you control can't attack\\.?$", "El juego no deja atacar más de la cuenta.", "The game limits those attacks.", "si"], ["(?:your opponents|players) can't gain life", "El juego no deja que ganen vidas.", "The game stops life gain.", "si"], ["if you would proliferate, proliferate twice instead", "Proliferas dos veces. El juego lo hace.", "You proliferate twice; the game does it.", "si"], ["would be put into a graveyard from anywhere, reveal [^.]* and shuffle it into its owner's library instead", "En vez de ir al cementerio, se baraja en la biblioteca. El juego lo hace.", "It is shuffled into the library instead; the game does it.", "si"], ["^if a card would be put into an opponent's graveyard from anywhere, (?:instead exile it|exile it instead)", "Lo de tus rivales se exilia en vez de ir al cementerio. El juego lo hace.", "Opponents' cards are exiled instead; the game does it.", "si"], ["^gates you control enter untapped", "Entran enderezadas. El juego lo aplica.", "They enter untapped.", "si"], ["taps? an? [a-z]+ for \\{c\\}, add", "Da maná de más. El juego ya lo suma.", "Adds extra mana; the game counts it.", "si"], ["^(?:~|this creature|this land|equipped creature|enchanted creature) can't be blocked\\.?$|^equipped creature (?:has [a-z ,{}0-9]+,? and can't be blocked|can't be blocked and has [a-z ]+)\\.?$|^creatures you control with (?:power or toughness 1 or less|\\+1/\\+1 counters on them) can't be blocked", "No la pueden bloquear. El juego no deja.", "Can't be blocked; the game enforces it.", "si"], ["if you would draw a card(?: except the first one you draw in each of your draw steps)?, draw two cards instead|each opponent can't draw more than one card each turn|instead that player skips that draw and you draw a card", "Cambia lo que se roba. El juego ya lo cuenta.", "Changes draws; the game applies it.", "si"], ["would lose life during your turn, they lose twice that much", "En tu turno los demás pierden el doble. El juego lo dobla.", "Opponents lose double on your turn; the game doubles it.", "si"], ["source you control would deal (?:noncombat )?damage to an? (?:opponent|player)[^.]*", "El daño a jugadores ya sale subido. El de combate a criaturas súmalo tú.", "Damage to players is already raised; add it yourself for creatures.", "parte"], ["permanents entering don't cause abilities of permanents your opponents control", "Lo que entra no dispara lo de tus rivales. El juego lo para.", "The game stops those triggers.", "si"], ["^(?:~|this creature|equipped creature|enchanted creature) can't block\\.?$", "No puede bloquear. El juego no deja.", "Can't block; the game enforces it.", "si"], ["^(?:~|this creature) can't block and can't be blocked", "Ni bloquea ni la pueden bloquear. El juego no deja.", "Can't block or be blocked; the game enforces it.", "si"], ["^(?:you may )?look at the top card of your library any time", "Ves siempre la carta de arriba de tu biblioteca, ya vuelta en el montón.", "You always see your top card, face up on the pile.", "si"], ["(?:play|cast) [^.]*from (?:the )?(?:top of your library|your graveyard)|each nonland card in your graveyard has escape", "Puedes jugarlas desde ahí: clic derecho en el montón o en la carta. El juego cobra lo que toque.", "Play them from there: right-click the pile or card.", "si"], ["nontoken creatures you control have riot|^riot$", "Al entrar eliges contador +1/+1 o prisa; el juego te lo pregunta.", "Choose a +1/+1 counter or haste; the game asks.", "si"], ["would create a clue, food, or treasure token, instead create one of each|those tokens plus (?:an additional|that many)", "El juego crea ya las fichas de más.", "The game creates the extra tokens.", "si"], ["while your library has no cards in it, you win the game instead", "Si robas sin biblioteca, ganas. El juego lo anuncia.", "If you draw from an empty library you win; the game announces it.", "si"], ["your devotion to [a-z ]+ is less than \\w+, [^.]*isn't a creature", "Solo es criatura con esa devoción. El juego la cuenta solo.", "Only a creature with that devotion; the game counts it.", "si"], ["^lands you control enter untapped", "Tus tierras entran enderezadas. El juego lo aplica.", "Your lands enter untapped; the game applies it.", "si"], ["^prevent all damage that would be dealt to you\\.?$", "No recibes daño. El juego lo descuenta.", "You take no damage; the game handles it.", "si"], ["^if a card (?:or token )?would be put into a graveyard from anywhere, exile (?:it|that card) instead", "Lo que iría al cementerio se exilia. El juego lo hace.", "Cards are exiled instead; the game does it.", "si"], ["you would gain life, you gain (?:twice that much|that much (?:life )?plus)", "Ganas más vidas de lo que diga. El juego lo suma.", "You gain extra life; the game adds it.", "si"], ["^creatures you control with power \\d+ or less can't be blocked by creatures with power \\d+ or greater", "El juego no deja que las bloqueen esas criaturas.", "The game stops those blocks.", "si"], ["(?:can't be blocked except by creatures with flying|can't be blocked by creatures with power \\d+ or)", "El juego no deja otros bloqueos.", "The game stops other blocks.", "si"], ["^(?:umbra|totem) armor", "Si la criatura fuera a morir, muere el aura en su lugar. El juego lo hace.", "The Aura dies instead; the game does it.", "si"], ["enters(?: the battlefield)? tapped", "Entra girada (o según la condición que diga).", "Enters tapped, or as its condition says.", "si"], ["enters(?: the battlefield)? with .* counters? on it", "Entra ya con esos contadores.", "Enters with those counters.", "si"],
		["choose a creature type", "Al entrar eliges un tipo de criatura; el juego te lo pregunta.", "Choose a creature type as it enters; the game asks you.", "si"],
		["costs? .* less to cast", "Rebaja el coste. El juego ya lo descuenta al pagar.", "Reduces the cost; the game applies it when paying.", "si"], ["additional lands?", "Puedes jugar más tierras de lo normal en tu turno.", "You may play extra lands.", "si"],
		["attacks each combat if able", "Tiene que atacar en cada combate si puede. Acuérdate tú.", "Must attack each combat; remember it.", "parte"], ["skip your draw step", "No robas en tu paso de robar. En automático lo tiene en cuenta el juego.", "You skip your draw step.", "si"], ["would enter, (?:you may )?(?:discard|sacrifice) .* instead", "Al entrar, el juego te pide eso; si no, va al cementerio.", "The game asks for it as it enters.", "si"], ["you may begin the game with", "Si la tienes en la mano inicial, el juego te pregunta si empiezas con ella en la mesa.", "The game asks when you keep your hand.", "si"], ["enters, choose a color", "Al entrar eliges un color; el juego te lo pregunta.", "Choose a colour as it enters.", "si"], ["triggers an additional time", "Esos triggers saltan dos veces en vez de una.", "Those triggers happen twice.", "si"], ["twice that many .*tokens|creates? twice that many", "Cuando se crean fichas, se crean el doble.", "Creates twice as many tokens.", "si"], ["twice that many .*counters|that many plus one", "Cuando se ponen contadores, se ponen más.", "Puts extra counters.", "si"],
		["creatures can't attack you.* unless their controller pays", "Quien te ataque paga eso por cada criatura. El juego lo cobra.", "Attackers must pay; the game charges it.", "si"], ["doesn't untap during (?:your|its controller's) untap step", "No se endereza sola al empezar tu turno. El juego la deja girada.", "It stays tapped; the game handles it.", "si"], ["during each other player's untap step", "Se endereza también en el turno de los demás. Lo hace el juego.", "The game untaps them on other players' turns.", "si"],
		["can't cast (?:more than one|spells|noncreature|creature|artifact|instant)|can cast spells only any time they could", "Mientras esté en la mesa limita lo que se puede lanzar. El juego avisa a quien lo intente.", "Limits casting; the game warns whoever tries.", "si"], ["enters?(?: the battlefield)? as a copy of", "Al entrar eliges de cuál es copia, y hace lo que haría esa.", "Choose what it copies as it enters.", "si"], ["(?:your opponents control|opponents control) enter(?: the battlefield)? tapped", "Lo de tus rivales entra girado. Lo hace el juego.", "The game taps them.", "si"],
		["tapped for mana, its controller adds|whenever (?:you|a player) taps? an? .* for mana", "Da maná de más al girar eso. El juego ya lo suma.", "Adds extra mana; the game counts it.", "si"], ["becomes tapped, it deals", "Al girarla pierdes esa vida. Lo hace el juego.", "You lose that life when tapping it.", "si"], ["power and toughness are each equal|power is equal to|toughness is equal to", "Su fuerza y resistencia cambian solas. El juego las calcula.", "The game works out its size.", "si"],
		["rather than pay (?:this spell's|~'s|its) mana cost|without paying its mana cost", "Otra forma de pagarla. Al lanzarla, el juego te da a elegir.", "Another way to pay; the game asks when you cast it.", "si"], ["^as an additional cost", "Un coste de más al lanzarla.", "An extra cost.", "parte"], ["look at the top card of your library any time", "Puedes mirar la de arriba de tu biblioteca: clic derecho en ella.", "You may look at your top card: right-click your library.", "parte"], ["deck can have (?:any number|up to)", "Puedes llevar más copias de lo normal en el mazo.", "Deck-building exception.", "si"], ["chosen type in addition to its other types", "También es del tipo que elijas.", "It's also the chosen type.", "si"], ["as though (?:they|it) had flash", "Puedes lanzar eso en cualquier momento.", "You can cast those any time.", "si"], ["(?:is|are) (?:an? )?(?:every basic land type|swamps?|forests?|islands?|mountains?|plains)", "Cambia los tipos de tierra, y con ello el maná que dan.", "Changes land types and the mana they give.", "si"], ["have \"\\{t\\}: add", "Les da la habilidad de girarse por maná.", "Lets them tap for mana.", "si"],
		["can't be countered", "No se puede contrarrestar. El juego no deja.", "Can't be countered; the game enforces it.", "si"], ["no maximum hand size", "No descartas al final del turno por tener más de 7 cartas.", "No maximum hand size.", "si"], ["can't be blocked", "No se puede bloquear, o solo como dice.", "Can't be blocked, or only as stated.", "parte"],
		["play lands? .*from (?:your graveyard|the top)|cast .* from (?:the top of your library|your graveyard)", "Puedes jugar cartas desde ahí como si estuvieran en tu mano.", "You can play cards from there.", "parte"], ["can't cast|can't attack|can't block|can't activate|can't be the target|don't untap|doesn't untap", "Prohibición: vale mientras esté en la mesa. El juego no la vigila; tenedla en cuenta.", "Restriction while it's on the battlefield. The game doesn't enforce it.", "no"],
		["^enchant ", "Al lanzarla eliges a qué se anexa; el juego te lo pregunta.", "Choose what it attaches to; the game asks you.", "si"], ["^~ can't block\\.?$|^this creature can't block\\.?$", "No puede bloquear.", "Can't block.", "si"], ["^equipped creature can't be blocked|^enchanted creature can't be blocked", "Quien la lleva no se puede bloquear.", "It can't be blocked.", "si"], ["would .*instead", "Cambia lo que iba a pasar por otra cosa. No es un trigger: no usa la pila.", "Replacement effect: it doesn't use the stack.", "no"]]:
		if Combat.rx(q[0]).search(bare):
			return [_t(q[1], q[2]), q[3]]
	if Combat.rx("^(?:(?:equipped|enchanted) creature|(?:other )?creatures you control) (?:gets? [^ ]+ and )?ha(?:s|ve) (?:" + Extra.LENT + ")(?: \\d+)?\\.?$").search(bare):
		return [_t("Le da esa habilidad, y el juego la hace saltar.", "Gives that ability, and the game triggers it."), "si"]
	# habilidades entre comillas que le da a otra carta
	var qt := Combat.rx("ha(?:s|ve) [^\"]*\"([^\"]+)\"").search(l)
	if qt:
		var inside := qt.get_string(1)
		var say: Array = []
		var st := ""
		for q in Watch.parse(inside.left(1).to_upper() + inside.substr(1), str(c.get("n", ""))):
			if q.evs.size() > 0:
				say = _steps(q.eff, c)
				st = _state(q.eff)
		if st == "" and inside.contains(":"):
			say = _steps(inside.get_slice(":", 1).strip_edges(), c)
			st = _state(inside.get_slice(":", 1).strip_edges())
		if st != "":
			return [_t("Le da una habilidad, que salta o se usa desde esa carta: ", "Gives an ability, used from that card: ") + " ".join(say), st]
	var f := l.get_slice(" ", 0)
	if Rules.ALT.has(f) or Rules.PLUS.has(f) or f in ["escape—", "jump-start", "retrace"] or l.begins_with("escape—"):
		return [_t("Otra forma de lanzarla: ", "Another way to cast it: ") + (Rules.ALT.get(f, Rules.PLUS.get(f, "desde el cementerio")) if es() else f) + _t(". El juego te da a elegir.", ". The game asks you."), "si"]
	if More.star(c).size() > 0 and l.contains("equal to"):
		return [_t("Su tamaño cambia solo. El juego lo calcula.", "The game works out its size."), "si"]
	if Aura.parse(l).size() > 0:
		var e: Dictionary = Aura.parse(l)[0]
		var kw := ", ".join(e.kw.map(func(k): return str(WORDS[k][0]).to_lower() if es() and WORDS.has(k) else k))
		var pt := "%+d/%+d" % [int(e.p), int(e.t)] if int(e.p) != 0 or int(e.t) != 0 else ""
		return [_t("Mientras esté en la mesa da ", "While on the battlefield it gives ") + (pt + (_t(" y ", " and ") if pt != "" and kw != "" else "") + kw) + _t(". El juego ya lo suma.", ". The game already adds it."), "si"]
	return [_t("Vale todo el rato mientras esté en la mesa. El juego no lo aplica solo.", "Always on while it's on the battlefield. The game doesn't apply it by itself."), "no"]
