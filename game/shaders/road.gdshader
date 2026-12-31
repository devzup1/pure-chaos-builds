// The carriageway, 15 cm below the pavements.
shader_type spatial;
render_mode world_vertex_coords;
#include "res://shaders/city.gdshaderinc"
uniform sampler2D mirror : hint_default_black, filter_linear, repeat_disable; // the street seen from below, upside down
uniform float mirrored = 0.0;
uniform mat4 seen; // project through the camera used for the most recent reflection
uniform bool bridge = false; // the deck: one straight road without crossings
uniform sampler2D power_grid : filter_nearest, repeat_disable;
varying vec3 world;
void vertex() { world = VERTEX; }
void fragment() {
	vec2 p = world.xz;
	vec2 s = mod(p + 30.0, 60.0) - 30.0, g = abs(s);
	bool ns = g.x < g.y;
	float r = min(g.x, g.y), along = max(g.x, g.y);
	if (bridge) { ns = false; r = g.y; along = 15.0 + abs(mod(p.x, 30.0) - 15.0); }
	float px = clamp(length(fwidth(p)) * .75, .002, .6), eye = distance(CAMERA_POSITION_WORLD, world);
	vec3 bent;
	vec4 a = paint(world, vec3(0.0, 1.0, 0.0), 0.0, 1.0, bent);
	vec3 b2;
	vec4 worn = paint(world + vec3(17.0, 0.0, 5.0), vec3(0.0, 1.0, 0.0), 1.0, .7, b2);
	float patchy = noise(p * .11), fine = noise(p * .9);
	float old = smoothstep(.45, .7, patchy + .15 * fine);
	vec3 col = mix(a.rgb * 1.25, worn.rgb * .85, old);
	float rough = mix(a.a, worn.a, old);
	bent = normalize(mix(bent, b2, old));
	// repaired trenches and tyre-polished tracks
	float trench = band(mod(along + floor(patchy * 7.0) * 9.0, 41.0) - 20.0, .8, px) * band(r - 3.2, 2.6, px);
	col *= 1.0 - .28 * trench;
	col *= 1.0 - .16 * (1.0 - smoothstep(.1, .5, abs(abs(r - 3.4) - .82)));
	float oil = smoothstep(.62, .9, noise(p * vec2(1.7, 1.7))) * (1.0 - smoothstep(.2, .9, abs(r - 3.4)));
	col *= 1.0 - .35 * oil;
	float gutter = smoothstep(6.3, 6.95, r);
	col = mix(col, col * vec3(.62, .6, .57), gutter);
	float wear = .55 + .45 * smoothstep(.25, .6, noise(p * 3.1) * .6 + a.g * .9);
	float mid = step(11.5, along);
	float yellow = band(abs(r) - .16, .055, px) * mid;
	float white = band(r - 5.0, .05, px) * step(12.5, along) * band(fract(along / 6.0) - .5, .46, px / 6.0) * .0;
	white = max(white, band(along - 8.9, 1.25, px) * band(fract((r + .45) / .9) - .5, .27, px / .9) * step(r, 6.6) * step(7.2, along));
	bool incoming = !bridge && (ns ? s.x * s.y : -s.x * s.y) > 0.0;
	if (incoming) {
		white = max(white, band(along - 11.1, .2, px) * band(r - 3.4, 3.1, px));
		vec2 t = vec2(r - 3.4, along - 15.0);
		white = max(white, band(t.x, .07, px) * band(t.y, 1.2, px));
		white = max(white, band(abs(t.x) - (t.y + 1.7) * .5, .1, px) * band(t.y + 1.25, .45, px));
	}
	// parking bays along the kerb
	white = max(white, band(r - 4.75, .04, px) * step(13.0, along) * band(fract(along * .75) - .5, .25, px));
	float shown = clamp(1.0 - px * 1.2, .35, 1.0) * wear;
	col = mix(col, vec3(.72, .46, .06), yellow * shown);
	col = mix(col, vec3(.68, .68, .64), white * shown);
	rough = mix(rough, .6, max(yellow, white) * shown);
	vec2 h = vec2(r - 1.75, along - 21.0);
	float lid = band(length(h), .42, px), rim = band(length(h) - .42, .05, px);
	col = mix(col, vec3(.07, .068, .065) * (.7 + .5 * step(.5, fract(h.x * 9.0)) * step(.5, fract(h.y * 9.0))), lid);
	col = mix(col, vec3(.03), rim);
	float drain = band(along - 12.6, .5, px) * band(r - 6.72, .2, px);
	col = mix(col, vec3(.02) + .05 * step(.5, fract(along * 7.0)), drain);
	// Cast iron grates and access covers. Dirt masks the exposed metal
	// using the same texture samples as the adjacent worn asphalt.
	float iron = max(max(lid, rim), drain);
	float exposed = iron * (.93 - .47 * smoothstep(.45, .85, fine));
	rough = mix(rough, .37 + .27 * worn.a, iron);
	bent = normalize(mix(bent, vec3(.0, 1., .0), iron * .6));
	ruin(world, bent, col, rough);
	exposed *= 1.0 - ashes * step(max(abs(p.x), abs(p.y)), 316.0);
	// Sample the pole that owns this pool, on the correct side of the street.
	vec2 side = step(vec2(0.),s)*2.-1.;
	vec2 pole = p-s+side*(ns ? vec2(7.33,15.) : vec2(15.,7.33));
	if (bridge) pole=vec2(round(p.x/30.)*30.,side.y*8.);
	vec2 delta = vec2(r-5.9,bridge ? p.x-pole.x : along-15.);
	float pool = dot(delta,delta);
	float supply = texelFetch(power_grid,ivec2(floor(pole*.2+72.5)),0).r;
	EMISSION = col * vec3(1.0, .72, .42) * dusk * 1.5 * exp(-pool * .045) * supply;
	rough = clamp(rough * (.95 - .25 * smoothstep(.5, .8, patchy)), .3, 1.0);
	// last night's rain: damp patches, with standing water in the dips and along the kerbs
	float dip = noise(p * .17 + 7.0) * .72 + noise(p * .8) * .2 + a.g * .16 + .13 * smoothstep(4.4, 6.9, r) + .13 * wet - .06 * step(9.0, along) * (1.0 - smoothstep(0.0, 2.0, r));
	dip -= ashes * step(max(abs(p.x), abs(p.y)), 316.0); // no puddle outlasts it
	float damp = smoothstep(.55, .68, dip), water = smoothstep(.675, .70, dip);
	damp = max(damp, wet * .8);
	col *= 1.0 - .42 * damp;
	rough = mix(rough, .34, damp * .7);
	rough = mix(rough, .2, wet * .6);
	if (water > 0.0) {
		vec2 q = p * 2.3 + TIME * .35;
		vec2 ripple = (vec2(noise(q + vec2(.3, 0.0)), noise(q + vec2(0.0, .3))) - noise(q)) * .02;
		bent = normalize(mix(bent, vec3(ripple.x, 1.0, ripple.y), water));
		rough = mix(rough, .05, water);
		col *= 1.0 - .4 * water;
		float facing = clamp(dot(VIEW, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz), 0.0, 1.0);
		vec4 spot_ = seen * vec4(world, 1.0);
		vec2 at = spot_.xy / max(spot_.w, .001) * .5 + .5 + ripple * vec2(.7, 1.6);
		vec2 edge = min(at, 1.0 - at);
		float view_mask = mirrored * smoothstep(.0, .04, min(edge.x, edge.y)) * step(.001, spot_.w);
		float shine = (.05 + .95 * pow(1.0 - facing, 4.0)) * water * view_mask;
		EMISSION = EMISSION * (1.0 - shine) + min(textureLod(mirror, at, 0.0).rgb, vec3(6.0)) * shine;
		col *= 1.0 - shine;
		SPECULAR = mix(.5, .02, smoothstep(0.0, .2, water) * view_mask);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = exposed * (1. - water);
	gild(world,vec3(0.,1.,0.),ALBEDO,EMISSION,ROUGHNESS,METALLIC,true,world);
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
}
