// The front of her push: a bowl of squeezed air that runs down the street. UV.x: 0 in the middle, 1 at the lip.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth : hint_depth_texture, filter_nearest;
uniform vec3 aura : source_color = vec3(.1, .55, 1.);
uniform float power = 1.;
uniform float seed = 0.;
uniform float age = 0.;
#include "res://shaders/fx_noise.gdshaderinc"
varying vec3 local;
varying flat float wide;
void vertex() {
	local = VERTEX;
	wide = length(MODEL_MATRIX[0].xyz);
}
void fragment() {
	float u = UV.x, away = -VERTEX.z;
	float ang = length(local.xy) > .00001 ? atan(local.y, local.x) : 0.;
	float torn = flow_noise(vec3(local.xy * 2.6, age * 5. + seed));
	float lip = 1. - smoothstep(.62 + torn * .2, .98, u);
	float beat = sin((u * 5.5 - age * 7.) * 6.2832 * .5 + torn * 2.5);
	float front = pow(max(beat, 0.), 6.);
	vec2 out_ = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(local.xy, 0., 0.)).xy + 1e-4);
	float much = power * lip * smoothstep(.0, .3, u + .1) * min(.085, wide / max(away, .5) * .045);
	vec2 push = (out_ * (beat * .75 + .55) + (torn - .5) * .8) * much;
	vec3 seen;
	seen.r = textureLod(screen, SCREEN_UV - push * 1.22, 0.).r;
	seen.g = textureLod(screen, SCREEN_UV - push, 0.).g;
	seen.b = textureLod(screen, SCREEN_UV - push * .8, 0.).b;
	float z = textureLod(depth, SCREEN_UV, 0.).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2. - 1., z, 1.);
	float gap = -v.z / v.w - away;
	float seam = z > 0. ? exp(-max(gap, 0.) * 2.2) * step(0., gap) : 0.;
	float streak = pow(flow_noise(vec3(ang * 5., u * 1.6 - age * 9., seed)), 5.) * 2.2;
	float offset = (u - .7 - torn * .1) * 13.;
	float crest = exp(-offset * offset);
	vec3 light = aura * (front * .22 + crest * .55 + seam * .5 + streak * .25 * u) + vec3(.7, .93, 1.) * (crest * crest * .4 + front * front * .1);
	ALBEDO = seen * (1. - .16 * max(-beat, 0.) * lip) + light * power;
	ALPHA = lip * min(1., power * 1.7) * smoothstep(.5, 2.2, away);
}
