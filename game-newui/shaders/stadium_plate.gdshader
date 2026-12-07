shader_type canvas_item;
// The rendered stadium: spectators (mask) hop with the mood of the match,
// phones flash in the stands, and the edges fall off into the night.
uniform sampler2D mask : filter_linear;
uniform float mood = 0.15;      // 0 quiet .. 1 wild
uniform float crowd = 0.62;     // brightness of the stands
uniform vec4 tint : source_color = vec4(1.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	float m = texture(mask, UV).r;
	vec2 cell = floor(UV * vec2(360.0, 270.0));
	float r = hash(cell);
	float hop = max(0.0, sin(TIME * (5.0 + r * 4.0) + r * 6.283)) * mood * 0.0030 * m;
	vec4 c = texture(TEXTURE, UV + vec2(0.0, hop));
	float seat = smoothstep(0.02, 0.35, m);
	c.rgb *= mix(1.0, crowd + mood * 0.22, seat);
	c.rgb = mix(c.rgb, c.rgb * tint.rgb, seat * tint.a);
	float spark = step(1.0 - 0.0004 - mood * 0.0025, hash(floor(UV * vec2(900.0, 675.0)) + floor(TIME * 5.0))) * seat;
	c.rgb += spark * 0.9;
	float v = distance(UV, vec2(0.5, 0.52));
	c.rgb *= 1.0 - smoothstep(0.36, 0.72, v) * 0.75;
	COLOR = vec4(c.rgb, 1.0);
}
