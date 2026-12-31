// The heart of her shots: a ball of banked fire. Dark body, light in its cracks, tongues of flame around it.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 aura : source_color = vec3(1., .03, .04);
uniform float power = 1.;
uniform float heat = 0.; // 1: burns through, for small fast shots
uniform float seed = 0.;
#include "res://shaders/fx_noise.gdshaderinc"
void vertex() {
	mat4 m = MODELVIEW_MATRIX;
	m[0].xyz = vec3(length(MODEL_MATRIX[0].xyz), 0., 0.);
	m[1].xyz = vec3(0., length(MODEL_MATRIX[1].xyz), 0.);
	m[2].xyz = vec3(0., 0., 1.);
	MODELVIEW_MATRIX = m;
}
void fragment() {
	vec2 p = (UV * 2. - 1.) * vec2(2., -2.);
	float r = length(p), t = TIME * 1.5 + seed;
	if (r > 1.98) discard;
	vec3 hot = vec3(1., .5, .2), light = vec3(0.);
	float veil = 0.;
	if (r < 1.) {
		float z = sqrt(1. - r * r);
		vec3 n = mat3(INV_VIEW_MATRIX) * vec3(p, z);
		float a = t * .9 + n.y * 1.6; // it winds up like a storm: the poles lag behind
		n.xz = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * n.xz;
		vec3 fold = vec3(flow_noise(n * 2.6 + t * .3), flow_noise(n.yzx * 2.6 - t * .25), flow_noise(n.zxy * 2.6 + 4.)) - .5;
		float c = flow_noise(n * vec3(3., 4.6, 3.) + fold * 2.6) * .7 + flow_noise(n * 9. + fold * 4. - t * .5) * .3;
		float crack = pow(max(0., 1. - abs(c - .5) * mix(8., 3., heat)), 2.5), rim = pow(1. - z, 2.2);
		light = aura * (.10 + .55 * smoothstep(.42, .75, c)) + mix(aura, hot, crack) * crack * 2.4 + aura * rim * 2.1 + hot * rim * rim * .9;
		light += (hot + vec3(.0, .3, .35)) * pow(z, 3.) * heat * 1.7;
		veil = .94 * smoothstep(1., .965, r);
	}
	vec2 way = p / max(r, .001);
	float lick = flow_noise(vec3(way * 2.4, t * 1.3)) * .65 + flow_noise(vec3(way * 6., t * 2.3 - r * 2.5)) * .35;
	float out_ = max(0., r - 1.);
	float flame = smoothstep(0., .22, lick * 1.35 - .32 - out_ * .95) * smoothstep(.93, 1.02, r);
	light += mix(aura * .75, hot, smoothstep(.35, 0., out_) * .7) * flame * 1.25 + aura * exp(-out_ * 5.) * .22 * smoothstep(1.98, 1.4, r);
	veil = max(veil, flame * .45);
	ALBEDO = light * power;
	ALPHA = clamp(veil * power, 0., 1.);
}
