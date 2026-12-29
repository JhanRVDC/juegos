class_name Tile
extends Control
## Encima de cada mazo: los colores y el borde del elegido.

var cols: Array = []
var deck := ""
var home := false

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	add_to_group("mazo")
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	Cards.symbol_ready.connect(queue_redraw)

func _draw() -> void:
	for i in cols.size():
		UI.pip(self, Vector2(size.x - 1 - 25 * (cols.size() - i), 24), 11, cols[i])
	if not home and deck == Game.me.deck and deck != "":
		var b := UI.box(Color.TRANSPARENT, 2, 0, 4, UI.LIGHT)
		b.draw_center = false
		draw_style_box(b, Rect2(Vector2.ZERO, size))

static var _sh: Shader
static func shader() -> Shader:
	if _sh == null:
		_sh = Shader.new()
		_sh.code = """
shader_type canvas_item;
uniform vec2 box = vec2(380.0, 170.0);
uniform float lit = 0.0;
uniform vec3 deep : source_color = vec3(0.085, 0.05, 0.038);
uniform vec3 glow : source_color = vec3(0.93, 0.73, 0.30);
varying vec2 px;
void vertex(){ px = VERTEX; }
void fragment(){
	vec2 q = abs(px - box * 0.5) - box * 0.5 + 2.0;
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 2.0;
	vec3 c = texture(TEXTURE, UV).rgb * (0.86 + 0.2 * lit);
	float low = smoothstep(box.y - 125.0, box.y - 22.0, px.y);
	c = mix(c, deep, low * 0.93);
	c = mix(c, glow, lit * (1.0 - smoothstep(1.2, 2.2, abs(d + 1.5))));
	COLOR = vec4(c, 1.0 - smoothstep(-1.0, 0.0, d));
}"""
	return _sh
