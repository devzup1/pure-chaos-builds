// Thin burn marks. The glow dies in seconds, the soot fades slowly.
shader_type spatial;
render_mode world_vertex_coords, depth_draw_never;
#include "res://shaders/city.gdshaderinc"
#include "res://shaders/shore.gdshaderinc"
uniform float clock_s;
varying vec3 world;
varying flat vec4 prm;
// INSTANCE_CUSTOM: when it burnt, radius, what it lies on (0 street, 1 sand, 2 bridge), height above that
void vertex() {
	prm = INSTANCE_CUSTOM;
	if (prm.z > 1.5) // same as city.gd deck_y
		VERTEX.y = -.15 + 13.0 * smoothstep(0.0, 150.0, min(VERTEX.x - 312.0, 708.0 - VERTEX.x)) + .15 * smoothstep(6.75, 7.15, abs(VERTEX.z)) + prm.w;
	else if (prm.z > .5) VERTEX.y = sand_y(VERTEX.xz) + .03 + prm.w;
	world = VERTEX;
}
void fragment() {
	// nothing hangs in the air past the quay or the side of the bridge
	bool deck = world.x > 306.8 && world.x < 713.2 && abs(world.z) < 12.0;
	if (prm.z > 1.5 ? !deck : prm.z < .5 && !deck && off_shore(world.xz) > 0.0) discard;
	vec2 p = UV * 2.0 - 1.0;
	float age = max(0.0, clock_s - prm.x), edge = length(p);
	float n = .51 * noise(world.xz * 1.93) + .29 * noise(world.xz * 5.0) + .2 * noise(world.xz * 14.0);
	float fade = 1.0 - smoothstep(22.0, 38.0, age);
	float core = 1.0 - smoothstep(.15, .85, edge + .4 * (n - .5));
	float spokes = noise(vec2(atan(p.y, p.x) * 4.0, 3.0 + prm.x)) * (1.0 - smoothstep(.4, 1.0, edge));
	ALBEDO = vec3(.012, .011, .011) * (.6 + n);
	ROUGHNESS = .95;
	// glowing cracks: thin lines where two noise fields cross their middle, hottest at the centre
	float crack = abs(noise(world.xz * 1.15) - .5) * .9 + abs(noise(world.xz * 2.7 + 9.0) - .5) * .35;
	float w = fwidth(crack);
	float hot = (1.0 - smoothstep(.012, .03 + w, crack)) * smoothstep(.75, .1, edge);
	EMISSION = vec3(3.2, .5, .1) * hot * exp(-age * .9);
	ALPHA = fade * clamp(core * (.25 + .55 * smoothstep(.3, .7, n)) + spokes * .45 * core, 0.0, .85);
}
