// The beaches: dry sand with wind ripples, dark wet sand where the waves run up, and the slope under the water.
shader_type spatial;
render_mode world_vertex_coords;
#include "res://shaders/city.gdshaderinc"
#include "res://shaders/shore.gdshaderinc"
varying vec3 world;
varying vec3 nrm;
void vertex() { world = VERTEX; nrm = NORMAL; }
float net(vec2 p) {
	vec2 q = p + vec2(noise(p * .7 + TIME * .5), noise(p * .7 - TIME * .43 + 5.0)) * 1.7;
	return pow(1.0 - abs(noise(q) * 2.0 - 1.0), 7.0) + .6 * pow(1.0 - abs(noise(q * 1.9 + 3.0) * 2.0 - 1.0), 9.0);
}
float bumps(vec2 p, float fine, float dry) {
	float rib = sin(p.x * 5.2 + p.y * 3.1 + noise(p * .45) * 9.0) * (.4 + .6 * noise(p * .3 + 9.0));
	float dents = noise(p * 1.3) * .7 + noise(p * 3.1 + 4.0) * .4;
	return (rib * .012 + dents * .035) * dry + (noise(p * 14.0) * .006 + noise(p * 41.0) * .003) * fine;
}
void fragment() {
	vec2 p = world.xz;
	float eye = distance(CAMERA_POSITION_WORLD, world), px = length(fwidth(p));
	float fine = 1.0 - smoothstep(.02, .12, px), wide = 1.0 - smoothstep(.12, .7, px);
	float up = world.y - SEA_Y;               // height above the still sea
	vec2 inland = inland_dir(p);
	float phase = surf_phase(p,inland), front = surf_front(phase);
	float lately = max(front, .1 - .035 * phase); // it stays wet for a while after the sheet has drained
	float damp = 1.0 - smoothstep(lately, lately + .12 + .06 * noise(p * .8), up);
	float sheet = (1.0 - smoothstep(front - .012, front, up)) * step(.004, front) * step(0.0, up);
	vec3 n = normalize(nrm);
	float dry = 1.0 - damp * .75, e = .03;
	float h = bumps(p, fine, dry);
	vec2 g = vec2(bumps(p + vec2(e, 0.0), fine, dry) - h, bumps(p + vec2(0.0, e), fine, dry) - h) / e * wide;
	vec3 bent = normalize(n - vec3(g.x, 0.0, g.y) * (1.0 - .8 * sheet));
	float drift = noise(p * .07) * .6 + noise(p * .33) * .4;
	vec3 col = mix(vec3(.3, .22, .13), vec3(.38, .29, .18), drift);
	float grain = hash(floor(p * 160.0));
	col *= mix(1.0, .82 + .34 * grain, fine);
	float near = 1.0 - smoothstep(.004, .02, px);
	vec2 cell = floor(p * 70.0), in_ = fract(p * 70.0) - .5 - .5 * (vec2(hash(cell + 5.0), hash(cell + 11.0)) - .5);
	float chip = hash(cell), dot_ = 1.0 - smoothstep(.12, .24, length(in_ * vec2(1.0, 1.0 + hash(cell + 17.0))));
	col = mix(col, chip > .975 ? vec3(.6, .54, .46) : vec3(.13, .1, .07), .6 * near * dot_ * step(.93, chip)); // crushed shell and dark grit
	// the line of weed and froth the last high water left
	float line = band(up - .27 - .07 * (noise(p * .21) - .5), .09 * noise(p * .9), .03) * smoothstep(.4, .62, noise(p * 1.1 + 8.0)) * smoothstep(.45, .62, noise(p * 9.0) * .6 + noise(p * 21.0) * .4);
	col = mix(col, vec3(.03, .025, .012), line * .8);
	col *= mix(vec3(1.0), vec3(.52, .5, .5), damp);
	float rough = mix(.95, .34, damp * smoothstep(-.1, .1, up));
	float foam = 0.0;
	if (sheet > 0.0) {
		foam = surf_foam(p,inland,phase,front,front-up,px) * smoothstep(0.,.35,sheet);
		rough = mix(rough, .08, sheet);
		col = mix(col, col * vec3(.8, .95, .95), sheet);
	}
	col = mix(col, vec3(.86, .9, .9), clamp(foam, 0.0, 1.0) * .85);
	rough = mix(rough, .8, foam);
	float under = step(world.y, SEA_Y), sunk = clamp((SEA_Y - world.y) / 22.0, 0.0, 1.0);
	col = mix(col, vec3(.05, .1, .05), smoothstep(.62, .74, noise(p * .13 + 40.0)) * .7 * smoothstep(.1, .3, sunk)); // weed
	EMISSION = col * vec3(.7, 1.0, .95) * net(p * .55) * (1.0 - .45 * sunk) * 1.2 * (1.0 - dusk) * smoothstep(0.0, .35, SEA_Y - world.y);
	if (under < .5) { float r = rough; vec3 b = bent; soak(world, n, b, col, r); rough = min(rough, r); }
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = mix(.18, .5, damp);
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
}
