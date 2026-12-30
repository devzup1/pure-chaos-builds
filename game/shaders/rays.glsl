#[versions]

corners = "#define CORNERS";
gather = "#define GATHER";
smooth = "#define SMOOTH";
blend = "#define BLEND";

#[compute]
#version 460

#VERSION_DEFINES

// What happens around the rays in rays_trace.glsl: boxes become triangles before them. After them the
// result is averaged over time, smoothed along surfaces and exchanged for the engine's flat sky light.

#ifdef CORNERS
// Turns a MultiMesh buffer of unit boxes into twelve triangles each, ready for the ray scene.
// Two triangles a side; the corners are numbered by their x, y and z bits.
const uint SIDES[36] = {0, 2, 6, 0, 6, 4, 1, 5, 7, 1, 7, 3, 0, 4, 5, 0, 5, 1, 2, 3, 7, 2, 7, 6, 0, 1, 3, 0, 3, 2, 4, 6, 7, 4, 7, 5};
layout(local_size_x = 64) in;
layout(set = 0, binding = 0, std430) restrict readonly buffer Boxes { float box[]; };
layout(set = 0, binding = 1, std430) restrict writeonly buffer Corners { uint corner[]; };
layout(push_constant, std430) uniform Push { uint count, stride, a, b; };
void main() {
	uint i = gl_GlobalInvocationID.x;
	if (i >= count) return;
	uint o = i * stride;
	vec4 r0 = vec4(box[o], box[o + 1], box[o + 2], box[o + 3]);
	vec4 r1 = vec4(box[o + 4], box[o + 5], box[o + 6], box[o + 7]);
	vec4 r2 = vec4(box[o + 8], box[o + 9], box[o + 10], box[o + 11]);
	bool gone = dot(r0.xyz, r0.xyz) + dot(r1.xyz, r1.xyz) + dot(r2.xyz, r2.xyz) < 1e-6;
	for (uint k = 0u; k < 36u; k++) {
		uint c = SIDES[k];
		vec4 p = vec4(vec3(c & 1u, (c >> 1) & 1u, c >> 2) - .5, 1.0);
		uint at = (i * 36u + k) * 3u;
		// a corner that is not a number takes the triangle out of the scene
		corner[at] = gone ? 0x7fc00000u : floatBitsToUint(dot(r0, p));
		corner[at + 1u] = floatBitsToUint(dot(r1, p));
		corner[at + 2u] = floatBitsToUint(dot(r2, p));
	}
}
#else

layout(local_size_x = 8, local_size_y = 8) in;
#include "rays_view.glslinc"
#endif

#ifdef GATHER
layout(set = 1, binding = 0) uniform sampler2D light_in;
layout(set = 1, binding = 1) uniform sampler2D mirror_in;
layout(set = 1, binding = 2) uniform sampler2D guide_in;
layout(set = 1, binding = 3) uniform sampler2D motion_map;
layout(set = 1, binding = 4) uniform sampler2D old_light;
layout(set = 1, binding = 5) uniform sampler2D old_mirror;
layout(set = 1, binding = 6) uniform sampler2D old_guide;
layout(set = 1, binding = 7, rgba16f) uniform restrict writeonly image2D light_out; // w = frames gathered
layout(set = 1, binding = 8, rgba16f) uniform restrict writeonly image2D mirror_out;
layout(set = 1, binding = 9, r16f) uniform restrict writeonly image2D sun_out;
void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(at, ivec2(screen.xy)))) return;
	vec4 light = texelFetch(light_in, at, 0), mirror = texelFetch(mirror_in, at, 0), g = texelFetch(guide_in, at, 0);
	float sun = light.w, frames = 1.0;
	if (g.z < air.w) {
		vec2 uv = (vec2(at) + .5) * screen.zw, v = texelFetch(motion_map, at, 0).xy;
		vec4 w = clip_to_world * vec4(uv * 2.0 - 1.0, 0.0, 1.0);
		vec3 p = (transpose(mat3(world_to_view)) * view_point(uv, g.z)) + eye.xyz;
		vec4 c = old_world_to_clip * vec4(p, 1.0);
		vec2 was = abs(v.x) < .9 && abs(v.y) < .9 ? uv + v : c.xy / c.w * .5 + .5;
		vec3 n = unfold(g.xy);
		// four neighbours, each only if it lay on this same surface
		vec2 q = was * screen.xy - .5, f = fract(q);
		ivec2 o = ivec2(floor(q));
		vec4 sum = vec4(0.0), sheen = vec4(0.0);
		float total = 0.0;
		for (int i = 0; i < 4; i++) {
			ivec2 s = o + ivec2(i & 1, i >> 1);
			if (any(lessThan(s, ivec2(0))) || any(greaterThanEqual(s, ivec2(screen.xy)))) continue;
			vec4 b = texelFetch(old_guide, s, 0), past = texelFetch(old_light, s, 0), shine = texelFetch(old_mirror, s, 0);
			if (broken(past) || broken(shine)) continue; // it would stay for good
			if (abs(b.z - c.w) > .05 * c.w + .08 || dot(unfold(b.xy), n) < .8) continue;
			float k = ((i & 1) == 1 ? f.x : 1.0 - f.x) * ((i >> 1) == 1 ? f.y : 1.0 - f.y) + 1e-4;
			sum += past * k;
			sheen += shine * k;
			total += k;
		}
		if (total > .01) {
			sum /= total;
			sheen /= total;
			frames = min(sum.w + 1.0, 28.0);
			light.rgb = mix(sum.rgb, light.rgb, 1.0 / frames);
			// reflections slide over a surface: hold their history to what is around right now
			vec4 low = mirror, high = mirror;
			for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
				vec4 m = texelFetch(mirror_in, clamp(at + ivec2(x, y), ivec2(0), ivec2(screen.xy) - 1), 0);
				low = min(low, m);
				high = max(high, m);
			}
			mirror = mix(clamp(sheen, low, high), mirror, 1.0 / min(frames, 12.0));
		}
	}
	imageStore(light_out, at, vec4(light.rgb, frames));
	imageStore(mirror_out, at, mirror);
	imageStore(sun_out, at, vec4(sun));
}
#endif

#ifdef SMOOTH
layout(set = 1, binding = 0) uniform sampler2D light_in;
layout(set = 1, binding = 1) uniform sampler2D mirror_in;
layout(set = 1, binding = 2) uniform sampler2D guide_in;
layout(set = 1, binding = 3, rgba16f) uniform restrict writeonly image2D light_out;
layout(set = 1, binding = 4, rgba16f) uniform restrict writeonly image2D mirror_out;
layout(push_constant, std430) uniform Push { int stride, a, b, c; };
void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(at, ivec2(screen.xy)))) return;
	vec4 light = texelFetch(light_in, at, 0), mirror = texelFetch(mirror_in, at, 0), g = texelFetch(guide_in, at, 0);
	if (g.z < air.w) {
		vec3 n = unfold(g.xy), p = view_point((vec2(at) + .5) * screen.zw, g.z);
		float here = luma(light.rgb), soft = (light.w < 6.0 ? 2.5 : .9) * (here + .02);
		float sheen_reach = smoothstep(.02, .4, g.w) * 10.0; // a clear mirror stays clear
		vec3 sum = light.rgb;
		vec4 sheen = mirror;
		float total = 1.0, sheen_total = 1.0;
		for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
			if (x == 0 && y == 0) continue;
			ivec2 s = at + ivec2(x, y) * stride;
			if (any(lessThan(s, ivec2(0))) || any(greaterThanEqual(s, ivec2(screen.xy)))) continue;
			vec4 b = texelFetch(guide_in, s, 0);
			vec3 off = view_point((vec2(s) + .5) * screen.zw, b.z) - p;
			float k = (x == 0 || y == 0 ? .5 : .25) * pow(max(0.0, dot(n, unfold(b.xy))), 24.0) * exp(-abs(dot(n, off)) / (.01 * g.z + .02));
			vec3 l = texelFetch(light_in, s, 0).rgb;
			float w = k * exp(-abs(luma(l) - here) / soft);
			sum += l * w;
			total += w;
			w = k * step(float(stride), sheen_reach) * exp(-abs(b.w - g.w) * 12.0);
			sheen += texelFetch(mirror_in, s, 0) * w;
			sheen_total += w;
		}
		light.rgb = sum / total;
		mirror = sheen / sheen_total;
	}
	imageStore(light_out, at, light);
	imageStore(mirror_out, at, mirror);
}
#endif

#ifdef BLEND
layout(set = 0, binding = 4) uniform sampler2D ambient_map;
layout(set = 1, binding = 0) uniform sampler2D light_in;
layout(set = 1, binding = 1) uniform sampler2D mirror_in;
layout(set = 1, binding = 2) uniform sampler2D guide_in;
layout(set = 1, binding = 3) uniform sampler2D sun_in;
layout(set = 1, binding = 4, rgba16f) uniform restrict image2D colour;
layout(set = 1, binding = 5, rgba16f) uniform restrict image2D specular;
void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(at, ivec2(screen.xy)))) return;
	vec4 g = texelFetch(guide_in, at, 0);
	if (g.z >= air.w) return;
	float amount = 1.0 - smoothstep(air.z, air.w, g.z);
	vec3 n = transpose(mat3(world_to_view)) * unfold(g.xy);
	vec3 flat_light = max(textureLod(ambient_map, globe(n), 0.0).rgb * air.x, vec3(.001));
	vec3 sun = sun_light.rgb * max(0.0, dot(n, sun_dir.xyz)) * texelFetch(sun_in, at, 0).r;
	vec4 c = imageLoad(colour, at), s = imageLoad(specular, at);
	// The share of this colour that came from the engine's unblocked sky. Lamps and glow are not touched.
	vec3 share = min(c.rgb * flat_light / (flat_light + sun), flat_light * .9);
	// A little flat light stays, for all the bounces after the first.
	vec3 ratio = min(texelFetch(light_in, at, 0).rgb / flat_light, vec3(4.0));
	ratio = mix(ratio, vec3(luma(ratio)), .7); // one bounce from brick would paint a whole room red, where many would even it out
	// More of it where little arrives, or rooms turn into caves.
	ratio = mix(ratio, vec3(1.0), mix(.38, .16, smoothstep(.1, .6, luma(ratio))));
	c.rgb += share * (ratio - 1.0) * amount;
	vec4 m = texelFetch(mirror_in, at, 0);
	float gloss = 1.0 - smoothstep(.4, .5, g.w);
	vec3 shine = mix(vec3(min(1.0, luma(ratio))), 1.0 - m.a + m.rgb, gloss);
	s.rgb *= mix(vec3(1.0), shine, amount);
	imageStore(colour, at, c);
	imageStore(specular, at, s);
}
#endif
