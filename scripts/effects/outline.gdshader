shader_type canvas_item;

// A line round the sprite's body in one colour, as HoMM3 draws round a stack
// in battle (its own art has that line only in the standing frames). The quad
// grows by the line's width, so the line shows past the frame's own edge.
// region is the frame's place in its texture (UV: x, y, width, height), set for
// each frame by UnitSprite; nothing outside it is read, so a neighbouring
// frame of the sheet never shows. flash_color paints the sprite as
// flash.gdshader does, so a hit's flash keeps the line.
uniform vec4 outline_color : source_color = vec4(1.0, 0.84, 0.0, 1.0);
// In the art's own pixels, up to 3.
uniform float outline_width = 1.0;
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);
// Pixels at least this opaque are body; the shadow is fainter and gets no line.
uniform float body_alpha = 0.7;
// How much darker the line gets at the low point of its pulse, 0 for none.
uniform float pulse = 0.0;
uniform float pulse_seconds = 1.0;
uniform vec4 flash_color : source_color = vec4(0.0);

varying vec4 tint;

void vertex() {
	tint = COLOR;
	vec2 corner = step(region.xy + region.zw * 0.5, UV) * 2.0 - 1.0;
	VERTEX += corner * outline_width;
	UV += corner * outline_width * TEXTURE_PIXEL_SIZE;
}

// 1 inside the frame's region, 0 outside.
float inside(vec2 uv) {
	vec2 within = step(region.xy, uv) * step(uv, region.xy + region.zw);
	return within.x * within.y;
}

void fragment() {
	vec4 own = texture(TEXTURE, UV) * inside(UV);
	own.rgb = mix(own.rgb, flash_color.rgb, flash_color.a);
	COLOR = own * tint;
	if (own.a < body_alpha) {
		float reach = outline_width * outline_width + 0.5;
		bool beside = false;
		for (int x = -3; x <= 3; x++) {
			for (int y = -3; y <= 3; y++) {
				vec2 step_to = vec2(float(x), float(y));
				vec2 at = UV + step_to * TEXTURE_PIXEL_SIZE;
				if (dot(step_to, step_to) <= reach && texture(TEXTURE, at).a * inside(at) >= body_alpha) {
					beside = true;
				}
			}
		}
		if (beside) {
			float low = 0.5 + 0.5 * sin(TIME * 6.2831853 / max(pulse_seconds, 0.01));
			COLOR = vec4(outline_color.rgb * (1.0 - pulse * low), outline_color.a * tint.a);
		}
	}
}
