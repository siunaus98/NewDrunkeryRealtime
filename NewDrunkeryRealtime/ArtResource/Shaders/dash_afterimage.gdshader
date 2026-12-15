shader_type canvas_item;
render_mode unshaded;

uniform float opacity : hint_range(0.0, 1.0) = 0.0;
uniform vec4 trail_tint : source_color = vec4(0.40, 0.76, 0.94, 1.0);

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	// Keep the character silhouette and some costume detail; never sample the screen.
	vec3 tint = mix(tex.rgb, trail_tint.rgb, 0.72);
	COLOR = vec4(tint, tex.a * opacity * COLOR.a);
}
