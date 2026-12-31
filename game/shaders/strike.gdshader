// Where a beam meets a body: a hard ball of light on the skin and a crown of jagged shards bursting out around it.
// It faces the lens and stands a little in front of the point, so the body never cuts it in half.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 aura : source_color = vec3(1., .05, .15);
uniform float power = 1.;
uniform float age = 0.;
uniform float seed = 0.;
#include "res://shaders/fx_noise.gdshaderinc"
const float BALL = .2;  // its share of the picture's half width
void vertex() {
	vec3 mid = MODELVIEW_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz), away = length(mid);
	mid *= 1. - min(size * .17, away * .4) / max(away, .01);
	VERTEX = mid + vec3(VERTEX.xy * size, 0.);
	MODELVIEW_MATRIX = mat4(1.);
}
float rnd(float n) { return fract(sin(n * 91.71 + seed) * 4373.13); }
// One ring of shards. Each lives for a moment: it shoots out, then breaks away from the ball and is gone.
vec2 shards(float r, float ang, float n, float rate, float far, float id) {
	vec2 best = vec2(0.);
	float at = ang / TAU * n;
	for (int k = -1; k <= 1; k++) {
		float cell = mod(floor(at) + float(k), n), h = rnd(cell + id);
		float life = age * rate * (.75 + .5 * h) + h * 7., u = fract(life), turn = rnd(cell * 3.7 + id + floor(life) * 1.31);
		float size = far * (.5 + .5 * rnd(cell + floor(life) * 2.17 + id * 3.)), middle = floor(at) + float(k) + .5 + (turn - .5) * .8;
		float grown = 1. - pow(1. - min(1., u * 2.6), 3.), tip = mix(BALL, size, grown), root = mix(BALL * .7, size * .82, smoothstep(.45, 1., u));
		float across = abs(at - middle) / n * TAU * r, along = (r - root) / max(.001, tip - root);
		// widest a quarter of the way out, a bent edge on one side
		float wide = (.05 + .05 * h) * far * min(along * 4.5, (1. - along) * 1.3) * (1. - .5 * u);
		float px = fwidth(r) * 1.2 + .003;
		float in_ = smoothstep(0., px, wide - across) * step(0., along) * step(along, 1.);
		if (in_ > best.x) best = vec2(in_, (1. - along) * (1. - u * .6));
	}
	return best;
}
void fragment() {
	vec2 p = UV * 2. - 1.;
	float r = length(p), ang = atan(p.y, p.x) + PI, live = min(1., power);
	if (r > 1.) discard;
	vec2 a = shards(r, ang, 13., 3.4, .74, 1.), b = shards(r, ang, 19., 4.6, .5, 20.), c = shards(r, ang, 9., 2.6, .98, 40.);
	vec3 hot = mix(aura, vec3(1.), .86), light = vec3(0.);
	float veil = 0.;
	light += mix(aura * 1.5, hot * 2.4, smoothstep(.45, 1., c.y)) * c.x * .8; veil = max(veil, c.x * .55);
	light = mix(light, mix(aura * 1.9, hot * 2.8, smoothstep(.4, .95, a.y)), a.x); veil = max(veil, a.x * .85);
	light = mix(light, mix(aura * 2.2, hot * 3.2, smoothstep(.25, .8, b.y)), b.x); veil = max(veil, b.x * .9);
	float beat = BALL * (1. + .1 * sin(age * 41.) + .06 * sin(age * 67. + 1.)), wob = flow_noise(vec3(p * 9., age * 5.)) - .5;
	float ball = 1. - smoothstep(beat * .93, beat, r + wob * .03);
	light = mix(light, mix(hot * 3.4, aura * 2.6 + .35, smoothstep(.45, 1., r / beat)), ball); veil = max(veil, ball);
	light += aura * (1.1 * exp(-max(0., r - beat) * 9.) + .35 * exp(-r * 3.2)) * (1. - ball) * (1. - smoothstep(.7, 1., r));
	ALBEDO = light * power;
	ALPHA = clamp(veil * live, 0., 1.);
}
