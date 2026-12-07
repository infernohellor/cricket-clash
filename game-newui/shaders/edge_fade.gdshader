shader_type canvas_item;
// Fades a picture out towards its left and bottom edges (alpha, so it blends
// into whatever is behind it).
uniform float left = 0.38;
uniform float bottom = 0.42;

void fragment() {
	COLOR.a *= smoothstep(0.0, left, UV.x) * smoothstep(1.0, 1.0 - bottom, UV.y);
}
