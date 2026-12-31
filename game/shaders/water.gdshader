// The bay, from above and from below. A finely divided patch bends where something has just gone in.
shader_type spatial;
render_mode world_vertex_coords, cull_disabled, depth_draw_always;
#include "res://shaders/city.gdshaderinc"
#include "res://shaders/shore.gdshaderinc"
global uniform float rain;
uniform sampler2D mirror : hint_default_black, filter_linear, repeat_disable;
uniform sampler2D background : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform float mirrored = 0.0;
uniform mat4 seen; // the view the reflection was drawn for, up to a sixtieth of a second ago
uniform vec4 islands[2]; // centre and half extents in metres
uniform vec2 towers;
instance uniform float bends = 0.0; // 1 on the patch; the big plane leaves a hole for it
uniform float patch = 0.0;
uniform vec2 spot = vec2(0.0);      // middle of the patch
uniform vec4 ring = vec4(0.0, 0.0, 9.0, 0.0); // last splash: x, z, age, size
uniform bool wakes = false;
uniform vec4 wake[14];             // x, z, age, strength
varying vec3 world;
// Height of the surface, and how white it is.
float press(vec2 p, out float white) {
	vec2 d = p - spot;
	float edge = 1.0 - smoothstep(patch * .72, patch * .97, max(abs(d.x), abs(d.y)));
	white = 0.0;
	float y = 0.0;
	if (ring.z < 3.0) {
		float r = distance(p, ring.xy), front = 1.0 + ring.z * 5.0, k = ring.w * exp(-ring.z * 1.5);
		y += k * (.9 * exp(-pow((r - front) * .8, 2.0)) - 1.2 * exp(-r * r * .25) * cos(ring.z * 5.0));
		white += k * .75 * exp(-pow((r - front) * .9, 2.0)) + k * .5 * (1.0 - smoothstep(0.0, front, r)) * noise(p * 2.0 + TIME);
	}
	return y * edge;
}
void vertex() {
	world = VERTEX;
	if (bends > .5) {
		float w;
		VERTEX.y += press(VERTEX.xz, w);
		world = VERTEX;
	}
}
// Differentiate the same four samples as city noise. Rotating and stretching the
// lattice gives each train of waves its own direction and length along the crest.
vec3 wave_sample(vec2 p, vec2 direction, float scale, float speed, float footprint) {
	vec2 across = vec2(-direction.y, direction.x);
	vec2 q = vec2(dot(p, direction), dot(p, across) * .46) * scale;
	q.x -= TIME * speed;
	vec2 i = floor(q), u = fract(q);
	vec2 t = u * u * (3.0 - 2.0 * u);
	float a = hash(i), b = hash(i + vec2(1, 0)), c = hash(i + vec2(0, 1)), d = hash(i + 1.0);
	vec2 grad = vec2(mix(b - a, d - c, t.y), mix(c - a, d - b, t.x)) * (6.0 * u * (1.0 - u));
	float visible = 1.0 - smoothstep(.23, .85, footprint * scale);
	float height = mix(mix(a,b,t.x),mix(c,d,t.x),t.y);
	return vec3(direction * grad.x + across * grad.y * .46, height) * visible;
}
vec2 slope(vec2 p, vec2 direction, float scale, float speed, float footprint) {
	return wave_sample(p,direction,scale,speed,footprint).xy;
}

float shore_distance(vec2 p) {
	vec2 home = abs(p - islands[0].xy) - islands[0].zw;
	vec2 isle = abs(p - islands[1].xy) - islands[1].zw;
	vec2 foot = vec2(min(abs(p.x - towers.x), abs(p.x - towers.y)), abs(p.y)) - vec2(6.5, 18.5);
	return min(min(length(max(home, vec2(0.0))), length(max(isle, vec2(0.0)))), length(max(foot, vec2(0.0))));
}

vec3 seen_at(vec2 uv, mat4 inv_proj, mat4 inv_view) {
	vec4 hit = inv_proj * vec4(uv * 2.0 - 1.0, textureLod(depth_map, uv, 0.0).r, 1.0);
	return (inv_view * vec4(hit.xyz / max(hit.w, .00001), 1.0)).xyz;
}

// Reconstruct the vertical distance to submerged geometry. A glancing ray
// travels much further in the bay but should not change the colour of the water.
float depth_below(vec2 uv, mat4 inv_proj, mat4 inv_view) {
	float z = textureLod(depth_map, uv, 0.0).r;
	vec4 hit = inv_proj * vec4(uv * 2.0 - 1.0, z, 1.0);
	return world.y - (inv_view * vec4(hit.xyz / max(hit.w, .00001), 1.0)).y;
}

void fragment() {
	vec2 p = world.xz;
	float footprint = max(length(dFdx(p)), length(dFdy(p)));
	if (bends < .5 && max(abs(p.x - spot.x), abs(p.y - spot.y)) < patch * .985) discard;
	float eye = distance(CAMERA_POSITION_WORLD, world);
	float wind = noise(p * .063 + vec2(.08, -.04) * TIME);
	vec2 wind_dir = vec2(.8,.6);
	vec3 long_wave = wave_sample(p,wind_dir,.16,.42,footprint);
	vec3 cross_wave = wave_sample(p,vec2(.28,.96),.38,.62,footprint);
	vec2 swell = (long_wave.xy + cross_wave.xy) * .15;
	vec2 chop = p + swell * .38;
	vec2 g = swell + slope(chop, vec2(.96, -.28), .87, .85, footprint) * .145;
	g += slope(chop, vec2(.6, .8), 2.15, 1.26, footprint) * .125;
	g += slope(chop, vec2(-.8, .6), 5.8, 1.8, footprint) * .095;
	g *= .72 + .66 * wind + .3 * rain;
	if (rain > 0.0) { // pocked by drops
		g += slope(p, vec2(.6, -.8), 8.0, 9.0, footprint) * .15 * rain;
	}
	// Reuse the height samples that generated the normals. The fine breakup
	// moves at the long wave's phase velocity, with local motion from the chop.
	vec2 foam_uv = p - wind_dir * (TIME * (.42/.16)) + swell * 1.1;
	vec2 spray_uv = p;
	float spray_mix = 0.;
	float white = 0.0;
	if (bends > .5) {
		float a, b, y = press(p, white);
		g += vec2(press(p + vec2(.18, 0.0), a) - y, press(p + vec2(0.0, .18), b) - y) / .18 * .8;
		vec2 radial = p - ring.xy;
		spray_uv = p - radial / max(length(radial),.1) * ring.z * 5.;
		spray_mix = smoothstep(.015,.25,white);
	}
	float deep = SEA_Y - sand_y(p);
	float peak = long_wave.z * .67 + cross_wave.z * .33;
	float breaking = smoothstep(.72,.93,peak + .038*rain) * smoothstep(.38,2.,deep);
	white = max(white, breaking * (.55 + .25 * wind + .12 * rain));
	if (wakes) {
		vec2 trail = p + swell * 1.55;
		for (int i = 0; i < 13; i++) { // a line of foam under the spray, widening as it ages
			vec4 u = wake[i], v = wake[i + 1];
			if (u.z > 4.0 || u.w + v.w <= 0.0) continue;
			vec2 s = v.xy - u.xy;
			float t = dot(trail - u.xy, s) / max(dot(s, s), .01);
			if (t < -.02 || t > 1.02) continue; // beside the line, never ahead of its end
			float age = mix(u.z, v.z, t);
			float off = distance(trail, u.xy + s * t), wide = .55 + age * .75;
			float k = .8 * mix(u.w, v.w, t) * smoothstep(.08, .7, age) * exp(-age * .9) * (.45 + noise(foam_uv * 1.9));
			white = max(white, k * exp(-pow(off / wide, 2.0)));
		}
	}
	// Waves lap against the quays and bridge piers.
	float shore = shore_distance(p);
	float wash = noise(foam_uv * .72);
	float edge = 1. - smoothstep(.03, .27 + .89 * peak, shore + .32 * (wash - .5));
	white = max(white, edge * (.18 + .67 * peak));
	float surf = 0.;
	if (deep < 1.3 && deep > -.1) {
		vec2 inland = inland_dir(p);
		float phase = surf_phase(p,inland), front = surf_front(phase), gap = deep + front;
		surf = surf_foam(p,inland,phase,front,gap,footprint);
		float x = gap * 11.;
		g += inland * (.41 * x * exp(-x*x)) * smoothstep(.02,.25,phase) * (1.-smoothstep(.87,1.,phase));
	}
	vec3 n = normalize(vec3(-g.x, 1.0, -g.y));
	if (FRONT_FACING && eye < 90.0) {
		// Foam gathers around whatever stands in the water: stones, posts, someone wading.
		float near = 0.0;
		vec2 step_ = vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]) * .5 / eye;
		for (int i = 0; i < 6; i++) {
			float a = float(i) * 1.0472 + wash * 2.0, r = i % 2 == 0 ? .22 : .5;
			vec3 it = seen_at(SCREEN_UV + vec2(cos(a), sin(a) * .6) * r * step_, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
			near += (1.0 - smoothstep(.15, .75, distance(it.xz, p))) * step(world.y + .065, it.y) * step(it.y, world.y + 1.2);
		}
		white = max(white, clamp(near * .45, 0.0, .85) * (.3 + .45 * peak + .25 * wash) * (1.0 - smoothstep(60.0, 90.0, eye)));
	}
	float lace = froth(foam_uv, footprint);
	if (spray_mix > 0.) lace = mix(lace, froth(spray_uv,footprint), spray_mix);
	white = clamp(white, 0.0, 1.0);
	white = white > .01 ? .9 * smoothstep(0.0, .3, white) * smoothstep(.98 - .72 * white, 1.3 - .72 * white, lace + .3) : 0.0;
	white = max(white,surf);
	if (FRONT_FACING) {
		float depth = depth_below(SCREEN_UV, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
		float shallows = 1.0 - smoothstep(1.0, 9.0, deep);
		// Clear over the sand, turquoise where it is a few metres deep, then deep blue.
		vec3 body = mix(vec3(.012, .125, .128), vec3(.004, .03, .066), smoothstep(2.0, 12.0, deep + (wind - .5) * 3.0));
		body *= .78 + .4 * wind + .3 * dot(g, vec2(.8, .6));
		float thin = max(deep, 0.0);
		body = body * (1.0 - exp(-thin * .62)) + vec3(.2, .155, .095) * exp(-vec3(1.15, .42, .36) * thin);
		// Light focuses in narrow bands below the wind ripples near the shore.
		vec2 refracted = p * .72 + swell * 1.8;
		float caustic = 1.0 - abs(2.0 * noise(refracted + TIME * .31) - 1.0);
		body += vec3(.008, .025, .022) * pow(caustic, 6.0) * shallows * (1.0 - dusk) * (1.0 - smoothstep(.09, .48, footprint));
		ALBEDO = mix(body, vec3(.78, .86, .88), white);
		ROUGHNESS = mix(.095 + .12 * rain + .12 * smoothstep(.03, .7, footprint), .8, white);
		NORMAL = mat3(VIEW_MATRIX) * n;
		// Project the reflected ray in the mirrored camera's basis. The vertical
		// flip also applies to the undisturbed position on the plane.
		vec3 ray = (world - CAMERA_POSITION_WORLD) / max(eye, .01);
		vec3 reflected = reflect(ray, n);
		reflected.y = -reflected.y;
		vec3 tilt = mat3(VIEW_MATRIX) * (reflected - ray);
		vec2 offset = tilt.xy * vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]) * .085;
		vec4 spot_ = seen * vec4(world, 1.0);
		vec2 at = spot_.xy / max(spot_.w, .001) * .5 + .5 + offset;
		vec2 border = min(at, 1.0 - at);
		float reflectivity = mirrored * smoothstep(.0, .06, min(border.x, border.y)) * step(.001, spot_.w);
		float facing = clamp(-ray.y, .0, 1.0);
		// Looked at from above the water shows what is in it, far out it shows the sky.
		float sky = .035 + .6 * pow(1.0 - facing, 4.0) * smoothstep(8.0, 110.0, eye) + .2 * pow(1.0 - facing, 3.0);
		float shine = sky * reflectivity * (1.0 - white);
		ALBEDO *= 1.0 - .8 * sky * (1.0 - white);
		// The planar view already contains the sky. Limit the second sky
		// reflection from the environment at grazing angles.
		RADIANCE = vec4(vec3(0.0), reflectivity * (1.0 - white) * (.22 + .56 * pow(1.0 - facing, 2.0)));
		EMISSION = min(textureLod(mirror, at, 0.0).rgb, vec3(3.0)) * shine;
		// Submerged pilings and walls are visible through the water. Fall back
		// to the original sample if a ripple would pull in a foreground object.
		if (depth >= 0.0 && depth < 9.0 && eye < 140.0) {
			vec2 bent = SCREEN_UV + NORMAL.xy * .016 * smoothstep(.0, .8, depth);
			float distorted = depth_below(bent, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
			if (distorted < 0.0 || distorted > 9.0 || any(lessThan(bent, vec2(0.0))) || any(greaterThan(bent, vec2(1.0)))) {
				bent = SCREEN_UV;
				distorted = depth;
			}
			vec3 through = textureLod(background, bent, 0.0).rgb;
			float clear = (1.0 - smoothstep(.6, 9.0, max(depth, distorted))) * (1.0 - smoothstep(90.0, 140.0, eye));
			clear *= (1.0 - white) * smoothstep(.03, .2, facing);
			ALBEDO *= 1.0 - clear * .8;
			EMISSION += through * exp(-vec3(.75, .16, .13) * distorted) * clear;
		}
		SPECULAR = mix(.48, .30, reflectivity) * (1.0 - white);
	} else {
		// From below: daylight overhead in one bright round window, the deep mirrored everywhere else.
		vec3 way = normalize(world - CAMERA_POSITION_WORLD);
		float window = smoothstep(.55, .8, way.y + (g.x + g.y) * .9);
		float glint = pow(clamp(noise(p * .9 + g * 6.0 + TIME * .6) * 1.25, 0.0, 1.0), 4.0);
		vec3 light = vec3(.38, .78, .86) * window * 1.3 + vec3(.05, .2, .23) + vec3(.6, .9, .9) * glint * .7;
		ALBEDO = vec3(0.0);
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
		EMISSION = mix(light, vec3(.7, .9, .95), white * .7) * mix(1.0, .05, dusk);
		NORMAL = normalize((VIEW_MATRIX * vec4(-n, 0.0)).xyz);
	}
	METALLIC = 0.0;
}
