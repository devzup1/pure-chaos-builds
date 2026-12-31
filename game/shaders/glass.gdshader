// Shop and office glazing. It turns opaque far away, so rooms behind it never need to be drawn out there.
shader_type spatial;
render_mode world_vertex_coords, depth_draw_never, shadows_disabled;
#include "res://shaders/city.gdshaderinc"
varying vec3 world;
varying flat vec3 tint;
varying flat float seed;
varying flat vec4 prm; // width, height, window style + 1 (0 = frameless), original pane seed
varying vec2 at;
instance uniform float outage = 0.;
varying flat float supply;
void vertex() {
	supply = step(.001,COLOR.a) * (1.-outage);
	// Keep the crossbars and distant room lights on a tilted pane.
	vec3 offset = VERTEX - MODEL_MATRIX[3].xyz;
	vec3 x = MODEL_MATRIX[0].xyz, y = MODEL_MATRIX[1].xyz;
	at = vec2(dot(offset,x) / max(.0001,length(x)), dot(offset,y) / max(.0001,length(y)));
	prm = INSTANCE_CUSTOM;
	seed = hash(vec2(prm.w,1.73));
	VERTEX = warp_city(VERTEX);
	world = VERTEX; tint = COLOR.rgb;
	NORMAL = normalize(NORMAL + (vec3(hash(vec2(seed, 1.7)), hash(vec2(seed, 5.1)), hash(vec2(seed, 9.3))) - .5) * .02);
}
void fragment() {
	float eye = distance(CAMERA_POSITION_WORLD, world);
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	float far = smoothstep(55.0, 95.0, eye);
	float room = .35 + .65 * seed;
	ALBEDO = mix(tint, vec3(.03, .04, .05), far);
	ROUGHNESS = .05;
	METALLIC = .0;
	SPECULAR = .85;
	EMISSION = far * mix(vec3(.05, .055, .06), vec3(1.0, .78, .5) * .75 * room, dusk);
	ALPHA = mix(mix(.12, .62, f), .97, far);
	EMISSION *= supply;
	if (prm.z > .5) { // the same bars the facade shader draws, so opening a storey does not change its windows
		vec2 px = fwidth(at), hm = prm.xy * .5;
		int si = int(prm.z - .5);
		float bar = 1.0 - band(at.x, hm.x - .045, px.x) * band(at.y, hm.y - .045, px.y);
		if (si == 1) bar = max(bar, band(at.y - .02, .03, px.y));
		if (si == 6) bar = max(bar, band(at.x, .035, px.x));
		if (si == 2) bar = max(bar, max(band(at.x, .022, px.x), band(at.y - hm.y * .35, .022, px.y)));
		if (si == 5) bar = max(bar, band(abs(at.x) - hm.x * .53, .03, px.x));
		ALBEDO = mix(ALBEDO, si == 1 || si == 6 ? vec3(.62, .6, .56) : vec3(.12, .13, .14), bar);
		ROUGHNESS = mix(ROUGHNESS, .5, bar);
		EMISSION *= 1.0 - bar;
		ALPHA = max(ALPHA, bar);
	}
}
