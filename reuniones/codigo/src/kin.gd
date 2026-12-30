class_name Kin
extends RefCounted
## Tipos de criatura: los de mi mazo, y su nombre en español o en inglés.

static func _subs(t: String) -> Array:
	var cut := t.replace("–", "—").split("—")
	return Array(cut[1].replace(",", " ").replace(" y ", " ").split(" ", false)) if cut.size() > 1 else []

const ES := {"goblin": "trasgo", "elf": "elfo", "bear": "oso", "dragon": "dragón", "zombie": "zombie", "vampire": "vampiro", "human": "humano", "soldier": "soldado", "wizard": "hechicero", "merfolk": "tritón", "angel": "ángel", "demon": "demonio", "sliver": "fragmentado", "dinosaur": "dinosaurio", "knight": "caballero", "warrior": "guerrero", "cleric": "clérigo", "rogue": "bribón", "shaman": "chamán", "beast": "bestia", "elemental": "elemental", "spirit": "espíritu", "cat": "felino", "dog": "perro", "wolf": "lobo", "werewolf": "licántropo", "bird": "ave", "snake": "serpiente", "spider": "araña", "rat": "rata", "squirrel": "ardilla", "pirate": "pirata", "ninja": "ninja", "samurai": "samurái", "giant": "gigante", "treefolk": "arbóreo", "faerie": "hada", "hydra": "hidra", "eldrazi": "eldrazi", "phyrexian": "pirexiano", "horror": "horror", "insect": "insecto", "plant": "planta", "wall": "muro", "turtle": "tortuga", "crocodile": "cocodrilo", "minotaur": "minotauro", "centaur": "centauro", "unicorn": "unicornio", "pegasus": "pegaso", "druid": "druida", "monk": "monje", "archer": "arquero", "berserker": "berserker", "artificer": "artífice", "construct": "constructo", "golem": "gólem", "thopter": "tóptero", "saproling": "saprolín", "fungus": "hongo", "ooze": "cieno", "skeleton": "esqueleto", "devil": "diablo", "imp": "diablillo", "illusion": "ilusión", "sphinx": "esfinge", "fish": "pez", "octopus": "pulpo", "kraken": "kraken", "leviathan": "leviatán", "ape": "simio", "ally": "aliado", "assassin": "asesino", "detective": "detective", "scout": "explorador", "advisor": "consejero", "noble": "noble", "citizen": "ciudadano", "halfling": "mediano", "orc": "orco", "dwarf": "enano", "army": "ejército", "rabbit": "conejo", "frog": "rana", "mouse": "ratón", "raccoon": "mapache", "lizard": "lagarto", "otter": "nutria", "bat": "murciélago", "fox": "zorro", "god": "dios", "avatar": "avatar", "wurm": "sierpe", "drake": "draco", "gorgon": "gorgona", "shapeshifter": "metamorfo", "kithkin": "kithkin", "rhino": "rinoceronte", "elephant": "elefante", "horse": "caballo", "ox": "buey", "boar": "jabalí", "goat": "cabra", "sheep": "oveja", "shark": "tiburón", "whale": "ballena", "crab": "cangrejo", "salamander": "salamandra", "phoenix": "fénix", "griffin": "grifo", "troll": "trol", "ogre": "ogro", "cyclops": "cíclope", "djinn": "djinn", "efreet": "efrit", "shade": "sombra", "specter": "espectro", "wraith": "ánima", "nightmare": "pesadilla", "scarecrow": "espantapájaros", "clown": "payaso", "rebel": "rebelde", "mercenary": "mercenario", "peasant": "campesino", "pilot": "piloto", "ranger": "guardabosque", "bard": "bardo", "warlock": "brujo", "monkey": "mono", "mutant": "mutante", "robot": "robot", "hero": "héroe", "villain": "villano", "tyranid": "tiránido", "necron": "necrón", "astartes": "astartes"}

static func shown(w: String) -> String:
	return str(ES.get(w, w)).capitalize() if Lang.now == "es" else w.capitalize()

## [[inglés en minúsculas, como se enseña, cuántas llevo], ...] de más a menos.
static func mine() -> Array:
	var n := {}
	for z in Game.me.zones:
		for c in Game.me.zones[z]:
			var k: Dictionary = Cards.db.get(str(c.get("s", "")), {})
			var ty := str(k.get("type", c.get("x", {}).get("type", ""))).split("//")[0]
			if ty.contains("Creature") or ty.contains("Kindred"):
				for w in _subs(ty):
					n[w.to_lower()] = int(n.get(w.to_lower(), 0)) + 1
	var o: Array = n.keys().map(func(w): return [w, shown(w), n[w]])
	o.sort_custom(func(a, b): return a[2] > b[2])
	return o

static func _bare(t: String) -> String:
	for x in ["áa", "ée", "íi", "óo", "úu"]:
		t = t.replace(x[0], x[1])
	return t

## Lo que escriba el jugador, en el inglés de las cartas.
static func eng(t: String) -> String:
	t = _bare(t.strip_edges().to_lower())
	if t == "" or ES.has(t):
		return t
	for w in ES:
		var es := _bare(ES[w])
		if t in [es, es + "s", es + "es", es.trim_suffix("z") + "ces"]:
			return w
	return More.one(t)

## Texto con el tipo elegido puesto en su sitio.
static func fill(c: Dictionary, t: String) -> String:
	if not c.has("ct") or not t.contains("chosen type"):
		return t
	return Combat.rx("(creatures?|spells?|permanents?|cards?)( you control| you cast)? of the chosen type").sub(t, str(c.ct) + "s $1$2", true)
