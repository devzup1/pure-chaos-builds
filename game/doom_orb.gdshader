// Doom's energy: a ball of burning plasma. The true sphere is solved per pixel inside a slightly larger mesh,
// so its outline is round at any size. COLOR premultiplied: a dark body with light in it, plus a glow around it.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 aura : source_color = vec3(.12, 1., .36);
uniform float power = 1.;
uniform int mode = 7;      // 7 plasma, 8 a cage of energy with a clear middle
uniform float seed = 0.;
varying flat float big;
#include "res://shaders/fx_noise.gdshaderinc"
const float REACH = 1.32;  // mesh radius over ball radius
varying vec3 at;
varying flat vec3 eye;
void vertex() {
	at = VERTEX * 2. * REACH;
	big = length(MODEL_MATRIX[1].xyz);
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.)).xyz * 2. * REACH;
}
float vein(vec3 q, float sharp) { return pow(max(0., 1. - abs(flow_noise(q) - .5) * sharp), 3.); }
void fragment() {
	if (FRONT_FACING == (length(eye) < REACH * .995)) discard; // from inside the mesh, its far wall draws it
	vec3 d = normalize(at - eye);
	float b = dot(eye, d), near = length(eye - d * b), t = TIME + seed;
	vec3 light = vec3(0.);
	float veil = 0.;
	vec3 hot = mix(aura, vec3(1.), .72);
	if (near < 1.) {
		float half_ = sqrt(1. - near * near), edge = 1. - half_;
		vec3 skin = eye + d * (-b - half_);
		float turn = t * .35;
		mat3 spin = mat3(vec3(cos(turn), 0., -sin(turn)), vec3(0., 1., 0.), vec3(sin(turn), 0., cos(turn)));
		if (mode == 7) {
			const int STEPS = 9;
			float left = 1.;
			for (int i = 0; i < STEPS; i++) {
				vec3 q = eye + d * (-b + half_ * (2. * (float(i) + .5) / float(STEPS) - 1.));
				float r = length(q), wind = t * .5 + r * 2.6;
				q.xz = mat2(vec2(cos(wind), sin(wind)), vec2(-sin(wind), cos(wind))) * q.xz;
				vec3 fold = vec3(flow_noise(q * 2.3 + t * .4), flow_noise(q.yzx * 2.3 - t * .3), flow_noise(q.zxy * 2.3 + 9.)) - .5;
				vec3 w = q * 3.1 + fold * 2.4;
				float cloud = flow_noise(w) * .65 + flow_noise(w * 2.6 - t) * .35;
				float thread = pow(max(0., 1. - abs(cloud - .5) * 9.), 3.);
				float core = exp(-r * r * 9.);
				float dens = (.35 + 1.5 * smoothstep(.4, .75, cloud)) * half_ * 2. / float(STEPS);
				light += left * (aura * (.24 * cloud + 2.6 * thread * (1.15 - r)) + hot * (4.2 * core + .7 * thread * thread * (1. - r))) * half_ * 2. / float(STEPS);
				left *= exp(-dens * 2.2);
			}
			veil = (1. - left) * .92;
		}
		// arcs crawling over the surface, drawn once in front and faintly at the back
		vec3 s = spin * skin;
		vec3 bent = s * 2.6 + (vec3(flow_noise(s * 5. + t), flow_noise(s.zxy * 5. - t), flow_noise(s.yzx * 5. + 4.)) - .5) * 1.7;
		float arcs = vein(bent + t * .22, 17.) + .6 * vein(bent * 2.3 - t * .3, 13.);
		vec3 far = spin * (eye + d * (-b + half_));
		float behind = vein(far * 2.6 + (flow_noise(far * 5. + t) - .5) * 1.7 + t * .22, 17.);
		float soft = 1. - smoothstep(.93, 1., near);
		float rim = pow(edge, 2.4);
		light += (aura * (1.15 * arcs + .45 * behind + 1.7 * rim * (.65 + .7 * flow_noise(s * 4. - t))) + hot * (arcs * arcs * .8 + rim * rim * rim * 1.1)) * mix(1., .55, soft);
		if (mode == 8) { light *= .55; veil = rim * .2; }
		veil = clamp(veil + rim * .35, 0., 1.) * mix(1., .96, soft);
		float cover = 1. - smoothstep(.985, 1., near);
		veil *= cover;
	}
	// flames of light licking off the outline
	float out_ = max(0., near - 1.) / (REACH - 1.03);
	vec3 way = normalize(eye - d * b);
	float lick = .45 + 1.1 * flow_noise(way * 4.5 + vec3(0., -t * 1.4, t * .5)) * flow_noise(way * 11. - t * 1.1) * 2.;
	light += aura * pow(max(0., 1. - out_), 3.) * (near < 1. ? .25 * near * near : .62 * lick);
	if (big > 250.) { // a dome over the city: nothing of it under the water
		float reach_ = near < 1. ? -b - sqrt(1. - near * near) : -b;
		float height = (MODEL_MATRIX * vec4((eye + d * reach_) / (2. * REACH), 1.)).y;
		float dry = smoothstep(-3., 1., height);
		light *= dry; veil *= dry;
	}
	ALBEDO = light * power * 1.35;
	ALPHA = clamp(veil * min(1., power), 0., 1.);
}
