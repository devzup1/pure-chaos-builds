// Doom's beam: a white-hot middle inside a sheath of strands that wind along it. One smooth tube, no visible strips.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_premul_alpha, cull_back, depth_draw_never, shadows_disabled;
uniform vec3 aura : source_color = vec3(.12, 1., .36);
uniform float power = 1.;
uniform float span = 10.;  // length over radius
uniform float seed = 0.;
uniform float flare = 0.;  // 1: thin where it starts, full where it strikes, and blunt there
#include "res://shaders/fx_noise.gdshaderinc"
varying vec2 cell;
varying vec3 side;
void vertex() {
	cell = vec2(0., (VERTEX.y + .5) * span);
	side = VERTEX * vec3(1., 0., 1.);
	// both ends taper to a rounded point
	float tip = min(cell.y * mix(1., 3., flare), (span - cell.y) + flare * 9.);
	VERTEX.xz *= sqrt(clamp(tip / 2.2, 0.02, 1.)) * mix(1., mix(.3, 1., smoothstep(0., .92, cell.y / span)), flare);
}
void fragment() {
	// how near the middle of the tube this pixel passes, 1 at the axis and 0 at the outline
	vec3 axis = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(0., 1., 0., 0.)).xyz);
	vec3 across = normalize(cross(axis, VIEW));
	float x = clamp(dot(normalize(NORMAL), across), -1., 1.), mid = 1. - abs(x);
	float t = TIME + seed, y = cell.y, a = atan(side.z, side.x);
	float wob = flow_noise(vec3(y * .55 - t * 9., x * 1.5, t * 2.)) - .5;
	float core = exp(-pow(abs(x + wob * .12) * 3.4, 2.));
	float strands = 0.;
	for (int i = 0; i < 3; i++) {
		float k = float(i);
		float path = sin(y * (.9 + k * .37) - t * (13. + k * 5.) + k * 2.1) * (.62 - k * .1);
		strands += exp(-abs(x - path) * (15. - k * 2.)) * (.65 + .35 * sin(y * .4 + k * 4. - t * 7.));
	}
	float mist = flow_noise(vec3(cos(a) * 2., y * .8 - t * 14., sin(a) * 2.)) * flow_noise(vec3(cos(a) * 5., y * 2. - t * 22., sin(a) * 5.) + 3.) * 2.;
	float edge = smoothstep(0., .42, mid), ends = smoothstep(0., 1.6, min(y, span - y + flare * 9.));
	vec3 hot = mix(aura, vec3(1.), .85);
	ALBEDO = (aura * (.95 * edge * edge * (.35 + mist) + 1.5 * strands * edge) + hot * 2.3 * core) * power * ends;
	ALPHA = clamp((core * .85 + edge * .32 + strands * .25 * edge) * power, 0., 1.) * ends;
}
