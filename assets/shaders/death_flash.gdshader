shader_type canvas_item;
// Paints a sprite one flat colour, keeping its outline (lethal hit flash).

uniform vec4 flash_color : source_color = vec4(1.0);

void fragment() {
	COLOR = vec4(flash_color.rgb, COLOR.a);
}
