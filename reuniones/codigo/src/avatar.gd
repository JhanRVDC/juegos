class_name Avatar
extends Control
## Retrato redondo: el comandante del último mazo, o la inicial.

var who := ""
var art := ""

func _init(n := "", a := "") -> void:
	who = n
	art = a
	mouse_filter = MOUSE_FILTER_IGNORE

func _ready() -> void:
	Cards.image_ready.connect(_img)
	resized.connect(queue_redraw)

func _img(k: String) -> void:
	if art.length() > 2 and k.begins_with(art):
		queue_redraw()

func _draw() -> void:
	var r := minf(size.x, size.y)
	var b := Rect2((size - Vector2(r, r)) / 2, Vector2(r, r))
	draw_rect(b, UI.FELT if art != "+" else Color(UI.INK, 0.8))
	var im: Texture2D = Cards.image(art, 0, "art") if art.length() > 2 else null
	if im:
		var h := float(im.get_height())
		draw_texture_rect_region(im, b, Rect2((im.get_width() - h) / 2, 0, h, h))
	else:
		var fs := int(r * 0.55)
		draw_string(UI.display, Vector2(0, size.y / 2 + fs * 0.34), "+" if art == "+" else who.left(1).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, UI.LIGHT if art == "+" else UI.TEXT)
	draw_rect(b.grow(-1), UI.LINE, false, 2)
