shader_type canvas_item;
// Frosted-glass dimmer for overlays: blurs and darkens what is behind it.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount = 1.0;
uniform vec4 tint : source_color = vec4(0.02, 0.04, 0.09, 1.0);

void fragment() {
	vec3 blurred = textureLod(screen_tex, SCREEN_UV, 3.5 * amount).rgb;
	COLOR = vec4(mix(blurred, tint.rgb, 0.62 * amount), amount);
}
