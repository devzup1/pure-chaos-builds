// Boxes and cylinders of real geometry: walls, ledges, counters, poles, lamps.
// INSTANCE_CUSTOM: glow, signal axis (1/2) or 3 = slab with ceiling below, signal lamp or indoor light level, surface layer + 1 (99 = water)
shader_type spatial;
render_mode world_vertex_coords;
#include "res://shaders/city.gdshaderinc"
uniform bool ns_go = true;
varying vec3 world;
varying vec3 nrm;
varying flat vec4 prm;
varying vec3 tint;
instance uniform float outage = 0.;
varying flat float supply;
void vertex() {
	supply = step(.001,COLOR.a) * (1.-outage);
	VERTEX = warp_city(round_edge(VERTEX, CUSTOM0.xyz, MODEL_MATRIX, .09));
	world = VERTEX; nrm = NORMAL; prm = INSTANCE_CUSTOM; tint = COLOR.rgb;
}
void fragment() {
	vec3 n = normalize(nrm), bent = n;
	vec3 col = tint, em = tint * prm.x;
	float rough = .55, metal = 0.0;
	if (prm.y > 2.5 && n.y < -.6) {
		col = ceiling_look(world.xz, length(fwidth(world.xz)) / 1.2, em);
		rough = .9;
		em += col * .42 * prm.z;
	} else if (prm.y > .5 && prm.y < 2.5) {
		bool go = prm.y < 1.5 ? ns_go : !ns_go;
		col = prm.z < .5 ? vec3(1.0, .03, .01) : (prm.z < 1.5 ? vec3(1.0, .5, .02) : vec3(.02, 1.0, .35));
		bool on = go ? prm.z > 1.5 : prm.z < .5;
		em = on ? col * 4.0 : vec3(0.0);
		col *= .08;
	} else if (prm.w > 98.0) {
		vec2 g = vec2(0.0), p = world.xz;
		for (int i = 0; i < 3; i++) {
			float k = 1.6 * pow(1.9, float(i));
			vec2 d = vec2(cos(float(i) * 2.1), sin(float(i) * 2.1)), q = p * k + d * TIME * 1.1;
			g += vec2(noise(q + vec2(.2, 0.0)), noise(q + vec2(0.0, .2))) - noise(q);
		}
		bent = normalize(vec3(-g.x * .5, 1.0, -g.y * .5));
		// tiles under a hand's depth of water
		vec2 tile = fract((p + g * .25) * 2.5);
		col = vec3(.05, .16, .17) * (.8 + .35 * hash(floor((p + g * .25) * 2.5))) * (.7 + .3 * step(.05, min(tile.x, tile.y)));
		rough = .05; em = vec3(0.0);
		SPECULAR = .75;
	} else if (prm.w > .5) {
		vec4 t = paint(world, n, prm.w - 1.0, 1.0, bent);
		col = tint * t.rgb;
		rough = t.a;
	} else { metal = .25; rough = .48; }
	if (prm.y < .5 || prm.y > 2.5 && n.y > -.6) em += col * indoor(bent, prm.z);
	if (prm.y < .5 || prm.y > 2.5) soak(world, n, bent, col, rough);
	wear_edge(on_edge(nrm), col, rough);
	em *= supply;
	gild(world,nrm,col,em,rough,metal,true,world);
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = em;
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
}
