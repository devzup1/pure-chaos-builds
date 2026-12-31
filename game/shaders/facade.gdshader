// Upper storeys as single boxes. Windows sit in real-looking recesses, with a lit room traced behind each pane.
// INSTANCE_CUSTOM: rest centre (xyz), style + 8 * wall layer. Storeys are 3.3 m, counted from 4.5 m up,
// so a slice of a broken building still lines up with its neighbours. Keep STYLE in step with city.gd.
shader_type spatial;
render_mode world_vertex_coords;
uniform bool title_burn=false;
#include "res://shaders/city.gdshaderinc"
// column width, half opening (x, y) as a share of the bay, centre height
const vec4 STYLE[7] = {vec4(1.7, .465, .40, .54), vec4(3.0, .25, .29, .55), vec4(2.1, .275, .32, .53), vec4(4.0, 0.0, 0.0, .5), vec4(1.7, .465, .40, .54), vec4(3.4, .47, .25, .60), vec4(3.3, .23, .31, .53)};
// "rest" is shared by every slice of a tower. Only lighting and world
// effects use its moving position. Removed slots have a zero-size basis.
varying vec3 rest;
varying vec3 local;
varying vec3 nrm;
varying vec3 position_now;
varying flat vec3 lens;
varying flat vec4 prm;
varying flat vec3 anchor;
varying flat vec3 tint;
instance uniform float outage = 0.;
varying flat float supply;
void vertex() {
	supply = step(.001,COLOR.a) * (1.-outage);
	vec3 size = max(vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz)), vec3(.0001));
	mat3 undo = transpose(mat3(MODEL_MATRIX[0].xyz / size.x, MODEL_MATRIX[1].xyz / size.y, MODEL_MATRIX[2].xyz / size.z));
	VERTEX = round_edge(VERTEX, CUSTOM0.xyz, MODEL_MATRIX, .22);
	anchor = INSTANCE_CUSTOM.xyz;
	local = undo * (VERTEX - MODEL_MATRIX[3].xyz);
	rest = anchor + local;
	lens = anchor + undo * (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
	nrm = undo * NORMAL;
	prm = vec4(size, INSTANCE_CUSTOM.w);
	tint = COLOR.rgb;
	position_now = VERTEX;
	VERTEX = warp_city(VERTEX);
}
vec3 room_behind(vec2 p, vec3 rd, float half_w, vec2 id, float px, out float lamp) {
	const float DEEP = 5.0;
	float s1 = hash(id + 3.1), s2 = hash(id * 1.7 + 11.0), s3 = hash(id * 2.3 + 5.7);
	// keep the sign when a ray is dead level: a flipped sign put a white-hot band across the whole city at eye height
	rd.xy = mix(sign(rd.xy + 1e-9) * 1e-3, rd.xy, step(1e-3, abs(rd.xy)));
	float tx = (sign(rd.x) * half_w - p.x) / rd.x;
	float ty = ((rd.y > 0.0 ? 2.98 : .03) - p.y) / rd.y;
	float tz = DEEP / max(rd.z, 1e-3);
	float t = max(0.0, min(tx, min(ty, tz)));
	vec3 h = vec3(p, 0.0) + rd * t;
	vec3 wall = mix(vec3(.62, .57, .5), mix(vec3(.42, .5, .55), vec3(.66, .55, .42), s2), .6 * s1);
	vec3 c = wall;
	lamp = 0.0;
	if (ty <= tx && ty <= tz) {
		if (rd.y > 0.0) {
			c = vec3(.7);
			vec2 q = vec2(mod(h.x + 40.0, 1.9) - .95, mod(h.z, 2.2) - 1.1);
			lamp = band(q.x, .5, px * 4.0) * band(q.y, .2, px * 4.0);
		} else c = mix(vec3(.2, .13, .08), vec3(.2, .21, .23), step(.5, s3));
	} else if (tz <= tx) {
		float door = band(h.x - (s2 - .5) * half_w, .5, px * 5.0) * step(h.y, 2.1);
		float art = band(h.x + (s1 - .3) * half_w, .55, px * 5.0) * band(h.y - 1.65, .38, px * 5.0);
		c = mix(c, vec3(.2, .13, .09), door);
		c = mix(c, vec3(s3, .35, .5) * .6, art * (1.0 - door));
	} else c *= .82;
	// a dark layer of furniture halfway in
	vec3 f = vec3(p, 0.0) + rd * (DEEP * (.3 + .3 * s1) / max(rd.z, 1e-3));
	float item = floor(f.x / 1.25 + s2 * 9.0);
	float tall = .55 + .85 * hash(vec2(item, s1 * 91.0)) * step(.3, hash(vec2(item, s3 * 47.0)));
	if (abs(f.x) < half_w && f.y > 0.0 && f.y < tall && t > .4) c = mix(vec3(.12, .1, .09), vec3(.3, .22, .15), hash(vec2(item, s2 * 7.0)));
	return c * (.55 + .45 * exp(-h.z * .22));
}
void fragment() {
	vec3 n = normalize(nrm), bent = n, em = vec3(0.0);
	float style = mod(prm.w, 8.0), layer = floor(prm.w / 8.0);
	int si = int(style + .1);
	float rough, metal = 0.0;
	vec3 col;
	float eye = distance(lens, rest);
	vec3 ray = normalize(rest - lens);
	if (n.y > .6) {
		vec4 t = paint_from(lens, rest, n, si == 3 ? 20.0 : 18.0, 1.0, bent);
		col = t.rgb * 1.5 * (.8 + .4 * noise(rest.xz * .21)); rough = .95;
	} else if (n.y < -.6) {
		col = ceiling_look(rest.xz, length(fwidth(rest.xz)) / 1.2, em); rough = .9;
	} else if (si == 3) {
		vec4 t = paint_from(lens, rest, n, layer, 1.0, bent);
		col = t.rgb * tint; rough = t.a;
	} else {
		bool side = abs(n.x) > .71;
		float width = side ? prm.z : prm.x;
		vec3 right = side ? vec3(0.0, 0.0, -sign(n.x)) : vec3(sign(n.z), 0.0, 0.0);
		float across = dot(local, right);
		if (si == 4) {
			width = PI * prm.x;
			across = atan(local.x, local.z) * .5 * prm.x;
			right = normalize(vec3(n.z, 0.0, -n.x));
		}
		vec4 S = STYLE[si];
		float cols = max(2.0, round(width / S.x));
		vec2 m = vec2(width / cols, 3.3);
		vec2 uv = vec2((across / width + .5) * cols, (rest.y - 4.5) / 3.3);
		// the cylinder's seam jumps in angle: take derivatives from position instead
		vec2 px = si == 4 ? vec2(length(fwidth(rest.xz)) / m.x, fwidth(uv.y)) : fwidth(uv);
		px = clamp(px, vec2(1e-4), vec2(1.0));
		vec2 id = floor(uv), q = fract(uv);
		vec2 seed = id + floor(anchor.xz * 1.37) + (side ? 177.0 : 0.0) + (n.x + n.z > 0.0 ? 31.0 : 0.0);
		float s0 = hash(seed), s1 = hash(seed * 1.31 + 7.0);
		vec4 t = paint_from(lens, rest, n, layer, 1.0, bent);
		bool metalwork = si == 0 || si == 4;
		vec3 wall = metalwork ? tint * .9 : t.rgb * tint;
		col = wall; rough = t.a;
		// The roughness and relief samples also break up the finish of the
		// metal extrusions. Dust dulls their reflections in the recesses.
		if (metalwork) {
			float dust = smoothstep(.48, .92, t.a);
			rough = mix(.31, .48, dust);
			metal = mix(.91, .56, dust);
			bent = normalize(mix(n, bent, .08));
		}
		// stains under sills, darker near the base of each storey band
		if (!metalwork) col *= .88 + .2 * noise(vec2(across * .7, rest.y * .16)) - .06 * band(q.y - .03, .02, px.y);
		vec2 pm = (q - vec2(.5, S.w)) * m, hm = S.yz * m;
		// sills and lintels
		if (si == 1 || si == 2 || si == 6) {
			float w = band(pm.x, hm.x + .12, px.x * m.x);
			float ledge = w * max(band(pm.y + hm.y + .09, .09, px.y * m.y), band(pm.y - hm.y - .12, .12, px.y * m.y) * step(float(si), 1.5));
			col = mix(col, vec3(.6, .56, .48) * (si == 6 ? 1.2 : 1.0), ledge * .85);
			if (si == 2) col *= 1.0 - .3 * band(pm.x, hm.x, px.x * m.x) * (1.0 - band(pm.y, hm.y, px.y * m.y));
		}
		if (metalwork) { // spandrel glass between floors
			float sp = band(q.y - .07, .055, px.y);
			col = mix(col, tint * vec3(.25, .3, .36), sp); rough = mix(rough, .15, sp);
			metal = mix(metal, .12, sp);
		}
		float open = band(pm.x, hm.x, px.x * m.x) * band(pm.y, hm.y, px.y * m.y);
		if (open > .003) {
			vec3 rd = vec3(dot(ray, right), ray.y, max(-dot(ray, n), .06));
			float deep = metalwork ? .05 : (si == 5 ? .35 : .2);
			float near = 1.0 - smoothstep(60.0, 110.0, eye);
			vec2 g = pm + rd.xy / rd.z * deep * near;
			vec2 over = abs(g) - hm;
			vec3 pane; float pr = .06, pm_metal = 0.0; vec3 pem = vec3(0.0);
			if (max(over.x, over.y) > 0.0) { // looking at the reveal, not the glass
				pane = wall * (over.y > 0.0 ? (g.y > 0.0 ? .3 : .95) : .6); pr = .8;
			} else {
				float edge = min(hm.x - abs(g.x), hm.y - abs(g.y));
				float bar = 1.0 - band(edge - 50.0, 50.0 - .045, px.x * m.x);
				if (si == 1) bar = max(bar, band(g.y - .02, .03, px.y * m.y));
				if (si == 6) bar = max(bar, band(g.x, .035, px.x * m.x));
				if (si == 2) bar = max(bar, max(band(g.x, .022, px.x * m.x), band(g.y - hm.y * .35, .022, px.y * m.y)));
				if (si == 5) bar = max(bar, band(abs(g.x) - m.x * .25, .03, px.x * m.x));
				float shade_drop = s1 > .45 ? (s1 - .45) * 1.4 : 0.0;
				float blind = step(1.0 - shade_drop, (g.y + hm.y) / (2.0 * hm.y));
				float curtain = metalwork ? 0.0 : step(.62 + .3 * s0, abs(g.x) / hm.x) * step(.35, s0);
				float group = metalwork ? 3.0 : (si == 5 ? 2.0 : 1.0);
				float gx = mod(id.x, group);
				float lampv = 0.0;
				vec2 rid = vec2(floor(id.x / group), id.y) + seed - id;
				vec3 room = vec3(.3, .28, .25);
				if (near > .01) {
					vec2 rp = vec2(g.x + (gx + .5 - group * .5) * m.x, g.y + S.w * 3.3);
					vec3 seen = room_behind(rp, rd, group * m.x * .5, rid, px.x * m.x, lampv);
					room = mix(room, seen, near);
				}
				float on = step(.62 - .27 * dusk, hash(rid + 2.7));
				float glow = mix(.09 + .16 * on, .015 + .8 * on, dusk);
				vec3 warm = mix(vec3(1.0, .72, .42), vec3(.86, .93, 1.0), step(metalwork ? .3 : .86, hash(rid * 1.9)));
				pem = room * mix(vec3(.85, .93, 1.0), warm, max(on * .5, dusk)) * glow + lampv * on * warm * (.5 + dusk);
				vec3 cloth = mix(vec3(.62, .58, .5), vec3(.4, .36, .34), s0);
				pem = mix(pem, cloth * (.12 + on * dusk * .5) * mix(vec3(1.0), warm, dusk), max(blind, curtain) * .92);
				float f = pow(1.0 - clamp(rd.z, 0.0, 1.0), 3.0);
				pane = mix(metalwork ? tint * vec3(.36, .44, .5) : vec3(.13, .15, .17), vec3(.7), f * .8);
				// Thin reflective coating, variable from pane to pane.
				pm_metal = metalwork ? .84 : .65;
				pr += .035 * s1;
				pem *= 1.0 - f * .7;
				// each pane leans by a hair, which breaks up the reflection the way real glazing does
				bent = normalize(n + (right * (s0 - .5) + vec3(0.0, s1 - .5, 0.0)) * .035);
				vec3 frame = si == 1 || si == 6 ? vec3(.62, .6, .56) : tint * .35 + .03;
				pane = mix(pane, frame, bar); pr = mix(pr, .5, bar); pm_metal = mix(pm_metal, metalwork ? .82 : .0, bar); pem *= 1.0 - bar;
			}
			col = mix(col, pane, open); rough = mix(rough, pr, open); metal = mix(metal, pm_metal, open); em = pem * open;
			// from afar settle on the average instead of shimmering
		}
		float blur = smoothstep(.3, .75, max(px.x, px.y));
		if (blur > 0.0) {
			float share = 4.0 * S.y * S.z;
			col = mix(col, mix(wall, metalwork ? tint * .35 : vec3(.12, .14, .16), share), blur);
			rough = mix(rough, mix(.7, .25, share), blur); metal = mix(metal, share * .8, blur);
			em = mix(em, share * mix(vec3(.02, .022, .025), vec3(1.0, .76, .5) * .28, dusk), blur);
			bent = normalize(mix(bent, n, blur));
		}
		em *= supply;
		if (chaos.w > .01) em += vec3(1.4, .017, .082) * chaos.w * (1.0 - smoothstep(.5, 4.0, abs(distance(position_now, chaos.xyz) - mod(TIME * 28.0, 78.0))));
	}
	if (title_burn){
		// Burning floors form contiguous patches across the real window grid.
		vec2 uv_b=vec2(rest.x+rest.z,rest.y);
		vec2 bay=floor(uv_b/vec2(2.4,3.3));
		float fuel=noise(bay*vec2(.18,.36))+noise(uv_b*.09)*.28;
		float fire=smoothstep(.46,.86,fuel);
		float flare=.8+.13*sin(TIME*3.5+bay.x+bay.y)+.07*sin(TIME*6.1+rest.x+rest.y);
		float lit=max(em.r,max(em.g,em.b));
		vec3 warmth=mix(vec3(.88,.105,.012),vec3(1.,.36,.053),hash(bay));
		em=em*.23+warmth*fire*(.032+min(lit*5.,1.)*1.56)*flare;
		em+=vec3(.44,.066,.007)*pow(fire,3.)*col.r;
		col*=.61;
		em=mix(em,vec3(.136,.045,.037),smoothstep(210.,540.,eye)*.84);
	}
	if (!title_burn) {
		// Aerial perspective. Keep nearby masonry and lit windows crisp.
		// Environment depth fog then blends the silhouettes into the sky.
		float haze = smoothstep(95., 660., eye) * (1. - .7 * dusk);
		const vec3 luma = vec3(.2126, .7152, .0722);
		col = mix(col, vec3(dot(col, luma)), .34 * haze);
		em = mix(em, vec3(dot(em, luma)), .22 * haze);
	}
	gild(position_now,nrm,col,em,rough,metal,true,rest);
	wear_edge(on_edge(nrm), col, rough);
	ALBEDO = col;
	METALLIC = metal;
	ROUGHNESS = rough;
	EMISSION = em;
	// Rotate the rest-space glass/brick normal back to the falling wall.
	vec3 moving_normal = mat3(MODEL_MATRIX) * (bent / prm.xyz);
	NORMAL = normalize((VIEW_MATRIX * vec4(moving_normal, 0.0)).xyz);
}
