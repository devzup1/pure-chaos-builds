// Sparks that move themselves. Each instance is written once, when it is born; the graphics card does the rest.
// MODEL_MATRIX: x = start velocity, y = birth, life, size, z = fall, streak length, -; origin = start point.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float now = 0.0;
varying flat vec4 tone;
void vertex() {
	const float K = 1.27; // air drag
	vec3 v0 = MODEL_MATRIX[0].xyz, born = MODEL_MATRIX[1].xyz;
	float t = now - born.x, f = 1.0 - t / born.y;
	if (t < 0.0 || f <= 0.0) VERTEX = vec3(0.0, 0.0, 1e6); // dead: behind the lens
	else {
		float e = exp(-K * t), u = (1.0 - e) / K, fall = MODEL_MATRIX[2].x;
		vec3 p = MODEL_MATRIX[3].xyz + v0 * u - vec3(0.0, fall * (t - u) / K, 0.0);
		vec3 v = mat3(VIEW_MATRIX) * (v0 * e - vec3(0.0, fall * u, 0.0));
		vec3 c = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		// Limit the projected width and length near the eye. A fast spark
		// crossing the near plane should never flash across the whole view.
		float depth_m = max(0.0, -c.z);
		float far = length(c), size = min(born.z * (.39 + f), depth_m * .55), speed = length(v.xy);
		vec2 along = speed > .01 ? v.xy / speed : vec2(1.0, 0.0);
		float reach = min(size * .5 + speed * MODEL_MATRIX[2].y, depth_m * .48), wide = size * .5 * mix(1.0, .55, clamp(speed * .08, 0.0, 1.0));
		VERTEX = c + vec3(along * VERTEX.x * 2.0 * reach + vec2(-along.y, along.x) * VERTEX.y * 2.0 * wide, 0.0);
		tone = vec4(COLOR.rgb, min(1.0, f * 2.0) * smoothstep(.21, .8, far) * clamp(far / max(.01, size * 1.8), .07, 1.0));
	}
	MODELVIEW_MATRIX = mat4(1.0);
}
void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	float r = length(p);
 if(r>=1.0){discard;}
	ALBEDO = tone.rgb * (1.19 * pow(max(0.0, 1.0 - r), 4.0) + 3.7 * exp(-r * 26.0) + 1.23 * exp(-p.y * 63.0 - p.x * 7.0)) * .88;
	ALPHA = tone.a*(1.0-smoothstep(.68,1.0,r));
}
