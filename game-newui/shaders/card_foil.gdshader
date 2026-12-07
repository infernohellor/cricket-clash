shader_type canvas_item;
// Holographic sheen that sweeps across a player card.
// strength: 0 = off, 1 = full holo (icons), ~0.4 = subtle metallic sheen.
uniform float strength = 0.5;
uniform float speed = 0.35;
uniform vec4 tint : source_color = vec4(1.0, 0.85, 0.45, 1.0);
uniform float radius = 0.045;
uniform vec2 card_size = vec2(300.0, 440.0);
uniform float hover = 0.0;

float rounded_mask(vec2 uv) {
	vec2 p = (uv - 0.5) * card_size;
	vec2 half_size = card_size * 0.5 - vec2(radius * card_size.x);
	vec2 q = abs(p) - half_size;
	float d = length(max(q, 0.0)) - radius * card_size.x;
	return clamp(0.5 - d, 0.0, 1.0);
}

void fragment() {
	float t = fract(TIME * speed + hover * 0.25);
	float band_pos = t * 2.4 - 0.7;
	float diag = UV.x * 0.75 + UV.y * 0.45;
	float band = smoothstep(0.16, 0.0, abs(diag - band_pos));
	// rainbow interference for holo cards
	vec3 holo = 0.5 + 0.5 * cos(6.2831 * (diag * 1.6 + TIME * 0.15 + vec3(0.0, 0.33, 0.67)));
	vec3 col = mix(tint.rgb, holo, clamp(strength - 0.5, 0.0, 0.5) * 1.2);
	float fine = 0.5 + 0.5 * sin((UV.x + UV.y) * 140.0 + TIME * 2.0);
	float alpha = band * (0.22 + 0.25 * strength) + fine * 0.025 * strength + hover * 0.05;
	COLOR = vec4(col, alpha * strength * rounded_mask(UV));
}
