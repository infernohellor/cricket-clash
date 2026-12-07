shader_type canvas_item;
// Slow rolling ground fog / floodlight haze (fbm value noise).
uniform vec4 fog_color : source_color = vec4(0.62, 0.26, 0.3, 1.0);
uniform float density = 0.35;
uniform float aspect = 1.7778;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0, a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * noise(p); p *= 2.03; a *= 0.5; }
	return v;
}

void fragment() {
	vec2 p = UV * vec2(aspect, 1.0) * 2.2;
	float n = fbm(p + vec2(TIME * 0.035, TIME * 0.01));
	n = mix(n, fbm(p * 1.7 - vec2(TIME * 0.05, 0.0)), 0.5);
	float band = smoothstep(0.35, 0.95, UV.y) * 0.9 + smoothstep(0.55, 0.25, abs(UV.y - 0.45)) * 0.25;
	COLOR = vec4(fog_color.rgb, smoothstep(0.35, 0.85, n) * band * density);
}
