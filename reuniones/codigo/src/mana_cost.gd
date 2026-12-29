class_name ManaCost
extends Control
## Un coste de maná con sus símbolos, pegado a la derecha.

var syms: Array = []

static func split_cost(t: String) -> Array:
	return Array(t.split(" // ")[0].replace("{", "").split("}", false))

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	Cards.symbol_ready.connect(queue_redraw)

func _draw() -> void:
	for i in syms.size():
		UI.pip(self, Vector2(size.x - 9 - 18.5 * (syms.size() - 1 - i), size.y / 2), 8, syms[i])
