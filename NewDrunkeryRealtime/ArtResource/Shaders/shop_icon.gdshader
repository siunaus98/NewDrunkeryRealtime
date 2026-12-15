shader_type canvas_item;
render_mode unshaded;

uniform float selected : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	// A steady highlight makes the selected tool readable without flashing UI.
	float rim = 1.0 - smoothstep(0.1, 0.8, UV.x + UV.y * 0.3);
	COLOR.rgb = mix(COLOR.rgb, vec3(1.0, 0.94, 0.76), selected * rim * 0.16);
}
