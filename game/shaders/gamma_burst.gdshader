// Plasma that bursts out of a point in rays, traced through the volume. Pale inside, poison green, dark where it cools.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_premul_alpha, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled;
uniform vec3 aura : source_color = vec3(.13, 1., .03);
uniform float power = 1.;
uniform float age = 0.; // 0..1
uniform float seed = 0.;
uniform int steps = 24;
uniform sampler2D depth : hint_depth_texture, filter_nearest;
#include "res://shaders/fx_noise.gdshaderinc"
varying vec3 at;
varying flat vec3 eye;
void vertex() {
	at = VERTEX * 2.;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.)).xyz * 2.;
}
void fragment() {
	vec3 d = normalize(at - eye);
	float b = dot(eye, d), q = b * b - dot(eye, eye) + 1.;
	if (q <= 0.) discard;
	float half_ = sqrt(q), z = textureLod(depth, SCREEN_UV, 0.).r, metres = length(MODEL_MATRIX[1].xyz) * .5;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2. - 1., z, 1.);
	float wall = z <= 0. ? 1e6 : length(v.xyz / v.w) / metres;
	float from = max(0., -b - half_), to = min(wall, -b + half_);
	if (to <= from) discard;
	float grow = 1. - pow(1. - age, 5.), hop = (to - from) / float(steps), left = 1.;
	float s = from + hop * fract(52.9829 * fract(dot(FRAGCOORD.xy, vec2(.06711, .00584))));
	vec3 light = vec3(0.);
	for (int i = 0; i < steps; i++) {
		vec3 p = eye + d * s;
		float r = length(p);
		vec3 way = p / max(r, .001);
		float ray = flow_noise(way * 4.2 + seed) * .55 + flow_noise(way * 10. - seed) * .45;
		float reach = grow * (.2 + 2.6 * pow(ray, 3.4));
		vec3 w = way * 5.5 + vec3(seed) - way * (r * 1.4 - age * 4.);
		float fibre = 1. - abs(flow_noise(w * 1.7) * 2. - 1.), curl = 1. - abs(flow_noise(p * 7. - way * age * 5. + fibre) * 2. - 1.);
		float f = fibre * .6 + curl * .4;
		float dens = clamp((reach - r) * 4.5 + (f - .62) * 2.6, 0., 1.) * smoothstep(age * 1.05 - .25, age * 1.05 + .12, r + (f - .5) * .5);
		dens *= (1. - smoothstep(.85, 1., r)) * smoothstep(1.2, 7., s * metres);
		if (dens > .004) {
			float warm = clamp(1.05 - r / max(reach, .05) * .75 + (f - .6) * 2.6 - age * 1.1 + .45 * exp(-age * 12.), 0., 1.5);
			vec3 c = mix(vec3(.006, .022, .005), aura * .85, smoothstep(.2, .75, warm));
			c = mix(c, vec3(.4, 1., .1) * 1.5, smoothstep(.72, 1.15, warm));
			float a = 1. - exp(-dens * hop * 13.);
			light += left * a * c;
			left *= 1. - a;
			if (left < .02) break;
		}
		s += hop;
	}
	float go = 1. - smoothstep(.65, 1., age);
	ALBEDO = light * power * go;
	ALPHA = (1. - left) * power * go * .92;
}
