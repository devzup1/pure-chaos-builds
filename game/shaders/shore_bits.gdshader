// What lies on the beaches. COLOR: tint. INSTANCE_CUSTOM: kind (0 thing, 1 stone, 2 grass that sways), seed.
shader_type spatial;
render_mode world_vertex_coords, cull_disabled;
#include "res://shaders/city.gdshaderinc"
#include "res://shaders/shore.gdshaderinc"
varying vec3 world;
varying flat vec2 kind;
varying float tip;
void vertex() {
	kind = INSTANCE_CUSTOM.xy;
	tip = UV.y;
	if (kind.x > 1.5) {
		float gust = noise(VERTEX.xz * .12 + TIME * .5);
		VERTEX.xz += vec2(.8, .5) * tip * tip * (.05 + .16 * gust + .03 * sin(TIME * 3.1 + kind.y * 40.0));
	}
	world = VERTEX;
}
void fragment() {
	vec3 col = COLOR.rgb, n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), bent = n;
	if (!(dot(n, n) > .5)) { n = bent = vec3(0.0, 1.0, 0.0); }
	float rough = .85, up = world.y - SEA_Y;
	if (kind.x > .5 && kind.x < 1.5) {
		float px = length(fwidth(world)), fine = 1.0 - smoothstep(.01, .08, px);
		vec2 q = abs(n.y) > .6 ? world.xz : vec2(world.x + world.z, world.y);
		float a = noise(q * 1.7 + kind.y * 9.0), b = noise(q * 7.0), c = noise(q * 23.0);
		col *= .68 + .34 * a + .2 * b * fine + .16 * (c - .5) * fine;
		col = mix(col, vec3(.62, .6, .54), .35 * smoothstep(.6, .8, noise(q * 5.1 + 20.0) * .6 + noise(q * 17.0) * .4) * fine * step(.25, up)); // lichen
		float weed = (1.0 - smoothstep(-.1, .28, up + (a - .5) * .3)) * smoothstep(-.2, .5, n.y + .35);
		col = mix(col, vec3(.055, .085, .025), weed * .8);
		float damp = 1.0 - smoothstep(.12, .34, up + (b - .5) * .1);
		col *= 1.0 - .45 * damp;
		rough = mix(.9, .3, damp);
		bent = normalize(n + (vec3(b, noise(q * 7.0 + 31.0), noise(q * 7.0 + 57.0)) - .5) * .55 * fine);
	} else if (kind.x > 1.5) {
		col *= .4 + .5 * tip;
		bent = normalize(vec3(n.x * .3, 1.0, n.z * .3));
	}
	if (up > .3) soak(world, n, bent, col, rough);
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = .35;
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
}
