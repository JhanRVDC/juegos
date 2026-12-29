extends Control
func _can_drop_data(_p: Vector2, d) -> bool:
	return d is Dictionary and d.has("uids")
func _drop_data(p: Vector2, d) -> void:
	Game.move(d.uids, "hand", {"index": get_parent().hand_index(p.x, d.uids)})
