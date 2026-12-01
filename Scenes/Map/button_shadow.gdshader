shader_type canvas_item;

uniform vec4 shadow_tint : source_color;

void fragment() {
	COLOR = vec4(shadow_tint.rgb, COLOR.a * shadow_tint.a);
}
