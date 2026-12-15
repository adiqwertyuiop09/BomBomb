shader_type canvas_item;
// Reveals the blood art splat by splat. timing_map holds the moment each pixel
// lands (red 0..1 = 0..MAP_SECONDS). A darker mirrored copy lands a little later
// behind it, so more of the screen ends up covered.

uniform float elapsed = 0.0;
uniform sampler2D timing_map : filter_nearest;

const float MAP_SECONDS = 1.5;
const float BACK_DELAY = 0.3;

void fragment() {
	vec2 mirrored = vec2(1.0 - UV.x, UV.y);
	vec4 front = texture(TEXTURE, UV);
	vec4 back = texture(TEXTURE, mirrored);
	float front_on = front.a * step(texture(timing_map, UV).r * MAP_SECONDS, elapsed - 0.001);
	float back_on = back.a * step(texture(timing_map, mirrored).r * MAP_SECONDS + BACK_DELAY, elapsed);
	// Red film over everything that is still clear.
	vec4 result = vec4(0.23, 0.0, 0.0, 0.38 * smoothstep(0.0, 0.6, elapsed));
	result = mix(result, vec4(back.rgb * 0.6, 0.92), back_on);
	result = mix(result, vec4(front.rgb, 1.0), front_on);
	COLOR = result;
}
