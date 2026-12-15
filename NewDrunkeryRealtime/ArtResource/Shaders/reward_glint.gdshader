shader_type canvas_item;
render_mode unshaded;

uniform float phase = 0.0;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float pulse = 0.08 + 0.12 * sin(TIME * 7.0 + phase);
	COLOR.rgb = mix(COLOR.rgb, vec3(1.0), pulse * tex.a);
}
