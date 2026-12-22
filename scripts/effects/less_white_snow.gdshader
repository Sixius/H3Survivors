shader_type canvas_item;

// Settings.less_white_snow on snowy art: each pixel multiplied by tint as far
// as its brightness squared, so white greys most and dark parts hardly change
// (TerrainGround.greyed does the same to the ground's own art).
uniform vec4 tint : source_color = vec4(1.0);

void fragment() {
	// COLOR already holds the texture times the modulate.
	vec4 own = COLOR;
	float bright = (own.r + own.g + own.b) / 3.0;
	COLOR = vec4(own.rgb * mix(vec3(1.0), tint.rgb, bright * bright), own.a);
}
