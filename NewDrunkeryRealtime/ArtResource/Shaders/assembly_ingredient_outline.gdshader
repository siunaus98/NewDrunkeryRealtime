shader_type canvas_item;
render_mode unshaded;

uniform vec4 outline_color : source_color = vec4(1.0, 0.95, 0.81, 1.0);
uniform float outline_width : hint_range(0.0, 8.0, 0.5) = 3.0;
varying vec4 item_tint;

void vertex() {
	item_tint = COLOR;
}

void fragment() {
	vec4 food = texture(TEXTURE, UV) * item_tint;
	vec2 step_uv = TEXTURE_PIXEL_SIZE * outline_width;
	vec2 directions[8] = vec2[](vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0),
		vec2(0.7071, 0.7071), vec2(-0.7071, -0.7071), vec2(0.7071, -0.7071), vec2(-0.7071, 0.7071));
	float edge = 0.0;
	for (int i = 0; i < 8; i++) {
		vec2 sample_uv = UV + directions[i] * step_uv;
		if (all(greaterThanEqual(sample_uv, vec2(0.0))) && all(lessThanEqual(sample_uv, vec2(1.0)))) {
			edge = max(edge, texture(TEXTURE, sample_uv).a);
		}
	}
	float rim_alpha = edge * (1.0 - food.a) * outline_color.a * item_tint.a;
	float alpha = food.a + rim_alpha;
	vec3 rgb = (food.rgb * food.a + outline_color.rgb * rim_alpha) / max(alpha, 0.0001);
	COLOR = vec4(rgb, alpha);
}
