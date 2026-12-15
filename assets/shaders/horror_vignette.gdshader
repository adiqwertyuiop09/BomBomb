shader_type canvas_item;
// Dark screen edges, plus a crimson border that pulses when the player is hurt.

uniform float darkness : hint_range(0.0, 1.0) = 0.5;
uniform float hurt : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 from_center = abs(UV - 0.5) * 2.0;
	float edge = smoothstep(0.55, 1.35, length(from_center));
	vec2 to_edge = (1.0 - from_center) * 0.5 * vec2(1152.0, 648.0);
	float border = 1.0 - smoothstep(0.0, 70.0, min(to_edge.x, to_edge.y));
	float dark_a = edge * darkness;
	float hurt_a = border * hurt * 0.75;
	float a = dark_a + hurt_a * (1.0 - dark_a);
	COLOR = vec4(vec3(0.62, 0.02, 0.04) * hurt_a / max(a, 0.001), a);
}
