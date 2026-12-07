shader_type canvas_item;
render_mode blend_add;
// Rotating god-ray burst (star reveals, trophies, big moments).
uniform vec4 ray_color : source_color = vec4(1.0, 0.8, 0.35, 1.0);
uniform float intensity = 1.0;
uniform float rays = 14.0;
uniform float speed = 0.15;

void fragment() {
	vec2 d = UV - 0.5;
	float r = length(d) * 2.0;
	float a = atan(d.y, d.x);
	float beams = pow(0.5 + 0.5 * sin(a * rays + TIME * speed * 6.2831), 6.0);
	beams += pow(0.5 + 0.5 * sin(a * rays * 0.5 - TIME * speed * 4.0 + 1.3), 10.0) * 0.6;
	float fall = smoothstep(1.0, 0.0, r);
	float core = exp(-r * 5.0) * 0.8;
	COLOR = vec4(ray_color.rgb * (beams * fall * 0.6 + core) * intensity, 1.0);
}
