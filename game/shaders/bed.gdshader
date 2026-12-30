// The sea bed, and all that stands in the water: sand, stone, weed, and the net of light the waves throw down.
shader_type spatial;
render_mode world_vertex_coords;
#include "res://shaders/city.gdshaderinc"
varying vec3 world;
varying vec3 nrm;
void vertex() { world = VERTEX; nrm = NORMAL; }
float net(vec2 p) {
	vec2 q = p + vec2(noise(p * .7 + TIME * .5), noise(p * .7 - TIME * .43 + 5.0)) * 1.7;
	return pow(1.0 - abs(noise(q) * 2.0 - 1.0), 7.0) + .6 * pow(1.0 - abs(noise(q * 1.9 + 3.0) * 2.0 - 1.0), 9.0);
}
void fragment() {
	vec3 n = normalize(nrm), bent = n;
	vec2 p = world.xz;
	vec3 col;
	if (n.y > .7 && world.y < -20.0) {
		float drift = noise(p * .05) * .6 + noise(p * .21) * .4, rib = sin(p.x * 2.6 + noise(p * .35) * 7.0 + p.y * .8);
		col = mix(vec3(.34, .3, .21), vec3(.2, .2, .15), smoothstep(.4, .7, drift)) * (.86 + .14 * noise(p * 9.0));
		col = mix(col, vec3(.05, .1, .05), smoothstep(.62, .74, noise(p * .13 + 40.0)) * .8); // weed
		bent = normalize(vec3(cos(p.x * 2.6 + noise(p * .35) * 7.0 + p.y * .8) * .16, 1.0, .03));
		col *= .93 + .07 * rib;
	} else {
		vec4 t = paint(world, n, 9.0, 1.0, bent);
		col = t.rgb * mix(vec3(.55, .6, .5), vec3(.2, .3, .18), smoothstep(.35, .7, noise(world.xz * .5 + world.y * .4)));
	}
	float sunk = clamp((-2.4 - world.y) / 22.0, 0.0, 1.0);
	EMISSION = col * vec3(.7, 1.0, .95) * net((p + n.xz * world.y) * .55) * max(n.y, .25) * (1.0 - .45 * sunk) * 1.5 * (1.0 - dusk) * step(world.y, -2.4);
	ALBEDO = col;
	ROUGHNESS = .95;
	SPECULAR = .1;
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
}
