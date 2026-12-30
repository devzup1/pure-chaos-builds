// The bay, from above and from below. A finely divided patch bends where something has just gone in.
shader_type spatial;
render_mode world_vertex_coords, cull_disabled, depth_draw_always;
#include "res://shaders/city.gdshaderinc"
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
vec2 slope(vec2 p, vec2 direction, float scale, float speed, float footprint) {
	vec2 across = vec2(-direction.y, direction.x);
	vec2 q = vec2(dot(p, direction), dot(p, across) * .46) * scale;
	q.x -= TIME * speed;
	vec2 i = floor(q), u = fract(q);
	vec2 t = u * u * (3.0 - 2.0 * u);
	float a = hash(i), b = hash(i + vec2(1, 0)), c = hash(i + vec2(0, 1)), d = hash(i + 1.0);
	vec2 grad = vec2(mix(b - a, d - c, t.y), mix(c - a, d - b, t.x)) * (6.0 * u * (1.0 - u));
	float visible = 1.0 - smoothstep(.23, .85, footprint * scale);
	return (direction * grad.x + across * grad.y * .46) * visible;
}

float shore_distance(vec2 p) {
	vec2 home = abs(p - islands[0].xy) - islands[0].zw;
	vec2 isle = abs(p - islands[1].xy) - islands[1].zw;
	vec2 foot = vec2(min(abs(p.x - towers.x), abs(p.x - towers.y)), abs(p.y)) - vec2(6.5, 18.5);
	return min(min(length(max(home, vec2(0.0))), length(max(isle, vec2(0.0)))), length(max(foot, vec2(0.0))));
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
	vec2 swell = slope(p, vec2(.8, .6), .16, .42, footprint) * .15;
	swell += slope(p, vec2(.28, .96), .38, .62, footprint) * .15;
	vec2 chop = p + swell * .38;
	vec2 g = swell + slope(chop, vec2(.96, -.28), .87, .85, footprint) * .145;
	g += slope(chop, vec2(.6, .8), 2.15, 1.26, footprint) * .125;
	g += slope(chop, vec2(-.8, .6), 5.8, 1.8, footprint) * .095;
	g *= .72 + .66 * wind + .3 * rain;
	if (rain > 0.0) { // pocked by drops
		g += slope(p, vec2(.6, -.8), 8.0, 9.0, footprint) * .15 * rain;
	}
	float white = 0.0;
	if (bends > .5) {
		float a, b, y = press(p, white);
		g += vec2(press(p + vec2(.18, 0.0), a) - y, press(p + vec2(0.0, .18), b) - y) / .18 * .8;
	}
	if (wakes) {
		for (int i = 0; i < 13; i++) { // a line of foam under the spray, widening as it ages
			vec4 u = wake[i], v = wake[i + 1];
			if (u.z > 4.0 || u.w + v.w <= 0.0) continue;
			vec2 s = v.xy - u.xy;
			float t = dot(p - u.xy, s) / max(dot(s, s), .01);
			if (t < -.02 || t > 1.02) continue; // beside the line, never ahead of its end
			float age = mix(u.z, v.z, t);
			float off = distance(p, u.xy + s * t), wide = .55 + age * .75;
			float k = .8 * mix(u.w, v.w, t) * smoothstep(.08, .7, age) * exp(-age * .9) * (.45 + noise(p * 1.9 + TIME * .4));
			white = max(white, k * exp(-pow(off / wide, 2.0)));
		}
	}
	vec3 n = normalize(vec3(-g.x, 1.0, -g.y));
	// foam breaks up into lace and threads before it thins out
	float shore = shore_distance(p);
	float wash = noise(p * .72 + TIME * .25);
	float edge = 1.0 - smoothstep(.06, .9, shore + .65 * (wash - .5));
	white = max(white, edge * (.19 + .65 * wash));
	float lace = noise(p * 1.4 + TIME * .5) * .45 + noise(p * 4.7 - TIME * .7) * .33 + noise(p * 13.0 + TIME) * .22;
	lace = mix(lace, .5, smoothstep(.05, .42, footprint));
	white = clamp(white, 0.0, 1.0);
	white = white > .01 ? .9 * smoothstep(0.0, .3, white) * smoothstep(.98 - .72 * white, 1.3 - .72 * white, lace + .3) : 0.0;
	if (FRONT_FACING) {
		// Turquoise around the quays, dark blue over the deep channel.
		float depth = depth_below(SCREEN_UV, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
		float shallows = 1.0 - smoothstep(0.0, 28.0, shore + (wind - .5) * 12.0);
		vec3 body = mix(vec3(.004, .027, .043), vec3(.013, .075, .079), shallows);
		body *= .78 + .4 * wind + .3 * dot(g, vec2(.8, .6));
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
		float shine = (.055 + .22 * pow(1.0 - facing, 3.0)) * reflectivity * (1.0 - white);
		// The planar view already contains the sky. Limit the second sky
		// reflection from the environment at grazing angles.
		RADIANCE = vec4(vec3(0.0), reflectivity * (1.0 - white) * (.22 + .56 * pow(1.0 - facing, 2.0)));
		EMISSION = min(textureLod(mirror, at, 0.0).rgb, vec3(3.0)) * shine;
		// Submerged pilings and walls are visible through the water. Fall back
		// to the original sample if a ripple would pull in a foreground object.
		if (depth >= 0.0 && depth < 7.0 && eye < 85.0) {
			vec2 bent = SCREEN_UV + NORMAL.xy * .016 * smoothstep(.0, .8, depth);
			float distorted = depth_below(bent, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
			if (distorted < 0.0 || distorted > 7.0 || any(lessThan(bent, vec2(0.0))) || any(greaterThan(bent, vec2(1.0)))) {
				bent = SCREEN_UV;
				distorted = depth;
			}
			vec3 through = textureLod(background, bent, 0.0).rgb;
			float clear = (1.0 - smoothstep(.4, 7.0, max(depth, distorted))) * (1.0 - smoothstep(55.0, 85.0, eye));
			clear *= (1.0 - white) * smoothstep(.06, .32, facing);
			ALBEDO *= 1.0 - clear * .8;
			EMISSION += through * exp(-vec3(.93, .34, .25) * distorted) * clear;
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
