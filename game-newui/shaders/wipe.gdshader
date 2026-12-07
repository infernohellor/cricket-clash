shader_type canvas_item;
// Diagonal transition wipe. progress 0..1 covers the screen, 1..2 uncovers it.
uniform float progress = 0.0;
uniform vec4 base_color : source_color = vec4(0.02, 0.03, 0.07, 1.0);
uniform vec4 edge_color : source_color = vec4(0.96, 0.76, 0.32, 1.0);

void fragment() {
	float d = UV.x * 0.8 + (1.0 - UV.y) * 0.2;      // 0..1 diagonal coordinate
	float cover = progress <= 1.0 ? progress * 1.3 : 1.3;
	float uncover = progress <= 1.0 ? -1.0 : (progress - 1.0) * 1.3;
	float inside = step(d, cover) * step(uncover, d);
	float edge = smoothstep(0.035, 0.0, abs(d - cover)) * step(progress, 1.0)
	           + smoothstep(0.035, 0.0, abs(d - uncover)) * step(1.0, progress);
	vec4 c = base_color;
	c.rgb += edge_color.rgb * edge * 0.9;
	COLOR = vec4(c.rgb, max(inside, edge * 0.9) * step(0.0001, progress));
}
