class_name TitleLogo
extends Control
## Static arcade logo: chunky outlined letters, a hard drop shadow and a
## two-band fill taken from the explosion sprite (fuse yellow over flame orange).
##
## Shadow + outline are drawn on this node; the fill is drawn on a child layer
## whose shader splits it into two bands (text glyph UVs can't do that).

const FILL_SHADER: String = """
shader_type canvas_item;
uniform vec4 top_color : source_color = vec4(1.0, 0.82, 0.25, 1.0);
uniform vec4 bottom_color : source_color = vec4(1.0, 0.42, 0.1, 1.0);
uniform float band_top = 0.0;
uniform float band_bottom = 100.0;
varying float local_y;
void vertex() {
	local_y = VERTEX.y;
}
void fragment() {
	float t = clamp((local_y - band_top) / max(band_bottom - band_top, 1.0), 0.0, 1.0);
	t = step(0.55, t);
	COLOR = vec4(mix(top_color.rgb, bottom_color.rgb, t), COLOR.a);
}
"""

@export var text: String = "BOMBOMB":
	set(value):
		text = value
		_refresh()
@export var font_size: int = 92:
	set(value):
		font_size = value
		_refresh()
@export var horizontal_alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT:
	set(value):
		horizontal_alignment = value
		_refresh()
@export var top_color: Color = Color("#ffd23f")       # explosion / fuse yellow
@export var bottom_color: Color = Color("#ff6a1a")    # explosion flame orange
@export var outline_color: Color = Color("#181d23")   # UI surface
@export var shadow_color: Color = Color("#d92b2b")    # explosion edge red
@export var outline_size: int = 18
@export var shadow_offset: Vector2 = Vector2(0, 8)
@export var letter_spacing: float = 4.0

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
	resized.connect(_refresh)


func _refresh() -> void:
	update_minimum_size()
	queue_redraw()
	if _fill_layer != null:
		_fill_layer.queue_redraw()


func _get_minimum_size() -> Vector2:
	var font: Font = get_theme_default_font()
	var width: float = 0.0
	if font != null and not text.is_empty():
		width = _text_width(font) + float(outline_size)
	return Vector2(width, float(font_size) * 1.15 + shadow_offset.y)


func _text_width(font: Font) -> float:
	var total: float = 0.0
	for ch in text:
		total += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	return total + letter_spacing * float(text.length() - 1)


## Baseline position of each letter (shared by both layers so they line up).
func _letter_positions(font: Font) -> Array[Vector2]:
	var total: float = _text_width(font)
	var x: float = float(outline_size) * 0.5
	if horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
		x = (size.x - total) * 0.5
	elif horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		x = size.x - total - float(outline_size) * 0.5
	var ascent: float = font.get_ascent(font_size)
	var y: float = (size.y - shadow_offset.y + ascent - font.get_descent(font_size)) * 0.5
	var out: Array[Vector2] = []
	for ch in text:
		out.append(Vector2(x, y))
		x += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + letter_spacing
	return out


func _draw() -> void:
	var font: Font = get_theme_default_font()
	if font == null or text.is_empty():
		return
	var positions: Array[Vector2] = _letter_positions(font)
	for i in range(text.length()):
		var p: Vector2 = positions[i]
		draw_string_outline(font, p + shadow_offset, text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline_size, shadow_color)
		draw_string(font, p + shadow_offset, text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, shadow_color)
		draw_string_outline(font, p, text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline_size, outline_color)


func _draw_fill() -> void:
	var font: Font = get_theme_default_font()
	if font == null or text.is_empty():
		return
	var positions: Array[Vector2] = _letter_positions(font)
	var ascent: float = font.get_ascent(font_size)
	_fill_mat.set_shader_parameter("top_color", top_color)
	_fill_mat.set_shader_parameter("bottom_color", bottom_color)
	_fill_mat.set_shader_parameter("band_top", positions[0].y - ascent * 0.75)
	_fill_mat.set_shader_parameter("band_bottom", positions[0].y)
	for i in range(text.length()):
		_fill_layer.draw_string(font, positions[i], text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
