shader_type canvas_item;
// Press photo: greyscale portrait printed as ink dots on paper.
uniform vec3 paper : source_color = vec3(0.93, 0.90, 0.83);
uniform vec3 ink : source_color = vec3(0.10, 0.09, 0.08);
uniform float dots = 70.0;
uniform float strength = 0.45;
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	float l = dot(t.rgb, vec3(0.299, 0.587, 0.114));
	l = clamp((l - 0.06) * 1.35, 0.0, 1.0);
	float aspect = TEXTURE_PIXEL_SIZE.x / TEXTURE_PIXEL_SIZE.y;
	vec2 g = vec2(UV.x, UV.y / aspect) * dots;
	g = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * g;
	float d = length(fract(g) - 0.5) * 1.6;
	float dot_ink = smoothstep(d - 0.18, d + 0.18, 1.0 - l);
	float tone = mix(1.0 - l, dot_ink, strength);
	COLOR = vec4(mix(paper, ink, tone), t.a);
}
