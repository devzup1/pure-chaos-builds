// A curtain of charged air that runs out along the ground, streaked like polar light.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 aura : source_color = vec3(.13, 1., .03);
uniform float power = 1.;
uniform float seed = 0.;
#include "res://shaders/fx_noise.gdshaderinc"
varying vec3 at;
void vertex() { at = VERTEX; }
void fragment() {
	float h = clamp(at.y + .5, 0., 1.), r = length(MODEL_MATRIX[0].xyz);
	vec2 way = normalize(at.xz);
	float fold = flow_noise(vec3(way * 3., seed + TIME * .7)), k = clamp(r * .55, 4., 22.);
	float streak = flow_noise(vec3(way * k + fold * 2., seed + TIME * 2.)) * .6 + flow_noise(vec3(way * k * 3.1, h * .8 - TIME * 3.)) * .4;
	float top = .25 + .75 * fold * streak * 1.8;
	float lit = pow(max(0., 1. - h / top), 1.6) * (.35 + 1.3 * pow(streak, 2.)) + exp(-h * 26.) * .8;
	float near = smoothstep(1.5, 9., length(VERTEX));
	ALBEDO = mix(aura, vec3(.6, 1., .35), exp(-h * 14.) * .7) * lit * power * near * .8;
}
