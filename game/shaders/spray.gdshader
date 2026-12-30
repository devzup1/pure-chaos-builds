// Torn white water: soft, uneven puffs that thin out with age and never fill the lens.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
uniform vec3 white = vec3(.95, .98, 1.0);
varying flat vec2 seed;
varying float near;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f *= f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}
void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	seed = vec2(float(INSTANCE_ID % 61), float(INSTANCE_ID % 17)) * 3.7;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3]);
	near = smoothstep(1.2, 4.5, -(MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).z);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float torn = noise(p * 1.7 + seed) * .5 + noise(p * 4.1 + seed.yx) * .32 + noise(p * 9.0 - seed) * .18;
	ALBEDO = white * (.82 + .3 * torn);
	ALPHA = COLOR.a * near * smoothstep(.0, .4, torn - .3 - .75 * dot(p, p));
}
