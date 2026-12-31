// Shared by every city material: noise, lighting state, and world-space texturing from the surface arrays.
uniform float dusk = 0.0;
#include "res://world_lacquer.gdshaderinc"
uniform vec4 chaos = vec4(0.0);
uniform sampler2DArray skin : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray relief : filter_linear_mipmap_anisotropic, repeat_enable;
// metres covered by one repeat of each surface, in the order they were packed
const float SPAN[22] = {5.0,6.0,3.6,3.2,4.0,2.6,1.7,2.4,1.6,4.0,3.4,3.6,2.4,2.2,1.9,2.4,2.4,1.5,4.0,1.6,2.2,2.6};
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(.1031, .1030, .0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float noise(vec2 p) {
	vec2 i = floor(p), u = fract(p);
	u = u * u * (3.0 - 2.0 * u);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + 1.0), u.x), u.y);
}
// antialiased band: 1 inside |d| < w
float band(float d, float w, float px) { return clamp((w - abs(d)) / max(px, 1e-4) + .5, 0.0, 1.0); }
// The first city after Doom's bomb: soot, ash drifts and broken masonry on every street, square and lawn.
global uniform float ashes;
void ruin(vec3 p, inout vec3 bent, inout vec3 col, inout float rough) {
	if (ashes <= 0.0 || max(abs(p.x), abs(p.z)) > 316.0) return;
	float heap = noise(p.xz * .13) * .6 + noise(p.xz * .61 + 3.0) * .4, grit = noise(p.xz * 2.1), fine = noise(p.xz * 7.3);
	float cover = ashes * smoothstep(.18, .46, heap + .22 * grit);
	vec3 soot = mix(vec3(.016, .016, .015), vec3(.095, .088, .078), smoothstep(.3, .75, heap * .5 + grit * .3 + fine * .3));
	soot = mix(soot, vec3(.17, .16, .145) * (.6 + .5 * fine), smoothstep(.66, .7, grit) * step(.45, fine)); // chips of stone
	col = mix(col * mix(1.0, .2, ashes), soot, cover);
	rough = mix(rough, .95, ashes);
	bent = normalize(bent + vec3(grit - noise(p.xz * 2.1 + vec2(.25, 0.0)), 0.0, grit - noise(p.xz * 2.1 + vec2(0.0, .25))) * 1.6 * cover);
}
// Weather. Upward faces under the open sky darken and shine once it rains.
global uniform float wet;
global uniform sampler2D roofs : filter_nearest, repeat_disable; // height of the highest roof, a metre to the pixel
global uniform vec4 roofs_area;
float under_sky(vec3 p) { return step(textureLod(roofs, (p.xz - roofs_area.xy) * roofs_area.zw, 0.0).r - .6, p.y); }
void soak(vec3 p, vec3 n, inout vec3 bent, inout vec3 col, inout float rough) {
	if (wet <= 0.0) return;
	float open = wet * under_sky(p + n * .3), flat_ = open * smoothstep(.55, .9, n.y);
	col *= 1.0 - .2 * open - .2 * flat_;
	rough = mix(rough, .3, .75 * flat_);
	float pond = flat_ * smoothstep(.50, .56, noise(p.xz * .37) * .75 + noise(p.xz * 1.7) * .25);
	col *= 1.0 - .3 * pond;
	rough = mix(rough, .06, pond);
	bent = normalize(mix(bent, n, pond));
}
vec3 warp_city(vec3 v) {
	if (quiver.w > .001) {
		float a=quiver.w * (1.-smoothstep(4.,64.,distance(v.xz,quiver.xz))) * smoothstep(0.,12.,v.y);
		v.xz+=a*vec2(.115*sin(TIME*21.+v.y*.043),.075*cos(TIME*28.));
	}
	if (chaos.w > .001) {
		vec3 d = v - chaos.xyz;
		float k = (1.0 - smoothstep(24.0, 124.0, length(d.xz))) * chaos.w * smoothstep(1.0, 62.0, v.y);
		v.xz += k * vec2(7.0 * sin(TIME * 2.3 + d.y * .045), 5.0 * cos(TIME * 1.63 + d.y * .073));
	}
	return v;
}
// Planar mapping along the face the normal points out of. Returns colour + roughness, writes a world normal.
vec4 paint_from(vec3 lens, vec3 p, vec3 n, float layer, float zoom, out vec3 bent) {
	vec3 a = abs(n), T, B;
	vec2 uv;
	if (a.y > .6) { uv = p.xz; T = vec3(1.0, 0.0, 0.0); B = vec3(0.0, 0.0, -1.0); }
	else if (a.x > a.z) { float s = sign(n.x); uv = vec2(-s * p.z, -p.y); T = vec3(0.0, 0.0, -s); B = vec3(0.0, 1.0, 0.0); }
	else { float s = sign(n.z); uv = vec2(s * p.x, -p.y); T = vec3(s, 0.0, 0.0); B = vec3(0.0, 1.0, 0.0); }
	uv *= zoom / SPAN[int(layer)];
	vec2 fwidth_uv = fwidth(uv) * .7;
	vec4 c = texture(skin, vec3(uv, layer));
	vec4 r = texture(relief, vec3(uv, layer));
	vec2 b = r.ag * 2.0 - 1.0;
	c.rgb *= mix(1.0, r.r, .85); // baked occlusion: mortar, joints, the gaps between stones
	// up close the same surface again at a finer scale, so it never turns to mush
	float near = 1.0 - smoothstep(3.0, 13.0, distance(lens, p));
	if (near > 0.0) {
		vec4 f = textureLod(relief, vec3(uv * 5.3, layer), log2(max(length(fwidth_uv) * 5.3 * 512.0, 1.0)));
		b += (f.ag * 2.0 - 1.0) * .7 * near;
		c.rgb *= 1.0 + (f.r - .82) * .7 * near;
		c.a = clamp(c.a + (.82 - f.r) * .4 * near, 0.0, 1.0);
	}
	bent = normalize(n + (T * b.x + B * b.y) * .9);
	return c;
}
#define paint(p, n, layer, zoom, bent) paint_from(CAMERA_POSITION_WORLD, p, n, layer, zoom, bent)
// Even light from the panels overhead, so rooms need no real lamps. level: 0 outdoors, .5 dim, 1 bright.
vec3 indoor(vec3 n, float level) { return vec3(1.0, .93, .83) * level * (.40 + .16 * n.y); }
// Suspended ceiling with light panels, used for the underside of every slab.
vec3 ceiling_look(vec2 p, float px, out vec3 glow) {
	vec2 q = fract(p / 1.2), id = floor(p / 1.2);
	float line = 1.0 - band(q.x - .5, .485, px) * band(q.y - .5, .485, px);
	float lamp = step(.5, mod(id.x, 3.0) == 1.0 && mod(id.y, 3.0) == 1.0 ? 1.0 : 0.0) * band(q.x - .5, .46, px) * band(q.y - .5, .46, px);
	glow = vec3(1.0, .93, .82) * lamp * 1.9;
	return vec3(.62, .61, .58) * (1.0 - .35 * line * clamp(1.0 - px * 3.0, 0.0, 1.0));
}
// Rounded edges for the shared cube (city.gd, _rounded_cube): 2.5 % of the box's length, less on thin things. The mesh says
// in CUSTOM0 which edges a corner touches, and its normals run round the edge between two faces.
vec3 round_edge(vec3 v, vec3 corner, mat4 m, float most) {
	vec3 size = vec3(length(m[0].xyz), length(m[1].xyz), length(m[2].xyz));
	float w = min(min(.025 * max(size.x, max(size.y, size.z)), .2 * min(size.x, min(size.y, size.z))), most);
	vec3 k = corner * w / max(size, vec3(1e-4));
	return v - m[0].xyz * k.x - m[1].xyz * k.y - m[2].xyz * k.z;
}
// 1 in the middle of a rounded edge, 0 on the flat. raw: the normal before it is brought to length one.
float on_edge(vec3 raw) { return 1.0 - smoothstep(.8, .985, length(raw)); }
// Edges are worn a little smoother and paler, so they catch the light.
void wear_edge(float edge, inout vec3 col, inout float rough) {
	col = mix(col, col * 1.45 + .025, edge * .7);
	rough = mix(rough, min(rough, .42), edge);
}
