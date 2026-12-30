#[raygen]
#version 460
#extension GL_EXT_ray_tracing : require
#extension GL_EXT_buffer_reference : require
#extension GL_EXT_buffer_reference_uvec2 : require

// Hardware ray tracing for the main view, driven by rays.gd. Per pixel: one ray into the hemisphere
// (sky light, shade and bounced light), one towards the sun, one mirrored where the surface is glossy.
#include "rays_view.glslinc"
struct Hit { mat4x3 stand; float t; uint thing, face; };
layout(location = 0) rayPayloadEXT Hit hit;
layout(buffer_reference, std430, buffer_reference_align = 4) readonly buffer Floats { float f[]; };
struct Thing {
	uvec2 data, spare; // address of the MultiMesh buffer, or of the corners of a mesh
	vec4 tone; // colour, w = 0 boxes, 1 mesh, 2 one plain box
};
layout(set = 0, binding = 1) uniform accelerationStructureEXT scene;
layout(set = 0, binding = 2, std430) restrict readonly buffer Things { Thing thing[]; };
layout(set = 0, binding = 3) uniform sampler2D sky_map;
layout(set = 0, binding = 4) uniform sampler2D ambient_map;
layout(set = 1, binding = 0) uniform sampler2D depth_map;
layout(set = 1, binding = 1) uniform sampler2D normal_map;
layout(set = 1, binding = 2) uniform sampler2D colour_map;
layout(set = 1, binding = 3, rgba16f) uniform restrict writeonly image2D light_out; // light arriving, w = sun visible
layout(set = 1, binding = 4, rgba16f) uniform restrict writeonly image2D mirror_out;
layout(set = 1, binding = 5, rgba32f) uniform restrict writeonly image2D guide_out; // normal, depth, roughness

uint seed;
float random() {
	seed = seed * 747796405u + 2891336453u;
	uint w = ((seed >> ((seed >> 28u) + 4u)) ^ seed) * 277803737u;
	return float((w >> 22u) ^ w) / 4294967296.0;
}
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(.1031, .1030, .0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
bool blocked(vec3 from, vec3 way, float far) {
	hit.t = 0.0;
	traceRayEXT(scene, gl_RayFlagsOpaqueEXT | gl_RayFlagsTerminateOnFirstHitEXT | gl_RayFlagsSkipClosestHitShaderEXT | gl_RayFlagsCullBackFacingTrianglesEXT, 1, 0, 0, 0, from, 0.0, way, far, 0);
	return hit.t >= 0.0;
}
// Column width, half opening and centre height by building style. Keep in step with facade.gdshader.
const vec4 STYLE[7] = {vec4(1.7, .465, .40, .54), vec4(3.0, .25, .29, .55), vec4(2.1, .275, .32, .53), vec4(4.0, 0.0, 0.0, .5), vec4(1.7, .465, .40, .54), vec4(3.4, .47, .25, .60), vec4(3.3, .23, .31, .53)};

// Radiance coming back along a ray that hit something. w = distance.
vec4 look(vec3 from, vec3 way, float far, uint mask) {
	traceRayEXT(scene, gl_RayFlagsOpaqueEXT | gl_RayFlagsCullBackFacingTrianglesEXT, mask, 0, 0, 0, from, 0.0, way, far, 0);
	if (hit.t < 0.0) return vec4(0.0, 0.0, 0.0, -1.0);
	float t = hit.t;
	mat4x3 stand = hit.stand;
	uint face = hit.face;
	Thing it = thing[hit.thing];
	vec3 p = from + way * t;
	// The picture itself knows best what is there, wherever it shows this very spot.
	vec4 c = world_to_clip * vec4(p, 1.0);
	if (c.w > .1) {
		vec2 uv = c.xy / c.w * .5 + .5;
		if (all(greaterThan(uv, vec2(.004))) && all(lessThan(uv, vec2(.996)))) {
			vec4 s = clip_to_world * vec4(uv * 2.0 - 1.0, textureLod(depth_map, uv, 0.0).r, 1.0);
			if (distance(s.xyz / s.w, p) < .12 + .012 * c.w) return vec4(min(textureLod(colour_map, uv, 0.0).rgb, vec3(12.0)), t);
		}
	}
	vec3 n, tone = it.tone.rgb, glow = vec3(0.0);
	if (it.tone.w > 1.5) {
		uint k = face / 2u;
		n = stand[k / 2u] * ((k & 1u) == 1u ? 1.0 : -1.0);
	} else if (it.tone.w > .5) {
		Floats v = Floats(it.data);
		uvec3 i = uvec3(0u, 3u, 6u) + face * 9u;
		vec3 a = vec3(v.f[i.x], v.f[i.x + 1u], v.f[i.x + 2u]);
		n = mat3(stand) * cross(vec3(v.f[i.y], v.f[i.y + 1u], v.f[i.y + 2u]) - a, vec3(v.f[i.z], v.f[i.z + 1u], v.f[i.z + 2u]) - a);
	} else {
		Floats b = Floats(it.data);
		uint o = face / 12u * 20u, k = (face % 12u) / 2u, x = k / 2u;
		vec3 ax[3];
		for (uint i = 0u; i < 3u; i++) ax[i] = mat3(stand) * vec3(b.f[o + i], b.f[o + 4u + i], b.f[o + 8u + i]);
		vec3 size = vec3(length(ax[0]), length(ax[1]), length(ax[2]));
		n = ax[x] * ((k & 1u) == 1u ? 1.0 : -1.0);
		tone = vec3(b.f[o + 12u], b.f[o + 13u], b.f[o + 14u]);
		vec4 extra = vec4(b.f[o + 16u], b.f[o + 17u], b.f[o + 18u], b.f[o + 19u]);
		if (it.tone.x > .5) { // the upper storeys: wall and windows
			int style = int(mod(extra.w, 8.0) + .1);
			tone *= surface[clamp(int(extra.w / 8.0), 0, 21)].rgb;
			if (x != 1u && style != 3) {
				vec3 here = p - stand * vec4(b.f[o + 3u], b.f[o + 7u], b.f[o + 11u], 1.0);
				vec3 at = vec3(dot(here, ax[0]) / size.x, dot(here, ax[1]) / size.y, dot(here, ax[2]) / size.z);
				float width = x == 0u ? size.z : size.x, across = x == 0u ? at.z : at.x;
				vec4 S = STYLE[style];
				vec2 uv = vec2((across / width + .5) * max(2.0, round(width / S.x)), (extra.y + at.y - 4.5) / 3.3);
				vec2 in_bay = abs(fract(uv) - vec2(.5, S.w));
				if (in_bay.x < S.y && in_bay.y < S.z) {
					tone = vec3(.05, .07, .09);
					float lit = step(.62 - .27 * air.y, hash(floor(uv) + floor(extra.xz * 1.37)));
					glow = vec3(1.0, .74, .42) * lit * air.y * .8 + .12 * textureLod(sky_map, globe(reflect(way, normalize(n))), 0.0).rgb * air.x;
				}
			} else if (x == 1u) tone = vec3(.3);
		} else {
			if (extra.w > .5 && extra.w < 98.0) tone *= surface[clamp(int(extra.w) - 1, 0, 21)].rgb;
			glow = tone * (extra.x + (it.tone.y > .5 ? .25 * air.y - extra.x : 0.0)); // signs keep other numbers there
		}
	}
	n = dot(n, n) > 1e-12 ? normalize(n) : -way; // a decal has no thickness, so no normal of its own
	if (dot(n, way) > 0.0) n = -n;
	float facing = dot(n, sun_dir.xyz);
	vec3 light = textureLod(ambient_map, globe(n), 0.0).rgb * air.x * .7;
	p += n * (.01 + t * .0005);
	if (facing > 0.0 && !blocked(p, sun_dir.xyz, 500.0)) light += sun_light.rgb * facing;
	for (int i = 0; i < int(sun_light.w); i++) {
		vec3 to = lamp[i * 2].xyz - p;
		float d = length(to), k = max(0.0, 1.0 - pow(d / lamp[i * 2].w, 4.0));
		light += .35 * lamp[i * 2 + 1].rgb * k * k * max(0.0, dot(n, to / d)) / max(d, .5);
	}
	return vec4(min(tone * light + glow, vec3(12.0)), t);
}

vec3 world_at(ivec2 p) {
	p = clamp(p, ivec2(0), ivec2(screen.xy) - 1);
	vec4 w = clip_to_world * vec4((vec2(p) + .5) * screen.zw * 2.0 - 1.0, texelFetch(depth_map, p, 0).r, 1.0);
	return w.xyz / w.w;
}

void main() {
	ivec2 at = ivec2(gl_LaunchIDEXT.xy);
	float raw = texelFetch(depth_map, at, 0).r;
	vec4 light = vec4(0.0), mirror = vec4(0.0);
	if (raw <= 0.0) {
		imageStore(guide_out, at, vec4(0.0, 0.0, 1e6, 1.0));
		imageStore(light_out, at, light);
		imageStore(mirror_out, at, mirror);
		return;
	}
	vec3 p = world_at(at);
	float z = -(world_to_view * vec4(p, 1.0)).z;
	vec4 nr = texelFetch(normal_map, at, 0);
	vec3 vn = normalize(nr.xyz * 2.0 - 1.0);
	float rough = nr.w > .5 ? 1.0 - nr.w : nr.w;
	rough /= 127.0 / 255.0;
	vec3 n = transpose(mat3(world_to_view)) * vn;
	imageStore(guide_out, at, vec4(fold(vn), z, rough));
	if (z < air.w) {
		seed = uint(at.x) * 1973u + uint(at.y) * 9277u + uint(eye.w) * 26699u;
		// the flat face under the bumps, so that no ray starts out into the wall
		vec3 l = p - world_at(at - ivec2(1, 0)), r = world_at(at + ivec2(1, 0)) - p;
		vec3 u = p - world_at(at - ivec2(0, 1)), d = world_at(at + ivec2(0, 1)) - p;
		vec3 flat_n = normalize(cross(dot(l, l) < dot(r, r) ? l : r, dot(u, u) < dot(d, d) ? u : d));
		vec3 out_way = normalize(eye.xyz - p);
		if (dot(flat_n, out_way) < 0.0) flat_n = -flat_n;
		vec3 from = p + flat_n * (.012 + z * .0012);

		float a = random() * 2.0 * PI, h = random();
		vec3 side = normalize(abs(n.y) < .9 ? cross(n, vec3(0.0, 1.0, 0.0)) : cross(n, vec3(1.0, 0.0, 0.0)));
		vec3 way = normalize((side * cos(a) + cross(n, side) * sin(a)) * sqrt(h) + n * sqrt(1.0 - h));
		float under = dot(way, flat_n);
		if (under < 0.0) way = way - 2.0 * under * flat_n;
		vec4 seen = look(from, way, 160.0, 1);
		light.rgb = seen.w < 0.0 ? min(textureLod(sky_map, globe(way), 0.0).rgb, vec3(2.5)) * air.x : seen.rgb; // the sun itself is counted elsewhere
		vec3 to_sun = normalize(sun_dir.xyz + (vec3(random(), random(), random()) - .5) * sun_dir.w);
		light.w = dot(n, sun_dir.xyz) > 0.0 && !blocked(from, to_sun, 600.0) ? 1.0 : 0.0;

		if (rough < .5) {
			float m = rough * rough, e = random();
			float c = sqrt((1.0 - e) / (1.0 + (m * m - 1.0) * e)), s = sqrt(max(0.0, 1.0 - c * c));
			a = random() * 2.0 * PI;
			vec3 half_way = normalize((side * cos(a) + cross(n, side) * sin(a)) * s + n * c);
			way = reflect(-out_way, half_way);
			if (dot(way, flat_n) < .005) way = normalize(way + flat_n * (.01 - dot(way, flat_n)));
			seen = look(from, way, 320.0, 255);
			// kept as a share of the sky it hides: the engine's own highlight already holds the gloss
			if (seen.w >= 0.0) mirror = vec4(min(seen.rgb / max(textureLod(sky_map, globe(way), 0.0).rgb * air.x, vec3(.02)), vec3(24.0)), 1.0);
		}
	}
	// one bad number would spread over the whole neighbourhood when smoothed
	if (broken(light)) light = vec4(0.0);
	if (broken(mirror)) mirror = vec4(0.0);
	imageStore(light_out, at, light);
	imageStore(mirror_out, at, mirror);
}

#[miss]
#version 460
#extension GL_EXT_ray_tracing : require
struct Hit { mat4x3 stand; float t; uint thing, face; };
layout(location = 0) rayPayloadInEXT Hit hit;
void main() { hit.t = -1.0; }

#[closest_hit]
#version 460
#extension GL_EXT_ray_tracing : require
struct Hit { mat4x3 stand; float t; uint thing, face; };
layout(location = 0) rayPayloadInEXT Hit hit;
void main() {
	hit.stand = gl_ObjectToWorldEXT;
	hit.t = gl_HitTEXT;
	hit.thing = gl_InstanceCustomIndexEXT;
	hit.face = gl_PrimitiveID;
}
