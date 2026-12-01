class_name TitleLogo
extends Control
## Arcade-style title: chunky outlined letters with a hard drop shadow and a
## yellow-to-orange gradient fill, bobbing in a wave and flashing white now
## and then like an attract screen.
##
## Shadow + outline are drawn on this node; the fill is drawn on a child layer
## whose shader paints a vertical gradient (text glyph UVs can't do that).

const FILL_SHADER: String = """
shader_type canvas_item;
uniform vec4 top_color : source_color = vec4(1.0, 0.86, 0.3, 1.0);
uniform vec4 bottom_color : source_color = vec4(1.0, 0.45, 0.1, 1.0);
uniform float band_top = 0.0;
uniform float band_bottom = 100.0;
uniform float flash = 0.0;
varying float local_y;
void vertex() {
	local_y = VERTEX.y;
}
void fragment() {
	float t = clamp((local_y - band_top) / max(band_bottom - band_top, 1.0), 0.0, 1.0);
	// Hard two-band split with a short blend, like old arcade logo palettes.
	t = smoothstep(0.45, 0.62, t);
	vec3 col = mix(top_color.rgb, bottom_color.rgb, t);
	col = mix(col, vec3(1.0), flash);
	COLOR = vec4(col, COLOR.a);
}
"""

@export var text: String = "BOMBOMB"
@export var font_size: int = 96
@export var top_color: Color = Color("#ffe14d")
@export var bottom_color: Color = Color("#ff7a1a")
@export var outline_color: Color = Color("#0a0608")
@export var shadow_color: Color = Color("#8c1c13")
@export var outline_size: int = 20
@export var shadow_offset: Vector2 = Vector2(0, 9)
@export var letter_spacing: float = 6.0
@export var wave_height: float = 7.0
@export var wave_speed: float = 3.2

var _time: float = 0.0
var _flash: float = 0.0
var _next_flash: float = 3.0
var _fill_layer: Control
var _fill_mat: ShaderMaterial


func _ready() -> void:
	_fill_layer = Control.new()
	_fill_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	var shader := Shader.new()
	shader.code = FILL_SHADER
	_fill_mat = ShaderMaterial.new()
	_fill_mat.shader = shader
	_fill_layer.material = _fill_mat
	add_child(_fill_layer)
	_fill_layer.draw.connect(_draw_fill)


func _process(delta: float) -> void:
	_time += delta
	_next_flash -= delta
	if _next_flash <= 0.0:
		_next_flash = randf_range(4.0, 7.0)
		_flash = 1.0
	_flash = maxf(0.0, _flash - delta * 2.5)
	queue_redraw()
	if _fill_layer != null:
		_fill_layer.queue_redraw()


func _get_minimum_size() -> Vector2:
	return Vector2(0.0, float(font_size) * 1.2 + shadow_offset.y + wave_height)


## Position of each letter this frame (shared by both layers so they line up).
func _letter_positions(font: Font) -> Array[Vector2]:
	var widths: Array[float] = []
	var total: float = 0.0
	for ch in text:
		var w: float = font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		widths.append(w)
		total += w
	total += letter_spacing * float(text.length() - 1)

	var ascent: float = font.get_ascent(font_size)
	var base_y: float = (size.y - shadow_offset.y + ascent - font.get_descent(font_size)) * 0.5 + wave_height * 0.5
	var x: float = (size.x - total) * 0.5
	var out: Array[Vector2] = []
	for i in range(text.length()):
		var y: float = base_y - absf(sin(_time * wave_speed - float(i) * 0.55)) * wave_height
		out.append(Vector2(x, y))
		x += widths[i] + letter_spacing
	return out


func _draw() -> void:
	var font: Font = get_theme_default_font()
	if font == null or text.is_empty():
		return
	var positions: Array[Vector2] = _letter_positions(font)
	for i in range(text.length()):
		var ch: String = text[i]
		var p: Vector2 = positions[i]
		draw_string_outline(font, p + shadow_offset, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline_size, shadow_color)
		draw_string(font, p + shadow_offset, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, shadow_color)
		draw_string_outline(font, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline_size, outline_color)


func _draw_fill() -> void:
	var font: Font = get_theme_default_font()
	if font == null or text.is_empty():
		return
	var positions: Array[Vector2] = _letter_positions(font)
	var ascent: float = font.get_ascent(font_size)
	var cap_top: float = positions[0].y - ascent * 0.78
	_fill_mat.set_shader_parameter("top_color", top_color)
	_fill_mat.set_shader_parameter("bottom_color", bottom_color)
	_fill_mat.set_shader_parameter("band_top", cap_top - wave_height)
	_fill_mat.set_shader_parameter("band_bottom", positions[0].y + wave_height * 0.5)
	_fill_mat.set_shader_parameter("flash", _flash)
	for i in range(text.length()):
		_fill_layer.draw_string(font, positions[i], text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
