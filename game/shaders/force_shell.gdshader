// The Invisible Woman's force: a skin of clear air that bends what is behind it. Almost nothing in the middle, a film of
// colours towards the edge, one hard highlight, and a bright seam where it touches the world.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_mix, cull_back, depth_draw_never, shadows_disabled;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth : hint_depth_texture, filter_nearest;
uniform vec3 aura : source_color = vec3(.1, .55, 1.);
uniform float power = 1.;
uniform float seed = 0.;
uniform float bend = 1.;
uniform float built = 1.;            // it closes from the ground up
uniform vec3 flow = vec3(0., -1., 0.); // which way the light runs over it, in its own space
#include "res://shaders/fx_noise.gdshaderinc"
varying vec3 local;
varying flat float wide;
void vertex() {
	local = VERTEX * 2.;
	wide = length(MODEL_MATRIX[0].xyz);
	vec3 q = local * 3.1 + seed;
	VERTEX *= 1. + .016 * (sin(q.x + TIME * 2.6) * sin(q.y - TIME * 2.1) + sin(q.z * 1.3 + TIME * 3.3)); // it breathes like a soap bubble
}
vec3 film(float x) { return .5 + .5 * cos(6.2832 * (x * vec3(1., 1.13, 1.31) + vec3(.62, .18, .0))); }
void fragment() {
	float away = -VERTEX.z, face = clamp(dot(NORMAL, VIEW), 0., 1.), rim = 1. - face;
	float top = built * 2.3 - 1.15;
	float gone = smoothstep(top - .02, top + .02, local.y);
	if (gone >= 1. || power < .004) discard;
	float lip = built < 1. ? exp(-abs(local.y - top) * 22.) : 0.;
	vec3 w = local * 2.2 + flow * (TIME * -.9) + seed;
	float n = flow_noise(w), m = flow_noise(w * 2.3 + n * 2.);
	float crease = pow(1. - abs(m - .5) * 2., 14.); // thin bright creases, like light on the floor of a pool
	float sweep = pow(.5 + .5 * sin(dot(local, flow) * 6. - TIME * 3.4 + n * 4.), 18.); // pulses that run over it
	float dots = smoothstep(.79, .9, flow_noise(w * 5.5)) * (.5 + .5 * sin(TIME * 7. + m * 30.)); // glitter in the skin
	float edge = pow(rim, 4.), skin = smoothstep(.12, .62, rim);
	float z = textureLod(depth, SCREEN_UV, 0.).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2. - 1., z, 1.);
	float gap = -v.z / v.w - away, soft = clamp(wide * .07, .03, 1.2);
	float seam = z > 0. ? exp(-max(gap, 0.) / soft * 2.6) * step(0., gap) : 0.;
	vec2 push = (NORMAL.xy + (vec2(n, m) - .5) * .5) * (.1 + .5 * rim * rim) * bend * min(.16, wide / max(away, .2) * .16);
	vec3 seen;
	seen.r = textureLod(screen, SCREEN_UV - push * 1.12, 0.).r;
	seen.g = textureLod(screen, SCREEN_UV - push, 0.).g;
	seen.b = textureLod(screen, SCREEN_UV - push * .88, 0.).b;
	float spot = pow(clamp(dot(NORMAL, normalize(vec3(-.42, .68, .6))), 0., 1.), 70.) + .35 * pow(clamp(dot(NORMAL, normalize(vec3(.5, -.6, .62))), 0., 1.), 40.);
	float fine = clamp(1.7 / wide, .3, 1.); // a field the size of a house would glare with the edge of one the size of a hand
	vec3 tone = mix(aura, film(rim * 1.5 + n * .55) * vec3(.5, .95, 1.2), .4 * fine);
	vec3 light = tone * (edge * 1.5 * fine + crease * (.1 + .7 * rim) * .6 * fine + seam * .55 + lip * 1.6 + skin * .06 + (sweep * .34 + dots * .5) * (.12 + rim) * fine) + vec3(.8, .95, 1.) * (spot * .8 + edge * edge * .5 * fine + lip * .5);
	float near = smoothstep(.25, 1.1, away);
	ALBEDO = seen * (1. - .1 * skin) + light * max(1., power);
	ALPHA = clamp(skin * .92 + spot + crease * .25 + (sweep * .18 + dots * .3) * (.15 + rim) + seam * .6 + lip, 0., 1.) * min(power, 1.) * near * (1. - gone);
}
