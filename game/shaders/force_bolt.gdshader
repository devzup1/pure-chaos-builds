// Her quick shot, and the wake of a splinter. UV.x runs from the tail to the head.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 aura : source_color = vec3(.1, .55, 1.);
uniform float power = 1.;
uniform float seed = 0.;
uniform float head = 1.; // 0: only the wake
uniform sampler2D noise_lut : filter_linear, repeat_enable;
void fragment() {
	// MSAA can sample beyond the end of a thin streak. Keep fractional
	// powers in range and give the tip a finite width even when it closes.
	float x = clamp(UV.x, 0., 1.), y = UV.y * 2. - 1.;
	float n = textureLod(noise_lut, vec2(x * 4. - TIME * 22. + seed * 9., seed * 5.) / 256., 0.).r - .5;
	float q = abs(y + n * .55 * (1. - x));
	float body = pow(x, 1.6) * smoothstep(1., .955, x);
	float girth = mix(.1, .46, pow(x, 1.3)) * sqrt(clamp((1. - x) * 9., 0., 1.));
	float core = 1. - smoothstep(0., max(.0001, girth * .55), q), glow = exp(-q * q / (girth * girth * 1.6 + .002));
	float sides = smoothstep(.16, 0., abs(q - girth * 1.35)) * pow(x, 2.5); // a film of air parts round it
	vec3 c = aura * (glow * .75 + sides * .35) * body + vec3(.8, .97, 1.) * core * pow(x, 3.) * 1.25 * head;
	vec2 tip = vec2((x - .9) * 6., y);
	c += (aura * exp(-dot(tip, tip) * 5.) + vec3(.9, .98, 1.) * exp(-dot(tip, tip) * 26.)) * head;
	ALBEDO = c * (1. - smoothstep(.8, 1., abs(y)));
	ALPHA = clamp(power, 0., 1.) * smoothstep(.3, 1.2, -VERTEX.z);
}
