// Lawns near the lens. Each tuft finds its own place, height and colour from the grid cell it sits in.
shader_type spatial;
render_mode world_vertex_coords, cull_disabled;
#include "res://shaders/city.gdshaderinc"
uniform sampler2D plots : filter_nearest, repeat_disable;
uniform float range = 16.0;
uniform vec3 feet;
varying vec3 tone;
varying float pool;
void vertex() {
	vec2 cell = MODEL_MATRIX[3].xz, id = round(cell / .34);
	vec3 v = VERTEX - MODEL_MATRIX[3].xyz;
	float s0 = hash(id + .5), s1 = hash(id.yx * 1.3 + 9.0);
	vec2 at = cell + (vec2(s0, s1) - .5) * .34, l = mod(at, 60.0) - 30.0, o = abs(l);
	// the same outline the pavement shader paints
	bool lawn = texelFetch(plots, ivec2(floor(at / 60.0)) + 5, 0).r > .5 && max(o.x, o.y) < 19.05 && min(o.x, o.y) > 3.25 && length(l) > 8.75;
	float grow = 1.0 - smoothstep(range * .55, range, distance(at, CAMERA_POSITION_WORLD.xz));
	if (!lawn || grow < .02 || ashes * step(max(abs(at.x), abs(at.y)), 316.0) > .5) VERTEX = vec3(0.0, -90.0, 0.0);
	else {
		float h = UV.y, tall = mix(.05, .15, noise(at * .45)) * (.7 + .6 * s1) * grow;
		float a = s0 * 6.28;
		v.xz = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * v.xz * (1.0 + .5 * s1);
		vec2 lean = vec2(sin(TIME * 1.7 + at.x * .8 + at.y * .3), cos(TIME * 1.3 + at.y * .7)) * .035;
		vec2 off = at - feet.xz;
		float press = (1.0 - smoothstep(.2, .6, length(off))) * step(abs(feet.y), .5);
		lean += normalize(off + 1e-4) * press * .14;
		VERTEX = vec3(at.x + v.x + lean.x * h, v.y * tall * (1.0 - .7 * press), at.y + v.z + lean.y * h);
		float dry = noise(at * .23) * .6 + noise(at * 1.1) * .4;
		vec3 ground = textureLod(skin, vec3(at / SPAN[4], 4.0), 3.0).rgb * mix(vec3(.42, .72, .34), vec3(.72, .82, .42), dry * .7);
		tone = ground * mix(.7, 1.55, h) * (.8 + .4 * hash(id + UV.x * 7.0));
	}
	vec2 k = vec2(max(o.x, o.y) - 22.0, min(o.x, o.y) - 15.0);
	pool = dusk * 1.6 * exp(-dot(k, k) * .05);
	NORMAL = normalize(vec3(v.x * 2.0, 1.0, v.z * 2.0));
}
void fragment() {
	ALBEDO = tone;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	BACKLIGHT = tone * .5;
	ROUGHNESS = .9;
	EMISSION = ALBEDO * vec3(1.0, .72, .42) * pool;
	SPECULAR = .15;
}
