class_name Lang
extends Translation
## Los textos del juego están en español y se traducen al pintarlos. Así también
## se entiende lo que escribe el juego de un amigo que lo tiene en otro idioma.

const LIST := [["es", "Español", "Cartas en español"], ["en", "English", "Cards in English"], ["de", "Deutsch", "Karten auf Deutsch"], ["fr", "Français", "Cartes en français"], ["it", "Italiano", "Carte in italiano"]]
static var now := "es"
static var exact := {}
static var shapes: Array = []      # [regex, plantilla]
static var memo := {}
static var on: Lang
static var miss := {}

static func start(l: String) -> void:
	if l == "":
		l = OS.get_locale_language()
		if not LIST.any(func(k): return k[0] == l):
			l = "en"
	use(l)

static func use(l: String) -> void:
	now = l
	exact = {}
	shapes = []
	memo = {}
	if on:
		TranslationServer.remove_translation(on)
	on = Lang.new()
	on.locale = l
	if l != "es":
		var i: int = ["en", "de", "fr", "it"].find(l)
		var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://idiomas.json"))
		var esc := RegEx.create_from_string("([.*+?^${}()|\\[\\]\\\\/])")
		for k in j:
			if not Combat.rx("%[sd]").search(k):
				exact[k] = j[k][i]
				continue
			var r := esc.sub(k, "\\$1", true).replace("%d", "([+-]?\\d+(?:[.,]\\d+)?)").replace("%s", "(.+?)")
			shapes.append([RegEx.create_from_string("^" + r + "$"), j[k][i], k.replace("%s", "").replace("%d", "").length()])
		shapes.sort_custom(func(a, b): return a[2] > b[2])
	TranslationServer.add_translation(on)
	TranslationServer.set_locale(l)

func _get_message(src: StringName, _ctx: StringName) -> StringName:
	return StringName(Lang.x(str(src)))

## Traduce un texto ya montado; si no lo conoce lo deja igual.
static func x(t: String, deep := 0) -> String:
	if now == "es" or t.length() < 2:
		return t
	if exact.has(t):
		return exact[t]
	if memo.has(t):
		return memo[t]
	var out := t
	if deep < 5:
		var trim := t.strip_edges()
		if trim != t and trim != "":
			return t.replace(trim, x(trim, deep + 1))
		for s in shapes:
			var m: RegExMatch = s[0].search(t)
			if m:
				var a: Array = []
				for i in range(1, m.get_group_count() + 1):
					a.append(x(m.get_string(i), deep + 1))
				out = _put(s[1], a)
				break
		if out == t and t.contains("\n"):
			out = "\n".join(Array(t.split("\n")).map(func(l): return x(l, deep + 1)))
	if memo.size() > 4000:
		memo.clear()
	memo[t] = out
	if out == t and OS.has_environment("MESA_TEST"):
		miss[t] = true
	return out

## Rellena la plantilla en orden, o por número si la traducción cambia el orden: {1}, {2}
static func _put(t: String, a: Array) -> String:
	if t.contains("{1}"):
		for i in a.size():
			t = t.replace("{%d}" % (i + 1), a[i])
		return t
	var o := ""
	var i := 0
	var at := 0
	for m in Combat.rx("%[sd]").search_all(t):
		o += t.substr(at, m.get_start() - at) + (a[i] if i < a.size() else "")
		at = m.get_end()
		i += 1
	return o + t.substr(at)
