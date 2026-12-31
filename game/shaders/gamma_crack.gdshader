// The street split open around him, lit from below. Laid over whatever lies flat inside the box.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_premul_alpha, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled;
uniform vec3 aura : source_color = vec3(.13, 1., .03);
uniform float power = 1.;
uniform float reach = 5.;
uniform float beat = 1000.; // metres a pulse has run outwards
uniform float seed = 0.;
uniform sampler2D depth : hint_depth_texture, filter_nearest;
#include "res://shaders/fx_noise.gdshaderinc"
vec2 corner(vec2 c) { return vec2(flow_noise(vec3(c * 1.37 + .5, 3.)), flow_noise(vec3(c * 1.71 + 9.5, 8.))); }
float edges(vec2 p) { // distance to the nearest border between cells
	vec2 c = floor(p), f = p - c, near = vec2(0.); float best = 9.;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 q = vec2(float(x), float(y)); q += corner(c + q) - f;
		if (dot(q, q) < best) { best = dot(q, q); near = q; }
	}
	best = 9.;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 q = vec2(float(x), float(y)); q += corner(c + q) - f;
		if (dot(q - near, q - near) > .0001) best = min(best, dot(.5 * (q + near), normalize(q - near)));
	}
	return best;
}
void fragment() {
	float z = textureLod(depth, SCREEN_UV, 0.).r;
	if (z <= 0.) discard;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2. - 1., z, 1.);
	vec3 p = (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.)).xyz;
	vec3 n = normalize(cross(dFdx(p), dFdy(p)));
	p -= MODEL_MATRIX[3].xyz;
	float r = length(p.xz), high = length(MODEL_MATRIX[1].xyz) * .5;
	float on = smoothstep(.6, .85, abs(n.y)) * smoothstep(high, high * .7, abs(p.y));
	if (on <= 0. || r > reach * 1.15) discard;
	vec2 bend = vec2(flow_noise(vec3(p.xz * 1.1, seed)), flow_noise(vec3(p.zx * 1.1 + 7., seed))) - .5;
	vec2 fine = vec2(flow_noise(vec3(p.xz * 5., seed)), flow_noise(vec3(p.zx * 5. + 3., seed))) - .5;
	vec2 q = p.xz + bend * .8 + fine * .16, way = q / max(length(q), .01);
	// long splits away from him, thinner ones between them, and a net that joins them
	float a = abs(flow_noise(vec3(way * 2.7 + 5., seed)) - .5) * r / 1.6;
	float b = abs(flow_noise(vec3(way * 7.3, seed + 4.)) - .5) * r / 4.2 + .02;
	float net = edges(q * .62) / .62 + .015 + .4 * smoothstep(.35, .62, flow_noise(vec3(p.xz * .45, seed + 2.)));
	float d = min(a, min(b + .3 * smoothstep(.35, .2, r / reach), net + .5 * smoothstep(.5, .85, r / reach)));
	float edge = 1. - smoothstep(.72, 1., r / reach + bend.x * .3);
	float wide = .075 * mix(1.3, .35, r / reach) * edge + .001;
	float px = fwidth(d) * .75;
	float gap = smoothstep(wide + px, wide * .45 - px, d) * edge, glow = exp(-d * 6.) * edge, charred = exp(-d * 3.2) * edge;
	float pulse = exp(-pow((r - beat) * .8, 2.));
	float lit = power * (.75 + .25 * flow_noise(vec3(q * 1.3, TIME * 2.5))) + pulse * 1.4 * min(1., power * 2.);
	vec3 hot = mix(aura, vec3(.75, 1., .4), clamp(lit * .8, 0., 1.));
	ALBEDO = (hot * gap * 2.2 * lit + aura * glow * .24 * lit) * on;
	ALPHA = clamp(gap * .9 + charred * .5 * min(1., power * 3.), 0., 1.) * on * smoothstep(0., .15, power);
}
