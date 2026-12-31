// The cloud of Doom's bomb, traced per pixel: a dome of burning plasma that swallows everything under it, then
// flattens into a rolling bank of smoke while its heart climbs on a stem. Solid, so what goes on inside stays hidden.
// The node sits at ground zero; its scale is the size against the great one over the city.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_premul_alpha, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled;
uniform vec3 aura : source_color = vec3(.12, 1., .36);
uniform float age = 0.;      // seconds since it went off
uniform float reach = 470.;  // how far the dome comes
uniform float fade = 1.;
uniform float seed = 0.;
uniform int steps = 56;
uniform float green = 0.;   // 1: burns deep green instead of white
uniform float bank = 1.;    // 0: the smoke on the ground has gone, only stem and cap still stand
uniform float roll = 0.;    // how far its billows have rolled
uniform vec3 daylight = vec3(1.);
uniform sampler2D depth : hint_depth_texture, filter_nearest;
#include "res://shaders/fx_noise.gdshaderinc"
varying flat vec3 eye;
varying flat vec4 form;      // dome radius and height, height of the heart, girth of the cap
varying flat float grow;
varying vec3 at;
void vertex() {
	mat4 back = inverse(MODEL_MATRIX);
	eye = (back * vec4(CAMERA_POSITION_WORLD, 1.)).xyz;
	at = VERTEX * max(1., (reach + 260.) / 760.);
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(at, 1.));
	POSITION.z = max(POSITION.z, POSITION.w * 1e-6); // its far wall may lie beyond what the camera draws
	grow = 1. - pow(1. - clamp(age / 1.15, 0., 1.), 2.6);
	float sag = smoothstep(1.5, 4.6, age), climb = 1. - pow(1. - clamp((age - .9) / 6.5, 0., 1.), 2.2);
	form = vec4(mix(100., reach, grow) + 70. * climb, mix(mix(100., min(reach * .86, 640.), grow), 62., sag), mix(150., 505., climb), mix(150., 235., climb));
}
float blend_(float a, float b, float k) { float h = clamp(.5 + .5 * (b - a) / k, 0., 1.); return mix(b, a, h) - k * h * (1. - h); }
float shape(vec3 p) {
	vec3 q = p / vec3(form.x, form.y, form.x);
	float dome = (length(q) - 1.) * min(form.x, form.y) + (1. - bank) * 260.;
	if (age < .9) return dome;
	float r = length(p.xz), high = p.y - form.z;
	float stem = max(r - (74. + 60. * exp(-p.y / 75.) + 40. * smoothstep(.5, 1., p.y / form.z)), high);
	vec2 c = vec2(r - form.w * .56, high) / vec2(1., .8);
	float cap = min(length(c) - form.w * .46, (length(vec3(p.x, high * 1.5, p.z)) - form.w * .82) * .8);
	return blend_(dome, blend_(stem, cap, 60.), 70.);
}
// billows: folded noise that rolls outwards at the foot and up through the stem
float billow(vec3 p) {
	float slow = roll;
	vec3 way = vec3(normalize(p.xz + .01), 0.).xzy;
	vec3 q = p - way * slow * .75 - vec3(0., slow * .6 * smoothstep(60., 170., p.y), 0.);
	float a = abs(flow_noise(q * .0105 + seed) * 2. - 1.), b = abs(flow_noise(q * .027 + 5.) * 2. - 1.), c = abs(flow_noise(q * .071 + 2.) * 2. - 1.);
	return a * .56 + b * .29 + c * .15;
}
void fragment() {
	vec3 d = normalize(at - eye);
	float size = length(MODEL_MATRIX[1].xyz);
	// how far the ray may go: what already stands in front of the cloud
	float z = textureLod(depth, SCREEN_UV, 0.).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2. - 1., z, 1.);
	float wall = z <= 0. ? 1e6 : length(v.xyz / v.w) / size;
	float t = 0., out_ = 1e6, amp = mix(mix(26., 74., grow), 46., smoothstep(1.6, 4.2, age)), near = 1e6; // a low bank would be torn to pieces by billows as deep as the dome's
	// into the box first
	float wide = max(760., reach + 260.);
	vec3 inv = 1. / (d + vec3(1e-6)), lo = (vec3(-wide, -6., -wide) - eye) * inv, hi = (vec3(wide, 820., wide) - eye) * inv;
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
	float cool = smoothstep(.7, 3.2, age + (p.y > 90. ? -.7 : .5)), deep = 1. - smoothstep(.12, .62, fold);
	cool *= 1. - .7 * green; // it goes on burning
	vec3 hot = mix(aura, vec3(1.), mix(.8, .42, green));
	float grain = flow_noise(p * .05 - vec3(0., age * 1.2, 0.)); // finer than the billows: seen, not modelled
	vec3 smoke = mix(vec3(.05, .062, .055), vec3(.25, .265, .245), smoothstep(.1, .8, fold + (grain - .5) * .35));
	vec3 ray = normalize(vec3(.45, .75, .35)), up_ = p + ray * 55.;
	float shade = smoothstep(-34., 26., shape(up_) - (billow(up_) - .3) * amp * 1.5); // one look towards the sun
	float sun = .3 + .15 * n.y + 1.1 * shade * clamp(dot(n, ray), 0., 1.);
	// plasma: white in the depths, green further out, and a crust that darkens as it is thrown off
	float heat = clamp(1.25 - fold * 1.35 + (grain - .5) * .5 - .28 * smoothstep(.25, 1.6, age), 0., 1.);
	vec3 burn = mix(mix(aura * .1, aura * 1.15, smoothstep(.05, .45, heat)), hot * mix(2.7, 1.9, green), smoothstep(mix(.45, .66, green), mix(.95, 1.15, green), heat));
	if (green > .5) { // rounded by light and dark, with finer curls the nearer it is
		float curl = flow_noise(p * .13 + vec3(0., -roll * .05, roll * .03)) * .6 + flow_noise(p * .41 + 3.) * .4 * (1. - smoothstep(150., 420., t));
		burn = mix(burn, aura * aura * .9 * (1. + n.y * .4), smoothstep(.42, .7, fold + (curl - .5) * .5) * .75);
		burn *= mix(vec3(.12, .2, .12), vec3(.62, .8, .62), clamp(.5 + .3 * n.y + .55 * dot(n, ray) + (curl - .5) * .9, 0., 1.));
	}
	// once it cools, light is left only in the folds, and under the cap
	vec3 embers = aura * (2.3 * pow(deep, 2.2) + .4 * deep) * mix(1., .28, smoothstep(3., 8., age)) + hot * pow(deep, 6.) * 1.3 * (1. - smoothstep(3., 7., age));
	vec3 c = mix(burn, smoke * sun * daylight + embers, cool);
	c += hot * 2.4 * exp(-age * 5.);
	float dry = smoothstep(-5., 3., p.y), close = mix(smoothstep(12., 70., t), smoothstep(1., 6., t), green * bank);
	// The inner light dissipates in broken patches, leaving the streets in view.
	float opacity = fade;
	if (green > .5 && fade < 1.) {
		float breakup = clamp(.32 + (fold-.32)*1.4 + grain*.32, 0., 1.);
		opacity = smoothstep(0.,1.,fade+(breakup-.5)*fade*(1.-fade)*2.5);
	}
	float a = cover * dry * close * opacity;
	ALBEDO = c * a;
	ALPHA = a;
}
