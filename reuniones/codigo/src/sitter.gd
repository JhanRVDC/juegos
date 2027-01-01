class_name Sitter
extends Motor
## Ocupa el sitio de quien falta en una partida guardada: pasa siempre, hasta que esa persona entra y lo coge.

var who := ""

func take_seat(name_: String, table: String) -> bool:
	who = name_
	event.connect(_answer)
	if not await open(OS.get_environment("MESA_MOTOR_URL") if OS.has_environment("MESA_MOTOR_URL") else "ws://127.0.0.1:%d" % PORT, 30.0) or not await login(who):
		return false
	return await ask("gameSit", [table, ""]) == true

func _answer(k: String, d) -> void:
	if not d is Dictionary:
		return
	match k:
		"START_GAME":
			game = str(d.gameId)
			tell("gameJoin", [game, ""])
		"GAME_TARGET":
			var t: Array = d.get("targets") if d.get("targets") is Array else []
			var got: Array = d.get("options", {}).get("chosenTargets", []) if d.get("options") is Dictionary and d.options.get("chosenTargets") is Array else []
			t = t.filter(func(u): return not got.has(u))
			if d.get("flag", false) and t.size() > 0:
				tell("sendPlayerUUID", [game, "", t[0]])
			else:
				tell("sendPlayerBoolean", [game, "", false])
		"GAME_CHOOSE_ABILITY":
			if d.get("choices") is Dictionary and d.choices.size() > 0:
				tell("sendPlayerUUID", [game, "", d.choices.keys()[0]])
		"GAME_CHOOSE_CHOICE":
			var c: Dictionary = d.get("choice") if d.get("choice") is Dictionary else {}
			var l: Array = c.keyChoices.keys() if c.get("keyChoices") is Dictionary and c.keyChoices.size() > 0 else c.get("choices", [])
			tell("sendPlayerString", [game, "", str(l[0]) if l.size() > 0 else ""])
		"GAME_GET_AMOUNT":
			tell("sendPlayerInteger", [game, "", int(d.get("min", 0))])
		"GAME_GET_MULTI_AMOUNT":
			tell("sendPlayerString", [game, "", ",".join(d.get("messages", []).map(func(q): return str(q.get("defaultValue", 0) if q is Dictionary else 0)))])
		"GAME_SELECT", "GAME_ASK", "GAME_PLAY_MANA", "GAME_PLAY_XMANA", "GAME_CHOOSE_PILE":
			tell("sendPlayerBoolean", [game, "", false])
