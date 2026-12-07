shader_type canvas_item;
render_mode blend_add;
// Volumetric floodlight beams + lamp halos, drawn additively over the stadium.
// `power` (0..6) switches the six lights on one after another.
uniform float power = 6.0;
uniform float aspect = 1.7778;
uniform vec2 parallax = vec2(0.0);
uniform vec4 beam_color : source_color = vec4(0.55, 0.75, 1.0, 1.0);
uniform vec4 warm_color : source_color = vec4(1.0, 0.82, 0.55, 1.0);

const vec2 LIGHTS[6] = vec2[6](vec2(0.06, 0.24), vec2(0.27, 0.36), vec2(0.42, 0.40), vec2(0.62, 0.41), vec2(0.86, 0.30), vec2(0.97, 0.22));

float hash(float n) { return fract(sin(n) * 43758.5453); }

void fragment() {
	vec2 uv = UV;
	vec3 col = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		float on = clamp(power - float(i), 0.0, 1.0);
		if (on <= 0.0) continue;
		// a brief over-bright "strike" right as each lamp comes on
		float strike = 1.0 + 1.8 * (1.0 - on) * step(0.01, on);
		vec2 lp = LIGHTS[i] + parallax * 0.5;
		vec2 d = (uv - lp) * vec2(aspect, 1.0);
		float dist = length(d);
		// halo around the lamp head
		float halo = exp(-dist * 22.0) * 1.4 + exp(-dist * 6.0) * 0.18;
		// beam pointing down towards the pitch, gently swaying
		float sway = sin(TIME * 0.35 + float(i) * 1.7) * 0.08;
		vec2 target = normalize(vec2((0.5 - lp.x) * aspect * 0.55 + sway, 1.0));
		float along = dot(d, target);
		float across = abs(d.x * target.y - d.y * target.x);
		float width = 0.02 + along * 0.22;
		float beam = smoothstep(width, 0.0, across) * step(0.0, along) * exp(-along * 2.2) * 0.32;
		// slow shimmer in the haze
		beam *= 0.8 + 0.2 * sin(along * 40.0 - TIME * 1.5 + float(i));
		float flicker = 0.94 + 0.06 * sin(TIME * (7.0 + hash(float(i)) * 9.0));
		vec3 tint = mix(beam_color.rgb, warm_color.rgb, hash(float(i) + 3.0) * 0.6);
		col += tint * (halo + beam) * on * flicker * strike;
	}
	COLOR = vec4(col, 1.0);
}
