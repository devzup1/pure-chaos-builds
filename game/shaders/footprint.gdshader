// One print, laid on the sand: a pressed sole and heel with a low rim of sand pushed up around them.
shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled;
uniform float now = 0.0;
varying flat vec3 life;
void vertex() {
	life = INSTANCE_CUSTOM.xyz;
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z += POSITION.w * .00004; // a hair towards the lens, over the bumps of the sand
}
float sole(vec2 p) { // below 0 inside, in shares of the print's length
	p.x *= life.z;
	float ball = length((p - vec2(.012, -.13)) / vec2(.155, .215)) - 1.0;
	float heel = length((p - vec2(-.01, .235)) / vec2(.115, .115)) - 1.0;
	float arch = length((p - vec2(-.025, .07)) / vec2(.085, .2)) - 1.0;
	return min(ball, min(heel, arch)) * .13;
}
void fragment() {
	vec2 p = vec2((UV.x - .5) * .77, UV.y - .5);
	float age = (now - life.x) / max(life.y, .01);
	float keep = (1.0 - smoothstep(.35, 1.0, age)) * smoothstep(0.0, .004, now - life.x);
	float d = sole(p), e = .012;
	vec2 g = vec2(sole(p + vec2(e, 0.0)) - d, sole(p + vec2(0.0, e)) - d) / e;
	float inside = 1.0 - smoothstep(-.022, .006, d), wall = exp(-pow((d + .004) / .016, 2.0)), rim = exp(-pow((d - .03) / .02, 2.0));
	vec3 n = normalize(vec3(-g.x * (wall * 1.1 - rim * .5), 1.0, -g.y * (wall * 1.1 - rim * .5)));
	NORMAL = normalize(TANGENT * n.x + NORMAL * n.y - BINORMAL * n.z);
	ALBEDO = mix(vec3(.36, .27, .165), vec3(.12, .085, .05), inside);
	ALPHA = keep * clamp(inside * .78 + rim * .4 + wall * .3, 0.0, .85);
	ROUGHNESS = .95;
	SPECULAR = .15;
}
