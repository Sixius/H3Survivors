shader_type canvas_item;

// Gives the Morale or Luck symbol another metal's colour, keeping its light and
// shade. The sparks below it stay as they are: white pixels from white_from
// down, and every pixel from all_from down (pixels from the sprite's middle).
uniform vec4 tint : source_color = vec4(1.0);
uniform float white_from = 0.0;
uniform float all_from = 0.0;

varying float down;

void vertex() {
	down = VERTEX.y;
}

void fragment() {
	vec3 own = COLOR.rgb;
	float light = dot(own, vec3(0.3, 0.59, 0.11));
	float least = min(own.r, min(own.g, own.b));
	float spark = max(step(0.7, least) * step(white_from, down), step(all_from, down));
	vec3 metal = light < 0.5 ? tint.rgb * light * 1.7 : mix(tint.rgb * 0.85, vec3(1.0), (light - 0.5) * 1.3);
	COLOR.rgb = mix(metal, own, spark);
}
