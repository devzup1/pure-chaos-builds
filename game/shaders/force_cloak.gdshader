// The Invisible Woman unseen: her body as blue glass. What is behind her shows through it, pulled out of place by her
// shape and by currents that run up her, with her costume left as faint etching. It is drawn with the see-through
// things, so the picture it bends never has her in it.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_mix, cull_back, depth_draw_always, shadows_disabled;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D pigment : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float cut = 0.;     // hair cards are only as solid as their texture
uniform float cover = 0.;   // how much of her is glass: it closes over her from the feet up
uniform float middle = 0.;  // the height of her waist in the world
#include "res://shaders/fx_noise.gdshaderinc"
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}
void fragment() {
	vec4 paint = texture(pigment, UV);
	if (paint.a < cut) discard;
	// whatever is right against the lens dissolves, as in hero_surface.gdshader
	if (smoothstep(.3, 1., length(VERTEX)) < fract(52.98 * fract(dot(floor(FRAGCOORD.xy), vec2(.0671, .00584))))) discard;
	vec3 p = vec3(world.x, world.y - middle, world.z);
	float n = flow_noise(p * 3.4 - vec3(0., TIME * 1.1, TIME * .25));
	float m = flow_noise(p * 8.5 + n * 2.6 - vec3(TIME * .3, TIME * 1.9, 0.));
	float front = mix(-1.55, 1.55, cover) - p.y + (n - .5) * .5;
	if (front < 0.) discard;
	float lip = cover < 1. ? exp(-front * 13.) : 0.; // the bright edge that climbs her
	float face = clamp(dot(NORMAL, VIEW), 0., 1.), rim = 1. - face;
	float away = max(-VERTEX.z, .3);
	float etch = dot(paint.rgb, vec3(.3, .6, .1));
	// bent hardest at her edges like thick glass, and never still
	vec2 push = (NORMAL.xy * (.35 + rim * 1.1) + (vec2(n, m) - .5) * 1.7) * min(.13, .3 / away);
	vec3 seen;
	seen.r = textureLod(screen, SCREEN_UV - push * 1.18, 0.).r;
	seen.g = textureLod(screen, SCREEN_UV - push, 0.).g;
	seen.b = textureLod(screen, SCREEN_UV - push * .82, 0.).b;
	float grey = dot(seen, vec3(.3, .59, .11));
	vec3 glass = mix(seen, grey * vec3(.25, .74, 1.45), .5) * .84 + vec3(.002, .014, .045);
	float crease = pow(1. - abs(m - .5) * 2., 12.);
	float sweep = pow(.5 + .5 * sin(p.y * 7. - TIME * 3.2 + n * 5.), 14.);
	float edge = pow(rim, 2.6);
	vec3 light = vec3(.1, .55, 1.15) * (edge * .62 + crease * (.05 + .3 * rim) + sweep * (.03 + .25 * rim) + etch * .05)
		+ vec3(.55, .9, 1.2) * pow(rim, 7.) * .55 + vec3(.5, 1., 1.5) * lip * 1.5;
	ALBEDO = glass + light;
	ALPHA = 1.;
}
