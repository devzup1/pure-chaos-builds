// A shell of bent light behind each shock front. Only the rim is drawn, so magic inside stays visible.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_mix, cull_back, depth_draw_never, shadows_disabled;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform vec3 aura : source_color = vec3(1.0, .05, .15);
uniform float power = 1.0;
uniform int mode = 6;
uniform float seed = 0.0;
varying vec3 local;
void vertex() { local = VERTEX * 2.0; }
void fragment() {
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float band = smoothstep(.0, .16, face) * (1.0 - smoothstep(.22, .62, face));
	if (band * power < .006) discard;
	float crawl = sin(local.x * 17.0 + seed + TIME * 6.0) * sin(local.y * 14.0 - TIME * 4.3) * sin(local.z * 19.0 + TIME * 3.1);
	vec2 push = NORMAL.xy * (.055 + .03 * crawl) * band * power;
	vec3 seen;
	// The colours split a little as they bend.
	seen.r = textureLod(screen, SCREEN_UV - push * 1.25, 0.0).r;
	seen.g = textureLod(screen, SCREEN_UV - push, 0.0).g;
	seen.b = textureLod(screen, SCREEN_UV - push * .8, 0.0).b;
	ALBEDO = seen + aura * band * band * power * .22;
	ALPHA = band * clamp(power * 1.6, 0.0, 1.0);
}
