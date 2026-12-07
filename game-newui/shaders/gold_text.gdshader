shader_type canvas_item;
// Metallic headline text (gold by default; colours are uniforms): vertical gradient + travelling HDR sheen.
// Works on Labels: COLOR.a (the glyph) is used as the mask.
uniform float y_top = 0.0;      // canvas y of the text top
uniform float y_bottom = 150.0; // canvas y of the text bottom
uniform float sheen = -1.0;     // canvas x of the sheen band (animate it)
uniform float sheen_width = 140.0;
uniform float glow = 1.0;
uniform vec4 top_color = vec4(1.0, 0.95, 0.78, 1.0);
uniform vec4 mid_color = vec4(0.96, 0.74, 0.27, 1.0);
uniform vec4 low_color = vec4(0.62, 0.38, 0.06, 1.0);
uniform vec4 line_color = vec4(1.0, 0.9, 0.6, 1.0);
uniform vec4 sheen_color = vec4(1.0, 0.875, 0.625, 1.0);
varying vec2 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	float t = clamp((world.y - y_top) / max(1.0, y_bottom - y_top), 0.0, 1.0);
	vec3 top = top_color.rgb;
	vec3 mid = mid_color.rgb;
	vec3 low = low_color.rgb;
	vec3 g = t < 0.5 ? mix(top, mid, t * 2.0) : mix(mid, low, (t - 0.5) * 2.0);
	// thin bright horizon line across the middle of the letters
	g += line_color.rgb * smoothstep(0.03, 0.0, abs(t - 0.52)) * 0.35;
	float band = smoothstep(sheen_width, 0.0, abs(world.x + (world.y - y_top) * 0.4 - sheen));
	g = g * glow + sheen_color.rgb * 1.6 * band;
	COLOR = vec4(g, COLOR.a);
}
