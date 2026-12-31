class_name UI
extends RefCounted
## Colores, letras y piezas comunes.

static var TABLE := Color("241812")
static var PANEL := Color("33231b")
static var RAISED := Color("50382b")
static var LINE := Color("7c5c45")
static var TEXT := Color("f6eedf")
static var SOFT := Color("cdb59f")
static var LIGHT := Color("eebb4d")
const DANGER := Color("ff7a5c")
static var INK := Color("241812")
static var FELT := Color("1d5560")
const MANA := {"W": Color("efe6c2"), "U": Color("4f9bd1"), "B": Color("8f7aa3"), "R": Color("df5f43"), "G": Color("57a866"), "": Color("9aa7ad")}

static var DEEP := Color(0.09, 0.054, 0.042)
static var style := "mesa"
static var c1 := Color("eebb4d")
static var c2 := Color("eebb4d")

## Estilos con degradado: [id, nombre, color de los brillos, color del fondo]
const STYLES := [["mesa", "Mesa de madera", "eebb4d", "50382b"], ["neon", "Neón", "f0439a", "2f5bea"], ["atardecer", "Atardecer", "ff7a2f", "b3227f"],
	["oceano", "Océano", "17b8c9", "2446d8"], ["selva", "Selva", "8bc53a", "0b8f74"], ["sangre", "Sangre", "f0402f", "7a1fa8"],
	["hielo", "Hielo", "8fb8ff", "6a4fe0"], ["oro", "Oro", "f2b632", "a8431c"]]

static func _hsv(c: Color, s: float, v: float) -> Color:
	return Color.from_hsv(c.h, s * smoothstep(0.0, 0.35, c.s), v)

## Cambia los colores de todo el juego. a y b solo para "propio".
static func set_style(id: String, a := "", b := "") -> void:
	var k: Array = STYLES[0]
	for x in STYLES:
		if x[0] == id:
			k = x
	style = k[0]
	_felt = null
	c1 = Color(k[2])
	c2 = Color(k[3])
	if id == "propio" and Color.html_is_valid(a) and Color.html_is_valid(b):
		style = id
		c1 = Color(a)
		c2 = Color(b)
	if style == "mesa":
		TABLE = Color("241812"); PANEL = Color("33231b"); RAISED = Color("50382b"); LINE = Color("7c5c45"); TEXT = Color("f6eedf")
		SOFT = Color("cdb59f"); LIGHT = Color("eebb4d"); INK = Color("241812"); FELT = Color("1d5560"); DEEP = Color(0.09, 0.054, 0.042)
		return
	DEEP = _hsv(c2, 0.72, 0.075)
	TABLE = _hsv(c2, 0.66, 0.12)
	PANEL = _hsv(c2, 0.6, 0.18)
	RAISED = _hsv(c2, 0.52, 0.31)
	LINE = _hsv(c2, 0.42, 0.55)
	TEXT = Color("f5f4fb")
	SOFT = Color("f5f4fb").lerp(c2, 0.18).darkened(0.16)
	INK = _hsv(c2, 0.7, 0.09)
	FELT = c2.darkened(0.45)
	LIGHT = c1
	while LIGHT.get_luminance() < 0.42:
		LIGHT = LIGHT.lerp(Color.WHITE, 0.08)

## Color para escribir encima del degradado de los botones principales.
static func on_accent() -> Color:
	if style == "mesa":
		return TABLE.darkened(0.4)
	return Color.WHITE if (c1.get_luminance() + c2.get_luminance()) / 2 < 0.5 else INK

## Fondo de los botones principales: liso en la mesa, en degradado en los demás.
static func accent(pad := 18, up := 0.0) -> StyleBox:
	if style == "mesa":
		return key(LIGHT.lightened(up) if up >= 0 else LIGHT.darkened(-up), pad)
	var g := Gradient.new()
	var m := func(c: Color) -> Color: 
		c = c.darkened(0.1) if on_accent() == Color.WHITE else c
		return c.lightened(up) if up >= 0 else c.darkened(-up)
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([m.call(c1), m.call(c1.lerp(c2, 0.4)), m.call(c2)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 256
	t.height = 32
	t.fill_to = Vector2(1, 0.25)
	var s := StyleBoxTexture.new()
	s.texture = t
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	return s

## El fondo de los estilos con degradado, dibujado aquí: penumbra y haces de luz.
const GLOW := """
shader_type canvas_item;
uniform vec3 a : source_color;
uniform vec3 b : source_color;
uniform vec3 deep : source_color;
uniform float ratio = 1.78;
float beam(vec2 p, vec2 o, float r, float w) {
	float d = length(p - o) - r;
	return exp(-abs(d) / w) * (d > 0.0 ? 0.55 : 1.0);
}
void fragment(){
	vec2 p = vec2(UV.x * ratio, UV.y);
	float s = clamp((UV.x + (1.0 - UV.y) * 0.45) / 1.45, 0.0, 1.0);
	vec3 c = mix(deep * 0.75, b * 0.30, smoothstep(0.0, 0.62, s) * 0.75);
	c = mix(c, a * 0.34, smoothstep(0.5, 1.05, s + (UV.y - 0.5) * 0.25) * 0.9);
	c += b * 0.16 * exp(-length((p - vec2(0.0, 1.0)) * vec2(0.9, 1.3)) * 2.2);
	float fade = smoothstep(1.05, 0.1, UV.y) * smoothstep(0.15, 0.75, UV.x);
	vec2 o = vec2(ratio * 1.12, -0.75);
	c += a * 0.34 * beam(p, o, 1.12, 0.10) * fade;
	c += mix(a, vec3(1.0), 0.55) * 0.30 * beam(p, o, 1.135, 0.006) * fade;
	c += mix(a, b, 0.5) * 0.30 * beam(p, o + vec2(0.10, 0.02), 1.32, 0.045) * fade;
	c += mix(b, vec3(1.0), 0.4) * 0.20 * beam(p, o + vec2(0.04, 0.0), 1.46, 0.004) * fade;
	float n = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
	COLOR = vec4(c + (n - 0.5) / 160.0, 1.0);
}"""
static var _glow: Shader

static func glow(a: Color, b: Color) -> Control:
	if _glow == null:
		_glow = Shader.new()
		_glow.code = GLOW
	var r := TextureRect.new()
	r.texture = felt()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var m := ShaderMaterial.new()
	m.shader = _glow
	m.set_shader_parameter("a", a)
	m.set_shader_parameter("b", b)
	m.set_shader_parameter("deep", _hsv(b, 0.72, 0.075))
	r.material = m
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.resized.connect(func(): m.set_shader_parameter("ratio", r.size.x / maxf(1.0, r.size.y)))
	return r

static func backdrop() -> Control:
	return wood() if style == "mesa" else glow(c1, c2)

static var display: Font
static var body: Font
static var bold: Font

static func init() -> void:
	var v := FontVariation.new()
	v.base_font = load("res://fonts/Alegreya-Bold.ttf")
	var ln := {TextServerManager.get_primary_interface().name_to_tag("lnum"): 1}
	v.opentype_features = ln
	display = v
	var b1 := FontVariation.new()
	b1.base_font = load("res://fonts/AlegreyaSans-Medium.ttf")
	b1.opentype_features = ln
	body = b1
	var b2 := FontVariation.new()
	b2.base_font = load("res://fonts/AlegreyaSans-Bold.ttf")
	b2.opentype_features = ln
	bold = b2
	var em: Array[Font] = [load("res://fonts/Emoji.ttf")]
	for x in [b1, b2]:
		x.spacing_space = 1
	for x in [v, b1, b2]:
		x.fallbacks = em

static func box(c: Color, r := 6, pad := 10, border := 0, bc := Color.TRANSPARENT) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(r)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	s.set_border_width_all(border)
	s.border_color = bc
	return s

## Botón con canto: se hunde al pulsarlo.
static func key(c: Color, pad := 16, _edge := 0, r := 2) -> StyleBoxFlat:
	var s := box(c, r, pad)
	s.set_border_width_all(1)
	s.border_color = c.lightened(0.16)
	return s

static func key_down(c: Color, pad := 16, r := 2) -> StyleBoxFlat:
	var s := box(c.darkened(0.15), r, pad)
	s.set_border_width_all(1)
	s.border_color = c.darkened(0.3)
	return s

static func wood() -> TextureRect:
	var t := TextureRect.new()
	t.texture = load("res://madera.jpg")
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t

static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = body
	t.default_font_size = 18
	for k in ["Label", "Button", "LineEdit", "TextEdit", "CheckBox", "PopupMenu", "OptionButton"]:
		t.set_color("font_color", k, TEXT)
	t.set_stylebox("normal", "Button", key(RAISED))
	t.set_stylebox("hover", "Button", key(RAISED.lightened(0.12)))
	t.set_stylebox("pressed", "Button", key_down(RAISED))
	t.set_stylebox("disabled", "Button", box(Color(PANEL, 0.7), 2, 16))
	t.set_stylebox("focus", "Button", box(Color.TRANSPARENT, 2, 16, 2, LIGHT))
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", TEXT)
	t.set_color("font_focus_color", "Button", TEXT)
	t.set_color("font_disabled_color", "Button", SOFT.darkened(0.2))
	for k in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", k, box(Color(DEEP.darkened(0.15), 0.88), 2, 12, 1, Color(LINE, 0.55)))
		t.set_stylebox("focus", k, box(Color.TRANSPARENT, 2, 12, 2, LIGHT))
		t.set_color("font_placeholder_color", k, SOFT.darkened(0.15))
	t.set_color("caret_color", "LineEdit", LIGHT)
	t.set_stylebox("panel", "PanelContainer", panel())
	t.set_stylebox("panel", "PopupMenu", box(PANEL.darkened(0.15), 2, 8, 1, LINE))
	t.set_stylebox("hover", "PopupMenu", box(RAISED, 1, 8))
	t.set_constant("v_separation", "PopupMenu", 7)
	t.set_font_size("font_size", "PopupMenu", 18)
	t.set_stylebox("panel", "TooltipPanel", box(PANEL.darkened(0.3), 4, 10))
	t.set_stylebox("normal", "RichTextLabel", StyleBoxEmpty.new())
	t.set_font("bold_font", "RichTextLabel", bold)
	t.set_font("normal_font", "RichTextLabel", body)
	t.set_font_size("normal_font_size", "RichTextLabel", 16)
	t.set_font_size("bold_font_size", "RichTextLabel", 16)
	return t

static func panel(pad := 20) -> StyleBoxFlat:
	var s := box(PANEL, 3, pad, 1, Color(LINE, 0.7))
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 18
	s.shadow_offset = Vector2(0, 6)
	return s

static func label(text: String, size := 18, color := TEXT, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if font:
		l.add_theme_font_override("font", font)
	return l

static func button(text: String, cb: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	if primary:
		make_primary(b)
	return b

static func make_primary(b: Button) -> void:
	b.add_theme_stylebox_override("normal", accent(18))
	b.add_theme_stylebox_override("hover", accent(18, 0.2))
	b.add_theme_stylebox_override("pressed", accent(18, -0.15))
	b.add_theme_stylebox_override("disabled", box(Color(PANEL, 0.7), 2, 18))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, on_accent())
	b.add_theme_font_override("font", bold)

## Símbolos de la identidad de color, en su orden.
static func ci_syms(ci: Array) -> Array:
	var o: Array = ["W", "U", "B", "R", "G"].filter(func(k): return ci.has(k))
	return o if o.size() > 0 else ["C"]

static func pip(on: CanvasItem, at: Vector2, r: float, sym: String) -> void:
	on.draw_circle(at + Vector2(0, r * 0.1), r * 1.12, Color(0, 0, 0, 0.7), true, -1, true)
	var t := Cards.symbol(sym)
	if t:
		on.draw_texture_rect(t, Rect2(at - Vector2(r, r), Vector2(r, r) * 2), false)
		return
	on.draw_circle(at, r, MANA.get(sym, MANA[""]), true, -1, true)
	if not MANA.has(sym) and sym != "C":
		on.draw_string(bold, at + Vector2(-r, r * 0.5), sym, HORIZONTAL_ALIGNMENT_CENTER, r * 2, int(r * 1.4), INK)

static func ci_colors(ci: Array) -> Array:
	var o: Array = []
	for k in ["W", "U", "B", "R", "G"]:
		if ci.has(k):
			o.append(MANA[k])
	if o.is_empty():
		o.append(MANA[""])
	return o

static func menu(parent: Node, items: Array, at: Vector2) -> PopupMenu:
	var m := _build(items)
	parent.add_child(m)
	m.popup_hide.connect(func(): m.get_tree().create_timer(0.3).timeout.connect(m.queue_free))
	m.position = Vector2i(at)
	m.popup()
	var lim := Vector2i(parent.get_viewport().get_visible_rect().size)
	m.position = Vector2i(clampi(m.position.x, 0, maxi(0, lim.x - m.size.x)), clampi(m.position.y, 0, maxi(0, lim.y - m.size.y)))
	return m

static func _build(items: Array) -> PopupMenu:
	var m := PopupMenu.new()
	var cbs := {}
	var i := 0
	for it in items:
		if it is String:
			m.add_separator()
		elif it[1] is Array:
			m.add_submenu_node_item(it[0], _build(it[1]), i)
		else:
			m.add_item(it[0], i)
			cbs[i] = it[1]
			if not it[1].is_valid():
				m.set_item_disabled(m.item_count - 1, true)
		i += 1
	m.id_pressed.connect(func(id):
		if cbs.has(id) and cbs[id].is_valid():
			cbs[id].call())
	return m

## Ventana sobre la mesa. Devuelve la caja vertical donde meter el contenido.
static func dialog(parent: Control, title: String, width := 0, closable := true) -> VBoxContainer:
	var shade := ColorRect.new()
	shade.color = Color(DEEP.darkened(0.4), 0.66)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.z_index = 20
	parent.add_child(shade)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.add_child(cc)
	var pc := PanelContainer.new()
	cc.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.custom_minimum_size.x = width
	pc.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	var l := label(title, 26, TEXT, display)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# un título largo se parte en líneas en vez de salirse de la pantalla
	if title.length() > 34:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if title.length() > 90:
			l.add_theme_font_size_override("font_size", 20)
		v.custom_minimum_size.x = maxf(width, 620)
	h.add_child(l)
	if closable:
		h.add_child(button("Cerrar", shade.queue_free))
		shade.gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed:
				shade.queue_free())
	v.set_meta("root", shade)
	return v

static func close(v: Node) -> void:
	v.get_meta("root").queue_free()

static func ask_text(parent: Control, title: String, value: String, ok: String, cb: Callable) -> void:
	var v := dialog(parent, title, 420)
	var e := LineEdit.new()
	e.text = value
	v.add_child(e)
	var go := func(_x = null):
		cb.call(e.text)
		close(v)
	e.text_submitted.connect(go)
	v.add_child(button(ok, go, true))
	e.grab_focus()
	e.select_all()

static func rounded_shader() -> ShaderMaterial:
	if _round == null:
		var s := Shader.new()
		s.code = """
shader_type canvas_item;
uniform float r = 0.048;
uniform float ratio = 1.396;
void fragment(){
	vec2 p = UV * vec2(1.0, ratio);
	vec2 q = abs(p - vec2(0.5, ratio*0.5)) - vec2(0.5, ratio*0.5) + r;
	float d = length(max(q, 0.0)) - r;
	// un nivel más nítido del que tocaría, para leer las cartas pequeñas
	vec4 t = texture(TEXTURE, UV, -0.8);
	COLOR.rgb = t.rgb * (COLOR.rgb / max(texture(TEXTURE, UV).rgb, vec3(0.004)));
	COLOR.a *= 1.0 - smoothstep(-fwidth(d), 0.0, d);
}"""
		_round = ShaderMaterial.new()
		_round.shader = s
	return _round
static var _round: ShaderMaterial

static var _back: Texture2D
## Reverso propio: un tablero de cuatro sillas alrededor de una mesa.
static func back() -> Texture2D:
	if _back == null:
		var im: Image = load("res://back.png").get_image()
		im.decompress()
		im.generate_mipmaps()
		_back = ImageTexture.create_from_image(im)
	return _back

## Tapete de tela: el arte con esquinas redondas, trama y costura.
## Las ilustraciones miden 626 píxeles: se enseñan a un tamaño que aguanten y
## alrededor se funden con ellas mismas desenfocadas. El color va suavizado
## aparte para que no se vean los cuadritos del JPG.
const ART := """
vec3 art_clean(sampler2D t, vec2 uv, float k) {
	vec3 s = textureLod(t, uv, 0.0).rgb;
	vec3 m = textureLod(t, uv, k + 1.2).rgb;
	float l = dot(s - m, vec3(0.299, 0.587, 0.114));
	return clamp(m + l * 1.18, 0.0, 1.0);
}
vec3 art_soft(sampler2D t, vec2 uv, float k) {
	vec3 a = vec3(0.0);
	for (int i = 0; i < 12; i++) {
		float an = float(i) * 2.399;
		a += textureLod(t, clamp(uv + vec2(cos(an), sin(an) * 1.37) * 0.028 * sqrt(float(i) + 0.5), 0.02, 0.98), k + 3.6).rgb;
	}
	return a / 12.0;
}
"""

static func cloth() -> ShaderMaterial:
	if _cloth == null:
		_cloth = Shader.new()
		_cloth.code = """
shader_type canvas_item;
uniform vec2 box = vec2(800.0, 300.0);
uniform vec4 stitch : source_color = vec4(0.9, 0.75, 0.4, 0.5);
uniform float dark = 0.5;
uniform float lit = 0.0;
uniform float left = 0.0;
uniform float full = 0.0;
varying vec2 px;
""" + ART + """
void vertex(){ px = VERTEX; }
void fragment(){
	vec2 h = box * 0.5 - 4.0;
	vec2 q = abs(px - box * 0.5) - h + 4.0;
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 4.0;
	vec2 ts = 1.0 / TEXTURE_PIXEL_SIZE;
	float asp = ts.x / ts.y;
	float k = max(0.0, log2(ts.x / 626.0));
	float cover = max(box.x, box.y * asp);
	vec2 mid = vec2(box.x * 0.5, box.y * 0.5);
	float w = cover;
	if (full < 0.5) {
		w = min(cover, box.y * asp * 1.3);
		mid.x = w < cover ? (left + box.x) * 0.5 : mid.x;
	}
	vec2 uv = (px - mid) / vec2(w, w / asp) + 0.5;
	vec3 c = full > 0.5 ? texture(TEXTURE, uv).rgb : art_clean(TEXTURE, uv, k);
	if (w < cover) {
		vec2 wide = (px - box * 0.5) / vec2(cover, cover / asp) + 0.5;
		float edge = smoothstep(0.0, 0.22, uv.x) * smoothstep(1.0, 0.78, uv.x);
		c = mix(art_soft(TEXTURE, wide, k), c, edge);
	}
	c = mix(c, vec3(dot(c, vec3(0.3, 0.6, 0.1))), 0.22) * (1.0 - dark);
	c *= 1.0 + 0.05 * sin(px.x * 2.2) * sin(px.y * 2.2);
	c *= mix(0.62, 1.0, smoothstep(0.0, 70.0, -d));
	float along = q.x > q.y ? px.y : px.x;
	float dash = smoothstep(0.62, 0.55, fract(along / 13.0));
	c = mix(c, stitch.rgb, stitch.a * dash * (1.0 - smoothstep(0.6, 1.5, abs(d + 8.0))));
	c = mix(c, stitch.rgb, lit * (1.0 - smoothstep(1.4, 2.4, abs(d + 2.0))));
	float a = 1.0 - smoothstep(-1.0, 0.0, d);
	COLOR = vec4(c * a, a + (1.0 - a) * 0.5 * (1.0 - smoothstep(0.0, 4.0, d)));
}"""
	var m := ShaderMaterial.new()
	m.shader = _cloth
	return m
static var _cloth: Shader

static func felt() -> Texture2D:
	if _felt == null:
		var im := Image.create(4, 3, false, Image.FORMAT_RGB8)
		im.fill(FELT.lightened(0.12))
		_felt = ImageTexture.create_from_image(im)
	return _felt
static var _felt: Texture2D
