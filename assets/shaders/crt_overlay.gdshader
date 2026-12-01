shader_type canvas_item;
// Full-screen arcade monitor overlay: scanlines + vignette + faint flicker.
// Drawn on a transparent ColorRect, so it only darkens what is underneath.

uniform float scanline_strength : hint_range(0.0, 1.0) = 0.16;
uniform float scanline_period_px = 3.0;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.6;
uniform float flicker_strength : hint_range(0.0, 0.2) = 0.025;

void fragment() {
	float line = 0.5 + 0.5 * sin(FRAGCOORD.y * 6.2831853 / scanline_period_px);
	float edge = distance(SCREEN_UV, vec2(0.5));
	float vignette = smoothstep(0.32, 0.78, edge) * vignette_strength;
	float flicker = flicker_strength * (0.5 + 0.5 * sin(TIME * 47.0));
	float a = clamp(line * scanline_strength + vignette + flicker, 0.0, 0.95);
	COLOR = vec4(0.0, 0.0, 0.0, a);
}
