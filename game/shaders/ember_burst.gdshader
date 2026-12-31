// The blast of a charged shot: a ball of fire traced through its own smoke, that hollows out and tears as it cools.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_premul_alpha, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled;
uniform vec3 aura : source_color = vec3(1., .03, .04);
uniform float power = 1.;
uniform float age = 0.; // 0..1
uniform float seed = 0.;
uniform int steps = 22;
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
	float half_ = sqrt(q), z = textureLod(depth, SCREEN_UV, 0.).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2. - 1., z, 1.);
	float wall = z <= 0. ? 1e6 : length(v.xyz / v.w) * 2. / length(MODEL_MATRIX[1].xyz);
	float from = max(0., -b - half_), to = min(wall, -b + half_);
	if (to <= from) discard;
	float grow = 1. - pow(1. - age, 4.), size = mix(.2, .8, grow), hollow = smoothstep(.12, .9, age) * .85;
	float hop = (to - from) / float(steps), left = 1.;
	float s = from + hop * fract(52.9829 * fract(dot(FRAGCOORD.xy, vec2(.06711, .00584))));
	vec3 light = vec3(0.), hot = vec3(1., .12, .035);
	float metres = length(MODEL_MATRIX[1].xyz) * .5;
	for (int i = 0; i < steps; i++) {
		vec3 p = eye + d * s;
		float r = length(p);
		vec3 w = p * mix(5., 2.6, grow) - normalize(p + .001) * age * 1.6 + seed;
		float big = flow_noise(w), fine = flow_noise(w * 2.7 + big * 2.2 - vec3(0., age * 3., 0.)), tiny = flow_noise(w * 6.7 + fine * 2.);
		float n = big * .46 + fine * .33 + tiny * .21;
		float dens = clamp((size - r) * 5. + (n - .5) * 4.4, 0., 1.) * smoothstep(hollow - .12, hollow + .22, r + (n - .5) * .9);
		dens *= (1. - smoothstep(.86, 1., r)) * smoothstep(1.5, 9., s * metres); // it never fills the lens
		if (dens > .004) {
			float warm = clamp(.92 - age * 1.5 + (n - .5) * 5.4 - (r - size * .5) * 1.1, 0., 1.6);
			vec3 c = mix(aura * .05 + vec3(.012, .008, .014), aura * .8, smoothstep(.18, .75, warm));
			c = mix(c, hot * .95, smoothstep(.7, 1.2, warm)) + vec3(1., .42, .15) * smoothstep(1.2, 1.6, warm) * .8;
			float a = 1. - exp(-dens * hop * 15.);
			light += left * a * c;
			left *= 1. - a;
			if (left < .02) break;
		}
		s += hop;
	}
	float go = 1. - smoothstep(.72, 1., age);
	ALBEDO = light * power * go;
	ALPHA = (1. - left) * power * go;
}
