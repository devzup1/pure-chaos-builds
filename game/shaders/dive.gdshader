// The lens below the surface: swaying picture, colour of the deep, shafts of light, bubbles, and drops after coming up.
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform vec4 pane = vec4(1.0, 0.0, 0.0, 0.0); // height above the water at mid-screen, change towards the right and top edge, over water
uniform float depth = 0.0;
uniform float day = 1.0;
uniform float up = 0.0;
uniform float aspect = 1.78;
uniform float drip = 0.0;
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * .1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float noise(vec2 p) {
	vec2 i = floor(p), u = fract(p);
	u = u * u * (3.0 - 2.0 * u);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + 1.0), u.x), u.y);
}
void fragment() {
	vec2 q = SCREEN_UV * 2.0 - 1.0;
	q.y = -q.y;
	float line = pane.x + q.x * pane.y + q.y * pane.z + .02 * sin(q.x * 6.0 + TIME * 3.1) + .012 * sin(q.x * 15.0 - TIME * 4.3);
	float sunk = pane.w * smoothstep(.006, -.006, line);
	vec2 uv = SCREEN_UV, w = vec2(q.x * aspect, q.y);
	vec2 sway = vec2(noise(w * 2.3 + vec2(TIME * .5, TIME * .31)), noise(w * 2.3 + vec2(-TIME * .37, TIME * .45 + 9.0))) - .5;
	uv += sway * .022 * sunk;
	uv.y += .05 * sunk * exp(min(line, 0.0) * 26.0); // light bends hard just under the waterline
	float bubbles = 0.0;
	if (sunk > 0.0) {
		for (int i = 0; i < 3; i++) {
			float s = 3.0 + float(i) * 2.6;
			vec2 p = w * s;
			p.y -= TIME * (1.1 + .5 * float(i));
			p.x += sin(p.y * 1.3 + float(i)) * .25;
			vec2 id = floor(p), c = fract(p) - .5 - (vec2(hash(id + 3.0), hash(id + 7.0)) - .5) * .6;
			float r = .05 + .1 * hash(id + 11.0), d = length(c);
			float on = step(.9, hash(id + float(i) * 17.0));
			bubbles += on * (smoothstep(r, r * .8, d) * .12 + smoothstep(r * .3, 0.0, length(c - vec2(-.3, .35) * r)) * .8 + smoothstep(r * .16, 0.0, abs(d - r * .9)) * .4);
			uv += on * smoothstep(r, 0.0, d) * c * .12;
		}
	}
	float beads = 0.0;
	if (drip > 0.0) {
		for (int i = 0; i < 2; i++) {
			vec2 p = w * vec2(6.0 + 5.0 * float(i), 3.4 + 3.0 * float(i));
			p.y += (1.0 - drip) * (2.0 + 3.0 * hash(vec2(floor(p.x), 5.0)));
			vec2 id = floor(p), c = fract(p) - .5 - (vec2(hash(id), hash(id + 5.0)) - .5) * .5;
			c.y *= .6;
			float r = .3 * hash(id + 2.0) * smoothstep(0.0, .5, drip) * step(.45, hash(id + 9.0)), d = length(c);
			float k = smoothstep(r, r * .3, d) * step(.02, r);
			uv -= c * k * .16;
			beads += k * .05;
		}
	}
	float split = .0016 * sunk * length(q);
	vec3 c = vec3(textureLod(screen, uv + vec2(split, 0.0), 0.0).r, textureLod(screen, uv, 0.0).g, textureLod(screen, uv - vec2(split, 0.0), 0.0).b);
	// red goes first, then the rest
	float far = clamp(depth / 22.0, 0.0, 1.0);
	vec3 sea = c * mix(vec3(.66, .98, 1.02), vec3(.3, .72, .9), far) + vec3(.0, .035, .045) * day;
	float fan = atan(q.x + .35, 2.2 - q.y + up), shaft = noise(vec2(fan * 17.0 + TIME * .12, TIME * .2)) * noise(vec2(fan * 41.0 - TIME * .17, 3.0));
	sea += vec3(.35, .75, .72) * smoothstep(.22, .75, shaft) * smoothstep(-1.1, 1.0, q.y) * .55 * day * (1.0 - .75 * far);
	sea += vec3(.7, .95, 1.0) * bubbles * (.15 + .5 * day);
	sea *= 1.0 - .45 * dot(q, q) * .5;
	c = mix(c + beads, sea, sunk);
	// the skin of the water across the lens
	c += vec3(.75, .95, 1.0) * pane.w * exp(-abs(line) * 130.0) * (.05 + .16 * day);
	COLOR = vec4(c, 1.0);
}
