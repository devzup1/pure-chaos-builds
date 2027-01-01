// A ring of bent air with a hard bright edge. rays > 0 adds the glint and the splinters of a hit. board: faces the lens.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform vec3 aura : source_color = vec3(.1, .55, 1.);
uniform float power = 1.;
uniform float seed = 0.;
uniform float age = 0.;
uniform float rays = 0.;
uniform float board = 0.;
uniform sampler2D noise_lut : filter_linear, repeat_enable;
varying flat float wide;
void vertex() {
	wide = length(MODEL_MATRIX[0].xyz);
	if (board > .5) {
		vec3 c = (VIEW_MATRIX * MODEL_MATRIX[3]).xyz;
		c *= max(.35, 1. - wide * .28 / max(length(c), .01)); // clear of the wall it struck
		VERTEX = c + vec3(VERTEX.xy * wide, 0.);
		MODELVIEW_MATRIX = mat4(1.);
	}
}
float hash(float n) { return fract(sin(n * 91.7) * 4373.1); }
void fragment() {
	vec2 p = UV * 2. - 1.;
	float r = length(p), a = r > .00001 ? atan(p.y, p.x) : 0.;
	if (r >= 1. || age >= 1.) discard;
	float open = 1. - pow(1. - age, 3.2), fade = pow(1. - age, 1.4);
	float wob = textureLod(noise_lut, (p / max(r, .001) * 1.6 + vec2(seed * 7., seed * 3. + age * 2.)) / 256., 0.).r - .5;
	float R = .84 * open * (1. + wob * .09), w = .014 + .085 * (1. - age) * open;
	float k = (r - R) / w, band = exp(-k * k);
	vec2 push = (p / max(r, .001)) * -k * band * fade * power * min(.06, wide / max(.3, -VERTEX.z) * .04);
	vec3 seen = vec3(textureLod(screen, SCREEN_UV + push * 1.2, 0.).r, textureLod(screen, SCREEN_UV + push, 0.).g, textureLod(screen, SCREEN_UV + push * .8, 0.).b);
	float arc = .55 + .45 * sin(a * 3. + seed * 7.) * sin(a * 2. - seed * 3.);
	float line = exp(-k * k * 12.) * fade * arc;
	float R2 = .84 * (1. - pow(clamp((1. - age) / .84, 0., 1.), 2.4)) * .78 * (1. - wob * .14), k2 = (r - R2) / .02; // an echo follows it
	line += exp(-k2 * k2) * pow(1. - age, .9) * smoothstep(.16, .3, age) * .42 * (1.3 - arc);
	vec3 light = aura * (line * .8 + band * fade * .1) + vec3(.75, .96, 1.) * line * line * .5;
	if (rays > 0.) {
		float snap = pow(1. - age, 5.);
		light += (aura * 1.2 * exp(-r * 9.) + vec3(.85, .97, 1.) * exp(-r * r * 120.) * 2.) * snap * rays;
		float slices = 15., cell = a / 6.2832 * slices + seed, id = mod(floor(cell), slices) + floor(seed * 9.);
		float reach = (.35 + .65 * hash(id)) * open * .95, thin = abs(fract(cell) - .5 - (hash(id + 4.) - .5) * .5) * r * 2.6;
		float back = reach * (.35 + age * .6);
		float shard = smoothstep(.03 * (1. - age * .6), 0., thin) * smoothstep(back - .08, back + .05, r) * smoothstep(reach, reach - .12, r) * step(.34, hash(id + 2.));
		light += mix(aura, vec3(.8, .97, 1.), .45) * shard * fade * 1.5 * rays;
	}
	float cover = band * min(1., fade * 1.6) * min(1., power) * .92, near = smoothstep(.3, 1.3, -VERTEX.z);
	ALBEDO = (seen * cover + light * power) * near;
	ALPHA = cover * near;
}
