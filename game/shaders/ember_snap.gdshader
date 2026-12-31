// Where a bolt strikes: a torn star of fire, open and gone in a fifth of a second.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 aura : source_color = vec3(1., .03, .04);
uniform float power = 1.;
uniform float age = 0.;
uniform float seed = 0.;
#include "res://shaders/fx_noise.gdshaderinc"
void vertex() {
	mat4 m = MODELVIEW_MATRIX;
	m[0].xyz = vec3(length(MODEL_MATRIX[0].xyz), 0., 0.);
	m[1].xyz = vec3(0., length(MODEL_MATRIX[1].xyz), 0.);
	m[2].xyz = vec3(0., 0., 1.);
	m[3].z += 2.2; // before the surface it lands on
	MODELVIEW_MATRIX = m;
}
void fragment() {
	vec2 p = UV * 2. - 1.;
	float r = length(p);
	if (r > .99) discard;
	vec2 way = p / max(r, .001);
	float open = 1. - pow(1. - age, 3.);
	float spike = pow(flow_noise(vec3(way * 9., seed)), 4.) * 2.6 + .25 * flow_noise(vec3(way * 23., seed + 3.));
	float reach = min(.9, open * (.2 + spike * .5)), inside = 1. - r / max(reach, .001);
	float body = smoothstep(0., .12, inside), fire = smoothstep(.1, .5, inside), hole = smoothstep(age * .7 - .35, age * .7 + .15, r + .35 * (1. - age));
	float go = 1. - smoothstep(.45, 1., age);
	vec3 c = aura * .25 * body + aura * 1.4 * fire + vec3(1., .5, .2) * smoothstep(.45, .85, inside) * 1.8 * (1. - age);
	ALBEDO = c * hole * go * power;
	ALPHA = body * hole * go * .3 * power;
}
