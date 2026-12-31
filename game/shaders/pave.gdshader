// One raised block: kerb, pavement, and either a courtyard or a park inside.
// INSTANCE_CUSTOM.x: 0 = built-up, 1 = park, 2 = main plaza
shader_type spatial;
render_mode world_vertex_coords;
#include "res://shaders/city.gdshaderinc"
varying vec3 world;
varying vec3 local;
varying vec3 nrm;
varying flat float kind;
uniform sampler2D power_grid : filter_nearest, repeat_disable;
void vertex() { world = VERTEX; local = VERTEX - MODEL_MATRIX[3].xyz; nrm = NORMAL; kind = INSTANCE_CUSTOM.x; }
void fragment() {
	vec3 n = normalize(nrm), bent;
	vec2 o = abs(local.xz);
	float reach = max(o.x, o.y), px = clamp(length(fwidth(world.xz)) * .75, .002, .6);
	vec4 t = paint(world, n, 2.0, 1.0, bent);
	vec3 col = t.rgb * (.86 + .24 * noise(world.xz * .5));
	float rough = t.a;
	// rounded-corner distance to the kerb line
	vec2 c = max(o - 20.0, vec2(0.0));
	float kerb = o.x > 20.0 && o.y > 20.0 ? 3.0 - length(c) : 23.0 - reach;
	if (n.y < .9 || kerb < .22) { col = vec3(.5, .485, .45) * (.75 + .3 * noise(world.xz * 2.3 + world.y * 5.0)); rough = .85; bent = n; }
	else {
		col *= 1.0 - .4 * band(kerb - .22, .012, px);
		// gum, stains
		col *= 1.0 - .22 * smoothstep(.72, .8, noise(world.xz * 6.3)) * clamp(1.0 - px * 6.0, 0.0, 1.0);
		if (reach < 18.95 && kind < .5) {
			vec4 u = paint(world, n, 3.0, 1.0, bent);
			col = u.rgb * .8; rough = u.a;
		}
		if (kind > .5 && reach < 19.2) {
			float ring = length(local.xz), lane = min(o.x, o.y);
			bool lawn = lane > 3.1 && ring > 8.6;
			float lip = max(band(lane - 3.1, .09, px) * step(8.6, ring), band(ring - 8.6, .09, px) * step(3.1, lane));
			if (lawn) {
				vec4 u = paint(world, n, 4.0, 1.0, bent);
				float dry = noise(world.xz * .23) * .6 + noise(world.xz * 1.1) * .4;
				col = u.rgb * mix(vec3(.42, .72, .34), vec3(.72, .82, .42), dry * .7);
				rough = .95;
			} else {
				vec4 u = paint(world, n, 3.0, .8, bent);
				col = u.rgb * vec3(1.02, .96, .88); rough = u.a;
			}
			col = mix(col, vec3(.4, .38, .35), lip);
		} else if (kind > .5) col = mix(col, vec3(.4, .38, .35), band(reach - 19.2, .1, px));
	}
	ruin(world, bent, col, rough);
	soak(world, n, bent, col, rough);
	float along = min(o.x, o.y), pool = dot(vec2(reach - 22.0, along - 15.0), vec2(reach - 22.0, along - 15.0));
	vec2 block = world.xz-local.xz, side = step(vec2(0.),local.xz)*2.-1.;
	vec2 pole = block+side*(o.x>o.y ? vec2(22.67,15.) : vec2(15.,22.67));
	float supply = texelFetch(power_grid,ivec2(floor(pole*.2+72.5)),0).r;
	EMISSION = col * vec3(1.0, .72, .42) * dusk * 1.6 * exp(-pool * .05) * supply;
	if (kind < .5) {
		float rooms = texelFetch(power_grid,ivec2(floor((block+side*10.)*.2+72.5)),0).g;
		EMISSION += col * vec3(1.0, .74, .46) * dusk * .5 * (1.-smoothstep(19.,21.5,reach)) * rooms;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = 0.;
	gild(world,nrm,ALBEDO,EMISSION,ROUGHNESS,METALLIC,true,world);
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
}
