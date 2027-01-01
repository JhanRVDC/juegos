class_name Saves
extends RefCounted
## Partidas guardadas. El estado lo guarda el motor en este ordenador; aquí, cómo es cada una: quién jugaba, con qué tapete y por dónde iba.

static func folder() -> String:
	return "user://partidas/"

static func write(id: String, d: Dictionary) -> void:
	if id == "":
		return
	DirAccess.make_dir_recursive_absolute(folder())
	var f := FileAccess.open(folder() + id + ".json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))

static func drop(id: String) -> void:
	if id != "" and FileAccess.file_exists(folder() + id + ".json"):
		DirAccess.remove_absolute(folder() + id + ".json")

## Las de esta cuenta, de la más nueva a la más vieja.
static func list() -> Array:
	var o: Array = []
	for f in DirAccess.get_files_at(folder()) if DirAccess.dir_exists_absolute(folder()) else PackedStringArray():
		if not f.ends_with(".json"):
			continue
		var d = JSON.parse_string(FileAccess.get_file_as_string(folder() + f))
		if d is Dictionary and d.get("pid", "") == Game.profile.pid and int(d.get("turn", 0)) > 0 and d.get("names") is Dictionary:
			d["id"] = f.trim_suffix(".json")
			o.append(d)
	o.sort_custom(func(a, b): return float(a.get("at", 0)) > float(b.get("at", 0)))
	return o
