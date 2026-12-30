// Fallen leaves and scraps of paper: thick in the gutters, thin on the pavements, scattered over the lawns.
shader_type spatial;
render_mode world_vertex_coords, cull_disabled;
#include "res://shaders/city.gdshaderinc"
uniform sampler2D plots : filter_nearest, repeat_disable;
uniform float range = 26.0;
varying flat vec3 tone;
varying flat float paper;
varying float pool;
void vertex() {
	vec2 cell = MODEL_MATRIX[3].xz, id = round(cell / .8);
	vec3 v = VERTEX - MODEL_MATRIX[3].xyz;
	float s0 = hash(id + .5), s1 = hash(id.yx * 1.3 + 9.0), s2 = hash(id * 1.7 + 4.0), s3 = hash(id.yx * .7 + 31.0);
	vec2 at = cell + (vec2(s0, s1) - .5) * .8, l = mod(at, 60.0) - 30.0, o = abs(l);
	float reach = max(o.x, o.y), clump = smoothstep(.3, .75, noise(at * .35)), odds, floor_y = 0.0;
	bool park = texelFetch(plots, ivec2(floor(at / 60.0)) + 5, 0).r > .5, lawn = park && reach < 19.0;
	if (reach > 22.8 && reach < 25.2 && min(o.x, o.y) < 20.0) { // swept against the kerb
		vec2 to = o.x > o.y ? vec2(sign(l.x), 0.0) : vec2(0.0, sign(l.y));
		at += to * (23.13 + s2 * s2 * .6 - reach);
		odds = .25 + .7 * clump; floor_y = -.15;
	} else odds = reach < 22.6 && (park || reach > 19.4) ? (park ? .5 : .16) * clump : 0.0;
	// none beyond the quays of the two islands: it would hang in the air over the bay
	vec2 home = 307.0 - abs(at), isle = vec2(157.0, 187.0) - abs(at - vec2(870.0, 0.0));
	if (max(min(home.x, home.y), min(isle.x, isle.y)) < 0.0) odds = 0.0;
	float grow = 1.0 - smoothstep(range * .6, range, distance(at, CAMERA_POSITION_WORLD.xz));
	if (s3 > odds || grow < .05) VERTEX = vec3(0.0, -90.0, 0.0);
	else {
		paper = !lawn && s2 > .9 ? 1.0 : 0.0;
		float a = s1 * 40.0, size = (paper > .5 ? .2 : mix(.08, .14, s0)) * grow;
		float curl = (.25 + .5 * s0) * (v.z * v.z * 2.0 + v.x * v.x) * size;
		v.xz = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * v.xz * size;
		VERTEX = vec3(at.x + v.x, floor_y + .008 + curl, at.y + v.z);
		tone = s2 < .4 ? vec3(.30, .17, .06) : (s2 < .65 ? vec3(.50, .31, .06) : (s2 < .8 ? vec3(.36, .10, .03) : vec3(.20, .24, .05)));
		tone = paper > .5 ? vec3(.62, .60, .54) : tone * (.7 + .6 * s3);
	}
	vec2 k = vec2(max(o.x, o.y) - 22.0, min(o.x, o.y) - 15.0);
	pool = dusk * 1.6 * exp(-dot(k, k) * .05);
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec3 c = tone;
	if (paper < .5) {
		if (abs(p.x) > .62 * (1.0 - p.y * p.y) * (1.0 - .35 * p.y)) discard;
		c *= 1.0 - .35 * smoothstep(.09, .0, abs(p.x)) + .15 * sin(p.y * 22.0 + abs(p.x) * 14.0);
	} else {
		if (abs(p.x) > .72) discard;
		c *= 1.0 - .5 * step(.55, fract(p.y * 5.0)) * step(abs(p.x), .52) * step(abs(p.y), .8);
	}
	ALBEDO = c;
	ROUGHNESS = .85;
	EMISSION = ALBEDO * vec3(1.0, .72, .42) * pool;
	SPECULAR = .2;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
