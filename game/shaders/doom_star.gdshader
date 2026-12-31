// The great bomb: a dark storm shut in a ball. Bands of cloud wind round it, and what burns inside shows through the rifts.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 aura : source_color = vec3(.12, 1., .36);
uniform float power = 1.;
uniform int mode = 9;
uniform float seed = 0.;
#include "res://shaders/fx_noise.gdshaderinc"
const float REACH = 1.32;
varying vec3 at;
varying flat vec3 eye;
void vertex() {
	at = VERTEX * 2. * REACH;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.)).xyz * 2. * REACH;
}
void fragment() {
	if (FRONT_FACING == (length(eye) < REACH * .995)) discard;
	vec3 d = normalize(at - eye);
	float b = dot(eye, d), near = length(eye - d * b), t = TIME * .55 + seed;
	vec3 hot = mix(aura, vec3(1.), .28), light = vec3(0.);
	float veil = 0.;
	if (near < 1.) {
		float half_ = sqrt(1. - near * near);
		vec3 n = eye + d * (-b - half_);
		float tilt = .35;
		n.xy = mat2(vec2(cos(tilt), sin(tilt)), vec2(-sin(tilt), cos(tilt))) * n.xy;
		vec3 c = vec3(0.);
		float a = t * .8 + sin(n.y * 5.) * .35, face = half_;
		n.xz = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * n.xz;
		vec3 fold = vec3(flow_noise(n * 2.2 + t * .2), flow_noise(n.yzx * 2.2), flow_noise(n.zxy * 2.2 - t * .2)) - .5;
		vec3 w = n * vec3(2.4, 6.5, 2.4) + fold * 3.4; // stretched into bands
		float cloud = flow_noise(w) * .55 + flow_noise(w * 2.6 + t * .4) * .3 + flow_noise(w * 6.5) * .15;
		float rift = pow(max(0., 1. - abs(cloud - .47) * 9.), 2.2);
		float lump = flow_noise(w + .12) * .55 + flow_noise(w * 2.6 + t * .4 + .2) * .3 + .075;
		float lit = clamp(.55 + (cloud - lump) * 5., 0., 1.3);
		c = aura * vec3(.5, .34, .5) * (.05 + .5 * smoothstep(.35, .72, cloud)) * lit;
		c += mix(aura, hot, rift) * rift * (1.4 + .8 * sin(t * 7. + n.x * 4.) * sin(t * 4.3 + n.z * 3.));
		float rim = pow(1. - face, 3.);
		c += aura * rim * 1.5 + hot * pow(rim, 3.) * .9;
		light = c;
		veil = .97;
		float cover = 1. - smoothstep(.988, 1., near);
		light *= mix(1., cover, .5);
		veil *= cover;
	}
	float out_ = max(0., near - 1.) / (REACH - 1.03);
	vec3 way = normalize(eye - d * b);
	float lick = flow_noise(way * 5. + vec3(0., -t * 1.6, 0.)) * .6 + flow_noise(way * 13. - t * 1.7) * .4;
	if (near >= 1.) light += (aura * smoothstep(0., .3, lick * 1.3 - .3 - out_ * 1.1) * .8 + aura * pow(max(0., 1. - out_), 4.) * .5) * (1. - smoothstep(.85, 1., out_));
	ALBEDO = light * power;
	ALPHA = clamp(veil * min(1., power), 0., 1.);
}
