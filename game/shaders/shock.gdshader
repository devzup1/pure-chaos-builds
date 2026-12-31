// Bent light across the whole picture: shock fronts racing outward from a point, and the pull of the fastest flight.
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform vec4 fronts[3];          // centre on screen, radius in screen heights, force
uniform vec2 ahead = vec2(.5);   // the point she flies towards
uniform vec3 tint = vec3(1.0, .16, .26);
uniform float rush = 0.0;
uniform float crest = 0.0;
uniform float smear = 0.0;
uniform vec4 limbs[11];
uniform float thick[11];
uniform vec2 source = vec2(.5);
uniform float aspect = 1.78;
float hash(float n) { return fract(sin(n * 91.7) * 4373.1); }
float grain(float x) { float i = floor(x), f = fract(x); return mix(hash(i), hash(i + 1.0), f * f * (3.0 - 2.0 * f)); }
float outside(vec2 uv) { // 0 on the one who roars
	float clear = 1.0;
	for (int i = 0; i < 11; i++) {
		if (thick[i] <= 0.0) continue;
		vec2 wide = vec2(aspect, 1.0), a = limbs[i].xy * wide, ab = limbs[i].zw * wide - a, q = uv * wide - a;
		float far = length(q - ab * clamp(dot(q, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0));
		clear = min(clear, smoothstep(thick[i], thick[i] + .07, far));
	}
	return clear;
}
void fragment() {
	vec2 uv = SCREEN_UV, push = vec2(0.0);
	float clear = crest > 0.0 ? outside(uv) : 1.0;
	float glow = 0.0, edge_light = 0.0, trough = 0.0;
	for (int i = 0; i < 3; i++) {
		vec4 w = fronts[i];
		w.w *= mix(1.0, smoothstep(.12, .4, w.z) * clear, crest); // leaves the one who roars in one piece
		if (w.w <= .001) continue;
		vec2 q = (uv - w.xy) * vec2(aspect, 1.0);
		float d = length(q), wide = .05 + w.z * .12, k = (d - w.z) / wide;
		// squeezed in front of the edge, stretched behind it
		float bend = -k * exp(-k * k) * 2.33 + .45 * exp(-k * k * .3) * step(k, 0.0);
		push += q / max(d, .001) / vec2(aspect, 1.0) * bend * w.w * .075;
		glow += exp(-k * k * 5.0) * w.w;
		if (crest > 0.0) { // a train of ripples, ragged round the circle
			float a = atan(q.y, q.x), s = float(i) * 2.1 + w.x * 9.0;
			float torn = .5 + .22 * sin(a * 5.0 + s) + .18 * sin(a * 13.0 - s * 2.0) + .16 * sin(a * 29.0 + s * 3.0);
			float back = (w.z - d) + .012 * sin(a * 7.0 - s) + .006 * sin(a * 19.0 + s); // how far behind the front
			float train = smoothstep(-.012, .012, back) * exp(-back * 7.0), beat = cos(back * 62.0);
			push += q / max(d, .001) / vec2(aspect, 1.0) * beat * train * w.w * .014;
			edge_light += pow(max(beat, 0.0), 5.0) * train * w.w * torn;
			trough += max(-beat, 0.0) * train * w.w * torn;
		}
	}
	if (crest > 0.0) push *= outside(uv - push); // no second copy of him in the bent air
	vec2 way = uv - ahead;
	float far = length(way * vec2(aspect, 1.0)), edge = rush * smoothstep(.22, .95, far);
	float turn = atan(way.y, way.x * aspect);
	push += way * edge * .03 * (grain(turn * 26.0 + floor(TIME * 24.0) * 7.0) - .3);
	vec3 seen = vec3(0.0);
	float split = length(push) * .08 + edge * .003;
	vec2 out_ = far > .001 ? way / far : vec2(0.0);
	for (int i = 0; i < 6; i++) {
		vec2 at = uv - push - way * edge * .02 * float(i);
		seen += vec3(textureLod(screen, at + out_ * split, 0.0).r, textureLod(screen, at, 0.0).g, textureLod(screen, at - out_ * split, 0.0).b);
	}
	seen /= 6.0;
	if (smear > 0.0) {
		vec2 off = uv - source;
		float much = smear * mix(.35, 1.0, clear) * smoothstep(.24, .85, length(off * vec2(aspect, 1.0))), jit = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(.06711056, .00583715))));
		vec3 drag = vec3(0.0);
		for (int i = 0; i < 10; i++) drag += textureLod(screen, uv - push - off * much * .13 * (float(i) + jit) / 10.0, 0.0).rgb;
		seen = mix(seen, drag / 10.0, smoothstep(0.0, .15, much));
	}
	seen *= 1.0 - .45 * min(trough, 1.0);
	seen += (seen * .9 + mix(tint, vec3(.8, 1.0, .7), .75) * .2) * min(edge_light, 1.3);
	seen += tint * min(glow, 1.2) * .22 * (1.0 - .8 * crest);
	float streak = smoothstep(.72, 1.0, grain(turn * 41.0 + 3.0)) * smoothstep(.45, 1.0, grain(far * 5.0 - TIME * 19.0 + hash(floor(turn * 41.0)) * 9.0));
	seen += vec3(1.0, .1, .2) * edge * (.05 + .3 * streak * smoothstep(.5, 1.0, far));
	COLOR = vec4(seen, 1.0);
}
