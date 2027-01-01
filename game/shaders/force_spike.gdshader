// A splinter of force: cut glass with lit edges. COLOR holds how far a point is from each edge of its facet.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_mix, cull_back, depth_draw_never, shadows_disabled;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform vec3 aura : source_color = vec3(.1, .55, 1.);
uniform float power = 1.;
uniform float seed = 0.;
uniform float grown = 1.;  // it takes shape from the tail to the point
uniform float heat = 0.;   // 1: about to leave, or in flight
uniform sampler2D noise_lut : filter_linear, repeat_enable;
varying vec3 local;
varying vec3 cut;
void vertex() { local = VERTEX; cut = COLOR.rgb; }
void fragment() {
	float along = clamp(.5 - local.z, 0., 1.), head = grown * 1.12; // 0 at the tail, 1 at the point
	if (along > head) discard;
	vec3 px = max(fwidth(cut), vec3(1e-5)); // nothing may divide by zero: one bad pixel glows as a white ball
	vec3 e = smoothstep(px * 2.2, px * .4, cut);
	float edge = max(e.x, max(e.y, e.z));
	// At grazing angles an extrapolated edge distance can go negative.
	float halo = exp(-max(0., min(cut.x, min(cut.y, cut.z))) * 9.);
	float facet = dot(NORMAL, normalize(vec3(-.5, .75, .45))), rim = 1. - clamp(dot(NORMAL, VIEW), 0., 1.);
	float run = exp(-abs(fract(TIME * .9 + seed) * 1.8 - .4 - along) * 9.);
	float grain = textureLod(noise_lut, (local.xz * 9. + seed * 7.) / 256., 0.).r;
	vec2 push = NORMAL.xy * .035 * min(1., 2.5 / max(.5, -VERTEX.z));
	vec3 seen = vec3(textureLod(screen, SCREEN_UV - push * 1.2, 0.).r, textureLod(screen, SCREEN_UV - push, 0.).g, textureLod(screen, SCREEN_UV - push * .8, 0.).b);
	float forming = exp(-(head - along) * 16.) * (1. - smoothstep(.85, 1., grown));
	vec3 light = aura * (.03 + .13 * max(facet, 0.) + halo * .24 + run * .35 + rim * rim * .35 + grain * .05 + heat * (.35 + along * .5));
	light += vec3(.78, .96, 1.) * (edge * (.5 + .6 * heat) + forming * 1.6 + pow(clamp(facet, 0., 1.), 8.) * .5 + heat * pow(along, 6.) * .8);
	ALBEDO = seen * .9 + light * power;
	ALPHA = clamp(.55 + edge * .45 + heat * .3, 0., 1.) * min(1., power) * smoothstep(.2, .7, -VERTEX.z);
}
