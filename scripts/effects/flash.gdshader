shader_type canvas_item;

// Paints the sprite's pixels toward one color; the alpha says how far.
uniform vec4 flash_color : source_color = vec4(1.0);

void fragment() {
	COLOR.rgb = mix(COLOR.rgb, flash_color.rgb, flash_color.a);
}
