shader_type canvas_item;
// The survivor's eyes opening: eyelids, blurred sight, and a dark arena lit
// only around him. The outro uses the same darkness, plus light from a door
// opening off screen.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float eyes_open = 0.0;   // 0 shut, 1 fills the height, 2 lids out of view
uniform float blur = 0.0;        // radius in screen pixels at 648 high
uniform float lights = 0.0;      // 0 dark arena, 1 normal
uniform float flicker = 1.0;
uniform vec2 spot_center = vec2(0.5);
uniform vec2 spot_radius = vec2(0.3);
uniform float door_light = 0.0;  // 0 closed, 1 open
uniform vec2 door_dir = vec2(1.0, 0.0);

void fragment() {
	vec3 col = texture(screen_tex, SCREEN_UV).rgb;
	if (blur > 0.2) {
		vec2 px = vec2(1.0 / 1152.0, 1.0 / 648.0) * blur;
		float total = 1.0;
		for (int i = 1; i < 32; i++) {
			float r = sqrt(float(i) / 32.0) * 1.8;
			float a = float(i) * 2.39996;
			float w = exp(-r * r * 0.6);
			col += texture(screen_tex, SCREEN_UV + vec2(cos(a), sin(a)) * r * px).rgb * w;
			total += w;
		}
		col /= total;
	}
	vec2 d = (UV - spot_center) / spot_radius;
	float ambient = mix(0.10, 1.0, lights);
	col *= clamp(ambient + (1.0 - ambient) * exp(-dot(d, d)) * 1.05, 0.0, 1.0) * mix(flicker, 1.0, lights);
	if (door_light > 0.0) {
		vec2 from_center = UV - 0.5;
		float toward = clamp(dot(from_center, door_dir) * 2.0, 0.0, 1.0);
		float off_axis = dot(UV - spot_center, vec2(-door_dir.y, door_dir.x)) / (0.22 + 0.18 * door_light);
		float shaft = pow(toward, 1.3) * exp(-off_axis * off_axis) * door_light;
		col = col * (1.0 + 0.5 * shaft) + vec3(0.12, 0.19, 0.185) * shaft;
	}
	if (eyes_open < 1.85) {
		float across = (UV.x - 0.5) / 0.62;
		float lid = abs(UV.y - 0.5) * 2.0 / max(eyes_open, 0.001) + across * across;
		col *= clamp((1.05 - lid) * 4.0, 0.0, 1.0);
	}
	COLOR = vec4(col, 1.0);
}
