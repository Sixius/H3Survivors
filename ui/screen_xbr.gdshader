/*
   Hyllian's xBR-lv2 Shader

   Copyright (C) 2011-2016 Hyllian - sergiogdb@gmail.com

   Permission is hereby granted, free of charge, to any person obtaining a copy
   of this software and associated documentation files (the "Software"), to deal
   in the Software without restriction, including without limitation the rights
   to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
   copies of the Software, and to permit persons to whom the Software is
   furnished to do so, subject to the following conditions:

   The above copyright notice and this permission notice shall be included in
   all copies or substantial portions of the Software.

   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
   IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
   FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
   AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
   LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
   OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
   THE SOFTWARE.

   Incorporates some of the ideas from SABR shader. Thanks to Joshua Street.
*/

// Ported to a Godot canvas_item shader for the "HD" choice of Settings.scaling
// (see ScreenScaler), from libretro's glsl-shaders xbr/shaders/xbr-lv2.glsl.
// The original's settings are fixed at its defaults: corner rule C, smooth tips,
// small details off; the middle pixel is E0, as E is taken in Godot. Its fixed
// XBR_SCALE is the window's real enlargement here, so edges are blended over
// about one screen pixel at any size. The picture must be sampled with no
// smoothing.

shader_type canvas_item;

uniform float xbr_scale = 3.0;

const float EQ_THRESHOLD = 15.0;
const float LV2_COEFFICIENT = 2.0;
const vec3 RGBW = vec3(14.352, 28.176, 5.472);

const vec4 AO = vec4(1.0, -1.0, -1.0, 1.0);
const vec4 BO = vec4(1.0, 1.0, -1.0, -1.0);
const vec4 CO = vec4(1.5, 0.5, -0.5, 0.5);
const vec4 AX = vec4(1.0, -1.0, -1.0, 1.0);
const vec4 BX = vec4(0.5, 2.0, -0.5, -2.0);
const vec4 CX = vec4(1.0, 1.0, -0.5, 0.0);
const vec4 AY = vec4(1.0, -1.0, -1.0, 1.0);
const vec4 BY = vec4(2.0, 0.5, -2.0, -0.5);
const vec4 CY = vec4(2.0, 0.0, -1.0, 0.5);
const vec4 CI = vec4(0.25);

vec4 df(vec4 a, vec4 b) {
	return abs(a - b);
}

vec4 diff(vec4 a, vec4 b) {
	return mix(vec4(0.0), vec4(1.0), notEqual(a, b));
}

vec4 eq(vec4 a, vec4 b) {
	return step(df(a, b), vec4(EQ_THRESHOLD));
}

vec4 neq(vec4 a, vec4 b) {
	return vec4(1.0) - eq(a, b);
}

vec4 wd(vec4 a, vec4 b, vec4 c, vec4 d, vec4 e, vec4 f, vec4 g, vec4 h) {
	return df(a, b) + df(a, c) + df(d, e) + df(d, f) + 4.0 * df(g, h);
}

float c_df(vec3 c1, vec3 c2) {
	vec3 d = abs(c1 - c2);
	return d.r + d.g + d.b;
}

void fragment() {
	vec2 px_size = TEXTURE_PIXEL_SIZE;
	float dx = px_size.x;
	float dy = px_size.y;
	vec2 uv = UV;
	vec4 t1 = uv.xxxy + vec4(-dx, 0.0, dx, -2.0 * dy); // A1 B1 C1
	vec4 t2 = uv.xxxy + vec4(-dx, 0.0, dx, -dy);       //  A  B  C
	vec4 t3 = uv.xxxy + vec4(-dx, 0.0, dx, 0.0);       //  D  E  F
	vec4 t4 = uv.xxxy + vec4(-dx, 0.0, dx, dy);        //  G  H  I
	vec4 t5 = uv.xxxy + vec4(-dx, 0.0, dx, 2.0 * dy);  // G5 H5 I5
	vec4 t6 = uv.xyyy + vec4(-2.0 * dx, -dy, 0.0, dy); // A0 D0 G0
	vec4 t7 = uv.xyyy + vec4(2.0 * dx, -dy, 0.0, dy);  // C4 F4 I4

	vec4 delta = vec4(1.0 / xbr_scale);
	vec4 delta_l = vec4(0.5 / xbr_scale, 1.0 / xbr_scale, 0.5 / xbr_scale, 1.0 / xbr_scale);
	vec4 delta_u = delta_l.yxwz;

	vec2 fp = fract(uv / px_size);

	vec3 A1 = texture(TEXTURE, t1.xw).rgb;
	vec3 B1 = texture(TEXTURE, t1.yw).rgb;
	vec3 C1 = texture(TEXTURE, t1.zw).rgb;
	vec3 A = texture(TEXTURE, t2.xw).rgb;
	vec3 B = texture(TEXTURE, t2.yw).rgb;
	vec3 C = texture(TEXTURE, t2.zw).rgb;
	vec3 D = texture(TEXTURE, t3.xw).rgb;
	vec3 E0 = texture(TEXTURE, t3.yw).rgb;
	vec3 F = texture(TEXTURE, t3.zw).rgb;
	vec3 G = texture(TEXTURE, t4.xw).rgb;
	vec3 H = texture(TEXTURE, t4.yw).rgb;
	vec3 I = texture(TEXTURE, t4.zw).rgb;
	vec3 G5 = texture(TEXTURE, t5.xw).rgb;
	vec3 H5 = texture(TEXTURE, t5.yw).rgb;
	vec3 I5 = texture(TEXTURE, t5.zw).rgb;
	vec3 A0 = texture(TEXTURE, t6.xy).rgb;
	vec3 D0 = texture(TEXTURE, t6.xz).rgb;
	vec3 G0 = texture(TEXTURE, t6.xw).rgb;
	vec3 C4 = texture(TEXTURE, t7.xy).rgb;
	vec3 F4 = texture(TEXTURE, t7.xz).rgb;
	vec3 I4 = texture(TEXTURE, t7.xw).rgb;

	vec4 b = vec4(dot(B, RGBW), dot(D, RGBW), dot(H, RGBW), dot(F, RGBW));
	vec4 c = vec4(dot(C, RGBW), dot(A, RGBW), dot(G, RGBW), dot(I, RGBW));
	vec4 d = b.yzwx;
	vec4 e = vec4(dot(E0, RGBW));
	vec4 f = b.wxyz;
	vec4 g = c.zwxy;
	vec4 h = b.zwxy;
	vec4 i = c.wxyz;

	vec4 i4 = vec4(dot(I4, RGBW), dot(C1, RGBW), dot(A0, RGBW), dot(G5, RGBW));
	vec4 i5 = vec4(dot(I5, RGBW), dot(C4, RGBW), dot(A1, RGBW), dot(G0, RGBW));
	vec4 h5 = vec4(dot(H5, RGBW), dot(F4, RGBW), dot(B1, RGBW), dot(D0, RGBW));
	vec4 f4 = h5.yzwx;

	// The lines below which the colour is blended in.
	vec4 fx = AO * fp.y + BO * fp.x;
	vec4 fx_l = AX * fp.y + BX * fp.x;
	vec4 fx_u = AY * fp.y + BY * fp.x;

	vec4 irlv0 = diff(e, f) * diff(e, h);
	vec4 irlv1 = irlv0 * (neq(f, b) * neq(f, c) + neq(h, d) * neq(h, g)
			+ eq(e, i) * (neq(f, f4) * neq(f, i4) + neq(h, h5) * neq(h, i5)) + eq(e, g) + eq(e, c));
	vec4 irlv2l = diff(e, g) * diff(d, g);
	vec4 irlv2u = diff(e, c) * diff(b, c);

	vec4 fx45i = clamp((fx + delta - CO - CI) / (2.0 * delta), 0.0, 1.0);
	vec4 fx45 = clamp((fx + delta - CO) / (2.0 * delta), 0.0, 1.0);
	vec4 fx30 = clamp((fx_l + delta_l - CX) / (2.0 * delta_l), 0.0, 1.0);
	vec4 fx60 = clamp((fx_u + delta_u - CY) / (2.0 * delta_u), 0.0, 1.0);

	vec4 wd1 = wd(e, c, g, i, h5, f4, h, f);
	vec4 wd2 = wd(h, d, i5, f, i4, b, e, i);

	vec4 edri = step(wd1, wd2) * irlv0;
	vec4 edr = step(wd1 + vec4(0.1), wd2) * step(vec4(0.5), irlv1);
	vec4 edr_l = step(LV2_COEFFICIENT * df(f, g), df(h, c)) * irlv2l * edr;
	vec4 edr_u = step(LV2_COEFFICIENT * df(h, c), df(f, g)) * irlv2u * edr;

	fx45 = edr * fx45;
	fx30 = edr_l * fx30;
	fx60 = edr_u * fx60;
	fx45i = edri * fx45i;

	vec4 px = step(df(e, f), df(e, h));
	vec4 maximos = max(max(fx30, fx60), max(fx45, fx45i));

	vec3 res1 = E0;
	res1 = mix(res1, mix(H, F, px.x), maximos.x);
	res1 = mix(res1, mix(B, D, px.z), maximos.z);

	vec3 res2 = E0;
	res2 = mix(res2, mix(F, B, px.y), maximos.y);
	res2 = mix(res2, mix(D, H, px.w), maximos.w);

	COLOR = vec4(mix(res1, res2, step(c_df(E0, res1), c_df(E0, res2))), 1.0);
}
