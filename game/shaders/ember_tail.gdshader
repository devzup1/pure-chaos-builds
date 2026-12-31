// The flame behind a shot. UV.x runs from its head to its tip. Hard tongues of fire with a dark edge.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 aura : source_color = vec3(1., .03, .04);
uniform float power = 1.;
uniform float span = 10.; // length over width
uniform float seed = 0.;
uniform float astern = 0.; // 1: seen from right behind, where its taper would cancel out against the perspective
#include "res://shaders/fx_noise.gdshaderinc"
void fragment() {
	float u = clamp(UV.x, .0001, .9999), v = UV.y * 2. - 1., t = TIME * 9. + seed;
	float x = u * span;
	v += (flow_noise(vec3(x * .55 - t * .6, 3., seed)) - .5) * .5 * u; // it whips from side to side
	float n = flow_noise(vec3(x * .9 - t, v * 1.7, t * .2)) * .6 + flow_noise(vec3(x * 2.3 - t * 1.7, v * 4., 7.)) * .4;
	float wide = .62 * sqrt(smoothstep(0., .07, u)) * pow(1. - u, mix(.75, .12, astern)) + .001;
	float d = abs(v) / wide + (n - .5) * 2.6 * sqrt(u) * (1. - .55 * astern) + u * u * .8 * (1. - astern);
	float body = smoothstep(1., .82, d), fire = smoothstep(.86, .45, d), core = smoothstep(mix(.42, .6, astern), .05, d) * (1. - u * mix(.8, .55, astern));
	vec3 hot = vec3(1., .48, .18);
	vec3 c = aura * .16 * body + aura * 1.25 * fire * (1. - u * .5) + hot * core * 1.5 + vec3(.9, .8, .65) * pow(core, 3.) * .8;
	c += aura * .22 * exp(-min(abs(v) / wide * 1.3, 20.)) * (1. - u) * smoothstep(1., .75, abs(v));
	ALBEDO = c * power * smoothstep(1., .45, u + (n - .5) * .3 * u);
	ALPHA = clamp((body * .7 + core * .2) * (1. - u * u) * power, 0., 1.);
}
