shader_type canvas_item;
// The puzzle picture: the land in shades of grey, as HoMM3 shows it.

uniform float brightness = 1.0;

void fragment() {
	vec4 color = texture(TEXTURE, UV);
	float grey = dot(color.rgb, vec3(0.299, 0.587, 0.114)) * brightness;
	COLOR = vec4(vec3(grey), color.a) * COLOR;
}
