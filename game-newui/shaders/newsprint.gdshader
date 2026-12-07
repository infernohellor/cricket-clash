shader_type canvas_item;
// Aged newsprint: warm paper with fibres, darker edges and a soft fold.
uniform vec3 paper : source_color = vec3(0.945, 0.922, 0.871);
uniform vec2 size = vec2(1360.0, 3000.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	vec2 px = UV * size;
	float grain = noise(px * vec2(0.9, 0.35)) * 0.5 + noise(px * 0.06) * 0.5;
	float edge = min(min(px.x, size.x - px.x), min(px.y, size.y - px.y));
	float age = 1.0 - smoothstep(0.0, 90.0, edge);
	float fold = exp(-pow((px.x - size.x * 0.5) / 14.0, 2.0));
	vec3 c = paper * (1.0 - 0.055 * (grain - 0.5) * 2.0 * 0.6);
	c = mix(c, paper * vec3(0.86, 0.80, 0.68), age * 0.35);
	c *= 1.0 - fold * 0.018;
	COLOR = vec4(c, COLOR.a);
}
