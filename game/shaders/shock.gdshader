// Bent light across the whole picture: shock fronts racing outward from a point, and the pull of the fastest flight.
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform vec4 fronts[3];          // centre on screen, radius in screen heights, force
uniform vec2 ahead = vec2(.5);   // the point she flies towards
uniform float rush = 0.0;
uniform float aspect = 1.78;
float hash(float n) { return fract(sin(n * 91.7) * 4373.1); }
float grain(float x) { float i = floor(x), f = fract(x); return mix(hash(i), hash(i + 1.0), f * f * (3.0 - 2.0 * f)); }
void fragment() {
	vec2 uv = SCREEN_UV, push = vec2(0.0);
	float glow = 0.0;
	for (int i = 0; i < 3; i++) {
		vec4 w = fronts[i];
		if (w.w <= .001) continue;
		vec2 q = (uv - w.xy) * vec2(aspect, 1.0);
		float d = length(q), wide = .05 + w.z * .12, k = (d - w.z) / wide;
		// squeezed in front of the edge, stretched behind it
		float bend = -k * exp(-k * k) * 2.33 + .45 * exp(-k * k * .3) * step(k, 0.0);
		push += q / max(d, .001) / vec2(aspect, 1.0) * bend * w.w * .075;
		glow += exp(-k * k * 5.0) * w.w;
	}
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
	seen += vec3(1.0, .16, .26) * min(glow, 1.2) * .22;
	float streak = smoothstep(.72, 1.0, grain(turn * 41.0 + 3.0)) * smoothstep(.45, 1.0, grain(far * 5.0 - TIME * 19.0 + hash(floor(turn * 41.0)) * 9.0));
	seen += vec3(1.0, .1, .2) * edge * (.05 + .3 * streak * smoothstep(.5, 1.0, far));
	COLOR = vec4(seen, 1.0);
}
