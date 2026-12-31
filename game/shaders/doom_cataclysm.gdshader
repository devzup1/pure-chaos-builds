// Doom's bomb over the city, traced per pixel: a ball of dark cloud, split by the green fire inside it. It burns
// away in holes. Solid, so what goes on inside stays hidden. The node sits at ground zero.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_premul_alpha, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled;
uniform vec3 aura : source_color = vec3(.12, 1., .36);
uniform float age = 0.;      // seconds since it went off
uniform float reach = 470.;  // how far the dome comes
uniform float fade = 1.;
uniform float seed = 0.;
uniform int steps = 56;
uniform float clock = 0.;    // seconds since the hit, not slowed
uniform float roll = 0.;    // how far its billows have rolled
uniform vec3 daylight = vec3(1.);
uniform sampler2D depth : hint_depth_texture, filter_nearest;
#include "res://shaders/fx_noise.gdshaderinc"
varying flat vec3 eye;
varying flat vec2 form;      // radius and height of the ball
varying flat float grow;
varying vec3 at;
void vertex() {
	mat4 back = inverse(MODEL_MATRIX);
	eye = (back * vec4(CAMERA_POSITION_WORLD, 1.)).xyz;
	at = VERTEX * max(1., (reach + 260.) / 760.);
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(at, 1.));
	POSITION.z = max(POSITION.z, POSITION.w * 1e-6); // its far wall may lie beyond what the camera draws
	grow = 1. - pow(1. - clamp(age / 1.15, 0., 1.), 2.6);
	form = mix(100., reach, grow) * vec2(1., .93);
}
float shape(vec3 p) {
	// a ball, sunk a little into the bay
	return (length((p - vec3(0., form.y * .2, 0.)) / vec3(form.x, form.y, form.x)) - 1.) * min(form.x, form.y);
}
// billows: folded noise that rolls outwards at the foot and up through the stem
float billow(vec3 p) {
	float slow = roll;
	vec3 way = vec3(normalize(p.xz + .01), 0.).xzy;
	vec3 q = p - way * slow * .75 - vec3(0., slow * .6 * smoothstep(60., 170., p.y), 0.);
	float a = abs(flow_noise(q * .0082 + seed) * 2. - 1.), b = abs(flow_noise(q * .021 + 5.) * 2. - 1.), c = abs(flow_noise(q * .058 + 2.) * 2. - 1.);
	return a * .56 + b * .29 + c * .15;
}
void fragment() {
	vec3 d = normalize(at - eye);
	float size = length(MODEL_MATRIX[1].xyz);
	// how far the ray may go: what already stands in front of the cloud
	float z = textureLod(depth, SCREEN_UV, 0.).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2. - 1., z, 1.);
	float wall = z <= 0. ? 1e6 : length(v.xyz / v.w) / size;
	float t = 0., out_ = 1e6, amp = mix(26., 62., grow), near = 1e6;
	// into the box first
	float wide = max(760., reach + 260.);
	vec3 inv = 1. / (d + vec3(1e-6)), lo = (vec3(-wide, -6., -wide) - eye) * inv, hi = (vec3(wide, 960., wide) - eye) * inv;
	vec3 mn = min(lo, hi), mx = max(lo, hi);
	t = max(0., max(mn.x, max(mn.y, mn.z))); out_ = min(wall, min(mx.x, min(mx.y, mx.z)));
	t += fract(52.9829 * fract(dot(FRAGCOORD.xy, vec2(.06711, .00584)))) * 5.;
	bool hit = false; float fold = 0.; vec3 p = eye;
	for (int i = 0; i < steps; i++) {
		if (t > out_) break;
		p = eye + d * t;
		float s = shape(p);
		if (s > 0.) s *= 1.45; // or lumps of it would hang in the air by themselves
		if (s < amp * 1.1) { fold = billow(p); s -= (fold - .3) * amp * 1.5; }
		near = min(near, s / max(1., t * .004 + 5.));
		if (s < .6 + t * .0012) { hit = true; break; }
		t += max(1.2, s * (s < amp ? .55 : .8));
		if (i == steps - 1 && s < 14.) hit = true; // out of steps just short of it
	}
	if (!hit && near > 1.) discard;
	float cover = hit ? 1. : pow(1. - near, 2.) * .8;
	vec2 e = vec2(9., 0.);
	float here = shape(p) - fold * amp * 1.5;
	vec3 n = normalize(vec3(shape(p + e.xyy) - billow(p + e.xyy) * amp * 1.5, shape(p + e.yxy) - billow(p + e.yxy) * amp * 1.5, shape(p + e.yyx) - billow(p + e.yyx) * amp * 1.5) - here + 1e-5);
	float grain = flow_noise(p * .05 - vec3(0., clock * .8, 0.)), fine = flow_noise(p * .16 + 3.);
	fold += (grain - .5) * .16 + (fine - .5) * .1;
	vec3 hot = mix(aura, vec3(1.), .26);
	vec3 ray = normalize(vec3(.75, .5, .2)), up_ = p + ray * 60.;
	float shade = smoothstep(-40., 30., shape(up_) - (billow(up_) - .3) * amp * 1.5);
	float sun = clamp(dot(n, ray), 0., 1.) * shade;
	// thrown-up ash, lit by the evening from one side and by the fire below from the other
	float body = smoothstep(.1, .75, fold);
	vec3 ash = mix(vec3(.004, .045, .016), vec3(.018, .15, .055), body);
	vec3 c = ash * (.45 + .35 * n.y) + ash * vec3(2.6, 2.15, 1.7) * sun * daylight;
	float low = 1. - smoothstep(40., 520., p.y);
	c += aura * vec3(.5, .42, .5) * body * (.16 + .5 * low) * clamp(.6 - n.y, 0., 1.);
	// the fire shows where the billows part. It dies from the outside in
	float warm = 1. - .3 * smoothstep(.5, 5., clock);
	float rift = pow(1. - smoothstep(0., mix(.2, .42, warm), fold), 1.5);
	c += aura * rift * 1.55 * warm + hot * pow(rift, 3.) * 1.35 * warm;
	// for the first moments it is nothing but light
	float white = exp(-max(0., clock - .08) * 3.4);
	c = mix(c, mix(aura * 1.5, hot * 2.3, smoothstep(.75, .1, fold)), clamp(white * 1.25, 0., 1.));
	float dry = smoothstep(-5., 3., p.y), close = smoothstep(1., 6., t);
	// It burns away in holes with bright lips, rather than turning to glass.
	float go = 1. - fade, eaten = flow_noise(p * .0065 + vec3(0., -clock * .25, seed)) * .5 + flow_noise(p * .019 - vec3(0., clock * .3, 0.)) * .22 + fold * .16 + .12 * smoothstep(0., 600., p.y) - mix(-.3, .82, go);
	float open = fade >= 1. ? 1. : smoothstep(0., .3, eaten);
	if (fade < 1.) c += (aura * .9 + hot * .2) * smoothstep(.3, .05, eaten) * .55 * (1. - go * .75);
	float a = cover * dry * close * open * smoothstep(0., .2, fade);
	ALBEDO = c * a;
	ALPHA = a;
}
