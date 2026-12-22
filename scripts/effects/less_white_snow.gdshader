shader_type canvas_item;

// Settings.less_white_snow on snowy scenery and map places: each pixel
// multiplied by tint as far as its brightness to a power, so white darkens most
// and black stays. Places take the power of 2 that TerrainGround._greyed uses on
// the ground, as the snow at their feet must match it.
uniform vec4 tint : source_color = vec4(1.0);
uniform float power = 1.0;

void fragment() {
	// COLOR already holds the texture times the modulate.
	vec4 own = COLOR;
	float bright = (own.r + own.g + own.b) / 3.0;
	COLOR = vec4(own.rgb * mix(vec3(1.0), tint.rgb, pow(bright, power)), own.a);
}
