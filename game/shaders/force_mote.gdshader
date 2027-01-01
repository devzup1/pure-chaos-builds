// Chips of force: small turning lozenges that catch the light. Written once, when they are born, like the sparks.
// MODEL_MATRIX: x = start velocity, y = birth, life, size, z = fall, swirl, seed; origin = start point.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float now = 0.;
varying flat vec4 tone;
varying flat float glint;
void vertex() {
	vec3 v0 = MODEL_MATRIX[0].xyz, born = MODEL_MATRIX[1].xyz, set = MODEL_MATRIX[2].xyz;
	float t = now - born.x, u = t / born.y;
	if (t < 0. || u >= 1.) VERTEX = vec3(0., 0., 1e6);
	else {
		const float K = 2.1;
		float e = exp(-K * t), run = (1. - e) / K, s = set.z * 6.2832;
		vec3 p = MODEL_MATRIX[3].xyz + v0 * run - vec3(0., set.x * (t - run) / K, 0.);
		p += vec3(sin(t * 4.1 + s), cos(t * 3.3 + s * 2.), sin(t * 3.7 + s * 3.)) * set.y * u;
		vec3 c = (VIEW_MATRIX * vec4(p, 1.)).xyz;
		float deep = max(0., -c.z), size = min(born.z * smoothstep(0., .1, u) * (1. - u * u), deep * .022);
		float turn = s + t * (5. + 7. * fract(set.z * 7.)), lean = s * 3. + t * 1.7;
		float flip = cos(turn);
		vec2 q = VERTEX.xy * 2. * size * vec2(.28 + .3 * fract(set.z * 13.), 1.) * vec2(max(.12, abs(flip)), 1.);
		VERTEX = c + vec3(mat2(vec2(cos(lean), sin(lean)), vec2(-sin(lean), cos(lean))) * q, 0.);
		glint = flip * flip;
		tone = vec4(COLOR.rgb, min(1., (1. - u) * 2.5) * smoothstep(.5, 1.8, deep));
	}
	MODELVIEW_MATRIX = mat4(1.);
}
void fragment() {
	vec2 p = abs(UV * 2. - 1.);
	float d = p.x + p.y;
	if (d >= 1.) discard;
	float rim = smoothstep(.55, .82, d) * smoothstep(1., .88, d);
	ALBEDO = tone.rgb * (.3 + .72 * rim + .48 * (1. - d)) + vec3(.32, .74, 1.) * glint * (1. - d) * .45;
	ALPHA = tone.a;
}
