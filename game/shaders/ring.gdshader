// Magic circles and shockwave rings: one quad each. INSTANCE_CUSTOM: line width as a share of the radius, 1 = with star.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
varying flat vec4 prm;
varying flat vec4 tone;
#include "res://shaders/slip.gdshaderinc"
void vertex() {
	prm = INSTANCE_CUSTOM;
	tone = COLOR;
	mat4 m = MODELVIEW_MATRIX;
	m[3].xyz += mat3(VIEW_MATRIX) * carried(MODEL_MATRIX[3].xyz);
	MODELVIEW_MATRIX = m;
}
float seg(vec2 p, vec2 a, vec2 b) { vec2 d = b - a; return length(p - a - d * clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0)); }
float rnd(float n) { return fract(sin(n * 91.7) * 4373.1); }
// One invented letter per cell, assembled from a stem and three optional strokes.
float rune(vec2 q, float id) {
	float d = seg(q, vec2(0.0, -.7), vec2(0.0, .7));
	float s = rnd(id) > .5 ? 1.0 : -1.0;
	if (rnd(id + 3.0) > .3) d = min(d, seg(q, vec2(0.0, .7), vec2(.5 * s, .15)));
	if (rnd(id + 5.0) > .4) d = min(d, seg(q, vec2(-.45 * s, .1), vec2(.45 * s, -.35)));
	if (rnd(id + 8.0) > .5) d = min(d, seg(q, vec2(0.0, -.7), vec2(-.5 * s, -.2)));
	return d;
}
void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * 1.25;
	float r = length(p), px = max(fwidth(r), 1e-4), w = max(prm.x, px * .8);
	float d = abs(r - 1.0);
	// Most pixels inside a large blast cover the empty centre.
	if (r > 1.245 || (prm.y < .5 && r < .55 && d > w * 22.0)) discard;
	float v = clamp((w - d) / px + .5, 0.0, 1.0) * min(1.0, prm.x / px + .35) + .3 * exp(-d / (w * 5.0));
	v += .10 * smoothstep(.55, 1.0, r) * step(r, 1.0) * max(0.0, 1.0 - prm.y); // a thin sheet of light trails the edge
	// the front breaks into brighter and darker arcs
	v *= .82 + .3 * sin(atan(p.y, p.x) * 5.0 + TIME * 3.0) * sin(atan(p.y, p.x) * 3.0 - TIME * 1.9);
	if (prm.y > 1.5) { // her seal: three locked circles in a broken ring, letters between
		float spin = TIME * .8, ang = atan(p.y, p.x);
		float gaps = smoothstep(.10, .16, abs(fract(ang / TAU * 3. + TIME * .1) - .5)); // the ring stands open in three places
		v *= gaps;
		vec2 h = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * p;
		float knot = 9.;
		for (int k = 0; k < 3; k++) {
			float a = float(k) * 2.094395 + .5236;
			knot = min(knot, abs(length(h - .36 * vec2(cos(a), sin(a))) - .36));
		}
		v += .85 * clamp((w * .7 - knot) / px + .5, 0., 1.) + .2 * exp(-knot / (w * 4.));
		float inner = abs(r - .8);
		v += (.7 * clamp((w * .6 - inner) / px + .5, 0., 1.) + .14 * exp(-inner / (w * 4.))) * smoothstep(.05, .09, abs(fract(ang / TAU * 6. - TIME * .16) - .5));
		float turn = ang / TAU * 15. - TIME * .8;
		vec2 cell = vec2((fract(turn) - .5) * 3.2, (r - .9) / .07);
		if (abs(cell.y) < 1.2) v += clamp(1. - px * 22., 0., 1.) * 1.3 * smoothstep(.24, .08, rune(cell, mod(floor(turn), 15.) + 31.));
		// thorns point outwards from the openings
		float third = abs(mod(ang + TIME * .1 * TAU, 2.094395) - 1.047198);
		float thorn = max(third * r * 2.7 - (1.2 - r) * .5, .93 - r);
		if (prm.z < .5) v += 1.1 * clamp(-thorn / px + .5, 0., 1.);
	} else if (prm.y > .5) {
		float spin = TIME * .35;
		vec2 h = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * p;
		float star = 9.0;
		for (int k = 0; k < 3; k++) {
			float a = float(k) * 1.047198;
			vec2 n = vec2(cos(a), sin(a));
			star = min(star, abs(abs(dot(h, n)) - .4) + 9.0 * step(.693, abs(dot(h, vec2(-n.y, n.x)))));
		}
		v += .7 * clamp((w * .54 - star) / px + .5, 0.0, 1.0) + .16 * exp(-star / (w * 4.0));
		// two thin inner rings hold a band of letters that turns against the star
		float inner = min(abs(r - .8), abs(r - .3));
		v += .55 * clamp((w * .4 - inner) / px + .5, 0.0, 1.0) + .1 * exp(-inner / (w * 4.0));
		float turn = atan(p.y, p.x) / TAU * 20.0 + TIME * .5;
		vec2 cell = vec2((fract(turn) - .5) * 3.0, (r - .9) / .058);
		float letters = clamp(1.0 - px * 26.0, 0.0, 1.0);
		if (letters > .0 && abs(cell.y) < 1.2) v += letters * 1.15 * smoothstep(.2, .06, rune(cell, mod(floor(turn), 20.0)));
		float a = mod(atan(h.y, h.x) + .523599, 1.047198) - .523599;
		v += 1.5 * exp(-length(vec2(cos(a), sin(a)) * r - vec2(.8, 0.0)) * 21.0);
	}
	ALBEDO = tone.rgb * v * 1.5 + vec3(1.0, .7, .55) * pow(clamp(v - .75, 0.0, 1.0), 2.0) * .35;
	ALPHA = tone.a * (1.0-smoothstep(1.08, 1.245, r));
}
