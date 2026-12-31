// The fire of awakened magic around a body. A sheet that turns to the lens and stands just behind her, so she stays clear.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 aura : source_color = vec3(1., .05, .15);
uniform float power = 1.;
uniform float seed = 0.;
uniform vec3 stand = vec3(0., 1., 0.); // which way the flames rise
#include "res://shaders/fx_noise.gdshaderinc"
void vertex() {
	vec3 mid = MODEL_MATRIX[3].xyz, back = normalize(mid - CAMERA_POSITION_WORLD), up = normalize(stand - back * dot(stand, back) * .85);
	vec3 side = normalize(cross(back, up));
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	VERTEX = mid + back * .22 + side * VERTEX.x * size.x + up * (VERTEX.y + .22) * size.y;
	MODELVIEW_MATRIX = VIEW_MATRIX;
}
float fire(vec3 q) { return flow_noise(q) * .6 + flow_noise(q * 2.3 + 7.) * .28 + flow_noise(q * 5.1) * .12; }
void fragment() {
	vec2 p = vec2(UV.x * 2. - 1., 1. - UV.y);
	float t = TIME + seed, x = p.x * 1.9, y = p.y;
	float n = fire(vec3(x * 1.3 + sin(y * 5. - t * 2.) * .12, y * 3.1 - t * 2.3, t * .55 + seed));
	float tongues = fire(vec3(x * 3.4, y * 1.7 - t * 3.4, t * .8 + 11.));
	// a teardrop round the body, torn into tongues towards the top
	float wide = .56 * pow(clamp(y * 5.5 + .12, 0., 1.), .55) * pow(clamp(1.06 - y, 0., 1.), .62);
	float edge = wide * (.62 + .85 * n) + (tongues - .5) * .42 * y;
	float in_ = edge - abs(p.x);
	float torn = smoothstep(.3, .62, fire(vec3(x * 2.1, y * 2.4 - t * 2.9, t * .4 + 3.)));
	float rim = exp(-pow(in_ * (in_ < 0. ? 24. : 8.), 2.)) * mix(.25, 1., torn), thread = exp(-pow(in_ * 55., 2.)) * torn, body = smoothstep(0., .22, in_);
	float inner = exp(-pow((in_ - .2) * 9., 2.)) * smoothstep(.35, .75, n);
	float fade = smoothstep(0., .07, y) * (1. - smoothstep(.8, 1., y)) * (1. - smoothstep(.82, 1., abs(p.x)));
	vec3 hot = mix(aura, vec3(1.), .7);
	vec3 light = aura * (.95 * rim + .16 * body * (.4 + n) + .75 * inner * torn) + hot * (.55 * thread * (.4 + n) + .25 * inner * inner * torn);
	light += aura * .22 * exp(-max(0., -in_) * 11.);
	ALBEDO = light * power * fade;
	ALPHA = clamp((body * .1 + rim * .25) * min(power, 1.), 0., 1.) * fade;
}
