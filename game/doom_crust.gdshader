// The solid front inside the cloud over the city: a dark crust, split by what burns under it.
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled;
uniform float age = 0.;
uniform float gone = 0.; // 1: burnt away
#include "res://shaders/fx_noise.gdshaderinc"
varying vec3 sphere;
void vertex() { sphere = normalize(VERTEX); }
void fragment() {
	vec3 p = sphere * 9. - vec3(0., age * .8, 0.);
	float a = abs(flow_noise(p) * 2. - 1.) * .6 + abs(flow_noise(p * 2.6) * 2. - 1.) * .28 + abs(flow_noise(p * 6.5) * 2. - 1.) * .12;
	float left = a - gone * 1.1;
	if (gone > 0. && left < 0.) discard;
	float glow = pow(1. - smoothstep(0., .34, a), 1.6) + (gone > 0. ? 1.5 * smoothstep(.07, 0., left) : 0.);
	float white = exp(-age * 3.2);
	ALBEDO = mix(vec3(.012, .035, .02), vec3(.05, .12, .07), a) + vec3(.03, .95, .25) * glow * (1.2 - .6 * smoothstep(0., 3., age)) + vec3(.2, 1., .42) * (white * 1.5 + pow(glow, 4.) * .4);
}
