// A front of fire racing out along the ground, streaked where it has been.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 aura : source_color = vec3(1., .03, .04);
uniform float power = 1.;
uniform float age = 0.; // 0..1
uniform float seed = 0.;
uniform float thin = 1.; // above 1 for a front seen from far off
#include "res://shaders/fx_noise.gdshaderinc"
void fragment() {
	vec2 p = UV * 2. - 1.;
	float r = length(p);
	if (r > 1.) discard;
	vec2 way = p / max(r, .001);
	float front = .93 * (1. - pow(1. - age, 3.)) + .02;
	float n = flow_noise(vec3(way * 5., seed)) * .5 + flow_noise(vec3(way * 31., seed + r * 9.)) * .5;
	float gap = front + (n - .5) * .024 - r; // behind the front: above 0
	float streak = pow(flow_noise(vec3(way * 26., r * 1.5 + seed)), 2.) * 2.;
	float edge = smoothstep(-.012, .004, gap) * exp(-max(gap, 0.) * 34. * thin), trail = smoothstep(0., .02, gap) * exp(-max(gap, 0.) * 6. * thin) * streak;
	float go = pow(1. - age, 1.3);
	vec3 hot = mix(aura, vec3(1.), .28) + vec3(0., .12, .02);
	ALBEDO = (mix(aura, hot, edge) * edge * 1.9 + aura * trail * .85) * go * power;
	ALPHA = clamp(edge * .5 + trail * .35, 0., 1.) * go * power;
}
