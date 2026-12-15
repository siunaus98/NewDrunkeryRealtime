shader_type canvas_item;
render_mode unshaded;

uniform vec4 tier_color : source_color = vec4(0.96, 0.96, 1.0, 1.0);
uniform float rim_width : hint_range(0.0, 8.0, 0.25) = 4.5;
uniform float halo_width : hint_range(0.0, 16.0, 0.5) = 10.0;
varying vec4 dish_tint;

void vertex() {
	dish_tint = COLOR;
}

void fragment() {
	vec4 food = texture(TEXTURE, UV) * dish_tint;
	vec2 directions[8] = vec2[](vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0),
		vec2(0.7071, 0.7071), vec2(-0.7071, -0.7071), vec2(0.7071, -0.7071), vec2(-0.7071, 0.7071));
	float rim = 0.0;
	float halo = 0.0;
	float middle = 0.0;
	for (int i = 0; i < 8; i++) {
		vec2 near_uv = UV + directions[i] * TEXTURE_PIXEL_SIZE * rim_width;
		vec2 far_uv = UV + directions[i] * TEXTURE_PIXEL_SIZE * halo_width;
		vec2 middle_uv = UV + directions[i] * TEXTURE_PIXEL_SIZE * (rim_width + halo_width) * 0.5;
		if (all(greaterThanEqual(near_uv, vec2(0.0))) && all(lessThanEqual(near_uv, vec2(1.0)))) {
			rim = max(rim, texture(TEXTURE, near_uv).a);
		}
		if (all(greaterThanEqual(far_uv, vec2(0.0))) && all(lessThanEqual(far_uv, vec2(1.0)))) {
			halo += texture(TEXTURE, far_uv).a / 8.0;
		}
		if (all(greaterThanEqual(middle_uv, vec2(0.0))) && all(lessThanEqual(middle_uv, vec2(1.0)))) {
			middle += texture(TEXTURE, middle_uv).a / 8.0;
		}
	}
	float edge_alpha = (rim * 0.96 + (middle * 0.50 + halo * 0.32) * (1.0 - rim)) * (1.0 - food.a) * dish_tint.a;
	float alpha = food.a + edge_alpha;
	vec3 rgb = (food.rgb * food.a + tier_color.rgb * edge_alpha) / max(alpha, 0.0001);
	COLOR = vec4(rgb, alpha);
}
