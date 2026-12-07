shader_type canvas_item;
// Cinematic colour grade over a background: crimson-black tint, bottom fade, vignette.
uniform float dim = 0.55;
uniform vec4 tint : source_color = vec4(0.10, 0.012, 0.028, 1.0);

void fragment() {
	float v = distance(UV, vec2(0.5, 0.45));
	float vignette = smoothstep(0.35, 0.95, v);
	float bottom = smoothstep(0.55, 1.0, UV.y);
	float a = clamp(dim + vignette * 0.45 + bottom * 0.5, 0.0, 0.97);
	COLOR = vec4(tint.rgb, a);
}
