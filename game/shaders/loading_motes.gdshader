// Cinders that climb past a figure: small, sharp, a little stretched along their way. INSTANCE_CUSTOM: speed, start, seed, size.
shader_type spatial;
render_mode unshaded, blend_add, fog_disabled, shadows_disabled, depth_draw_never, cull_disabled;
uniform vec3 tint : source_color = vec3(1.);
uniform vec3 drift = vec3(0., 1.6, 0.);
varying float hot;
void vertex() {
	float t = fract(TIME * INSTANCE_CUSTOM.x + INSTANCE_CUSTOM.y), seed = INSTANCE_CUSTOM.z, size = INSTANCE_CUSTOM.w;
	vec3 sway = .1 * vec3(sin(seed + t * 9.), 0., cos(seed * 1.7 + t * 7.));
	vec3 way = drift + .9 * vec3(cos(seed + t * 9.), 0., -sin(seed * 1.7 + t * 7.));
	vec2 along = normalize((VIEW_MATRIX * vec4(way, 0.)).xy + vec2(1e-4));
	vec2 p = along * VERTEX.y * 2.6 + vec2(along.y, -along.x) * VERTEX.x;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + drift * t + sway, 1.) + vec4(p * size, 0., 0.));
	hot = smoothstep(0., .1, t) * (1. - smoothstep(.6, 1., t)) * (.65 + .35 * sin(seed + TIME * 9.));
}
void fragment() { ALBEDO = tint * 3.; ALPHA = smoothstep(1., .35, 2. * length(UV - .5)) * hot; }
