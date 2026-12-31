// Power drawn out of a body into something else. Every strand is one instance and works out its own path:
// it peels off a limb, winds into the current and runs down to the far end. No simulation, so it can pause and rewind.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 limbs[20];   // pairs of joints
uniform vec3 far_end;
uniform vec3 bow;         // where the current swings out to, half way
uniform vec4 tone_a : source_color = vec4(1., .05, .15, 1.);
uniform vec4 tone_b : source_color = vec4(.15, 1., .4, 1.);
uniform float clock = 0.;
uniform float power = 1.;
uniform float front = 1.; // how far the head has come, and the tail
uniform float tail = 0.;
uniform float girth = 1.;
uniform float mouth = 3.; // spread where it goes in
uniform bool into = false; // runs the other way: into the body
varying vec4 tint;
varying float heat;
vec3 path(float s, vec4 h, float strand) {
	float k = into ? 1. - s : s;
	int limb = int(h.y * 9.999) * 2;
	vec3 heart = (limbs[0] + limbs[1]) * .5, from = mix(limbs[limb], limbs[limb + 1], h.z);
	vec3 axis = normalize(far_end - heart), side = normalize(cross(axis, vec3(.13, 1., .07))), up = cross(side, axis);
	vec3 line = mix(mix(heart, bow, k), mix(bow, far_end, k), k);
	float turn = strand * TAU + k * 9. - clock * 3.1 + (h.w - .5) * .9;
	float loose = h.w > .7 ? 1.7 : 1.;
	float r = girth * loose * (.35 + .4 * h.w) * sin(PI * clamp(k * 1.04, 0., 1.)) + mouth * smoothstep(.72, 1., k) * (.2 + .8 * h.w);
	vec3 off = (side * cos(turn) + up * sin(turn)) * r;
	off += .22 * girth * sin(PI * k) * vec3(sin(k * 23. + h.x * 40. - clock * 5.), sin(k * 19. + h.z * 40. + clock * 4.), sin(k * 21. + h.w * 40. - clock * 4.4));
	vec3 peel = from + (from - heart) * smoothstep(0., .1, k) * .7 + axis * k * distance(far_end, heart);
	return mix(peel, line + off, smoothstep(.015, .2, k));
}
void vertex() {
	vec4 h = INSTANCE_CUSTOM;
	float strand = floor(h.x * 4.999) / 5., spark = step(.62, h.x);
	float u = fract(h.x * 17.31 + clock * (.42 + .3 * h.w)) * 1.12;
	float span = spark > .5 ? .018 + .02 * h.z : .07 + .1 * h.z;
	float s = clamp(u - UV.y * span, 0., 1.), e = clamp(s + .006, .006, 1.);
	vec3 at = path(s, h, strand), next = path(e, h, strand);
	float shape = sin(PI * clamp(UV.y * .92 + .06, 0., 1.));
	float wide = (spark > .5 ? .05 + .05 * h.y : .045 + .1 * h.y * h.y) * (.6 + .4 * girth) * shape;
	wide = max(wide, distance(at, CAMERA_POSITION_WORLD) * .0011 * shape);
	vec3 across = normalize(cross(next - at + vec3(1e-5), CAMERA_POSITION_WORLD - at)) * wide;
	VERTEX = at + across * (UV.x * 2. - 1.);
	float k = into ? 1. - s : s;
	float alive = smoothstep(tail - .05, tail + .02, s) * (1. - smoothstep(front - .05, front, s)) * smoothstep(0., .03, s) * (1. - smoothstep(.96, 1., s));
	tint = mix(tone_a, tone_b, smoothstep(.5, .78, k + (h.w - .5) * .16));
	tint.a = alive * power * (spark > .5 ? 1.2 : .75);
	heat = .5 + .5 * h.y;
	if (tint.a < .01) VERTEX = at; // no width
	MODELVIEW_MATRIX = VIEW_MATRIX;
}
void fragment() {
	float a = abs(UV.x * 2. - 1.), core = exp(-a * a * 14.);
	ALBEDO = tint.rgb * (pow(1. - a, 2.) * 1.1 + core * 1.5) + mix(tint.rgb, vec3(1.), .75) * core * core * heat * 1.4;
	ALPHA = clamp(tint.a, 0., 1.);
}
