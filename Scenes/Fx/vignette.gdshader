shader_type canvas_item;
// Dark vignette over a background: clear in the middle, `edge_alpha` black at the border.

uniform float edge_alpha : hint_range(0.0, 1.0) = 0.5;
// Distance from the centre (0) to the border (1) where the darkening starts.
uniform float inner_radius : hint_range(0.0, 1.0) = 0.45;

void fragment() {
	vec2 offset = (UV - 0.5) * 2.0;
	float shade = smoothstep(inner_radius, 1.0, length(offset));
	COLOR = vec4(0.0, 0.0, 0.0, edge_alpha * shade);
}
