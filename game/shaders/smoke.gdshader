// Soft lit puffs: dust, smoke, fire. They drift and fade by themselves; each is written once, at birth.
// MODEL_MATRIX: x = start velocity, y = birth, life, size, z = heat, opacity, seed; origin = start point. COLOR = tint.
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, shadows_disabled;
uniform float now = 0.0;
uniform vec4 shot = vec4(0.,0.,0.,-1.);
uniform vec3 shot_centre;
uniform vec3 daylight = vec3(1.0);
uniform sampler2D depth : hint_depth_texture, filter_nearest;
varying flat vec4 prm; // seed, opacity, heat
varying flat vec3 tint;
varying float above; // 1 at the top of the puff as it is seen, -1 at the bottom
#include "res://shaders/fx_noise.gdshaderinc"
float n(vec2 p) {
	return flow_noise(vec3(p, 0.0));
}
bool covers_shot(vec3 lens, vec3 at, vec3 target, float radius) {
	vec3 ray = target - lens;
	float t = clamp(dot(at-lens,ray)/max(.01,dot(ray,ray)),0.,1.);
	return distance(at,lens+ray*t) < radius;
}
void vertex() {
	const float K = 1.7;
	vec3 born = MODEL_MATRIX[1].xyz, more = MODEL_MATRIX[2].xyz;
	float t = now - born.x, k = t / born.y;
	tint = COLOR.rgb;
	prm = vec4(more.z + k * .05, more.y * smoothstep(0.0, .06, k) * (1.0 - k * k), max(0.0, more.x * (1.0 - k * 2.4)), 0.0);
	if (k < 0.0 || k >= 1.0) VERTEX = vec3(0.0, 0.0, 1e6); // gone: behind the lens
	else {
		float u = (1.0 - exp(-K * t)) / K, a = prm.x * 6.28, c = cos(a), d = sin(a);
		vec3 at = MODEL_MATRIX[3].xyz + MODEL_MATRIX[0].xyz * u + vec3(0.0, (.35 + more.x * 2.0) * (t - u) / K, 0.0);
		vec3 mid = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
		// Do not shade an entire viewport per puff inside a collapse.
		// Depth fade below .4 already contributes no visible light.
		float depth_m = -mid.z;
		float diameter = min(born.z * (1.0 + k * 1.3), max(0.,depth_m) * .9);
		if (shot.w >= 0. && born.x < shot.w) {
			float radius = diameter * .5 + .3;
			vec3 lens = INV_VIEW_MATRIX[3].xyz;
			if (covers_shot(lens,at,shot.xyz,radius) || covers_shot(lens,at,shot_centre,radius)) prm.y = 0.;
		}
		if (depth_m <= .4 || prm.y < .012) {
			VERTEX = vec3(0.,0.,1e6);
		} else {
			vec2 turned = mat2(vec2(c,d),vec2(-d,c)) * VERTEX.xy;
			above = turned.y * 2.0;
			VERTEX = mid + vec3(turned * diameter,0.);
		}
	}
	MODELVIEW_MATRIX = mat4(1.0);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0, q = p * 1.7 + prm.x * 37.0;
	float radius = length(p);
	if(radius>=.98){discard;}
	float cloud = n(q) * .62 + n(q * 2.7) * .27 + n(q * 6.0) * .11;
	float mask = 1.0 - smoothstep(.25, .95, radius + (.5 - cloud) * .7);
	if(mask * prm.y < .003){discard;}
	float z = textureLod(depth, SCREEN_UV, 0.0).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float soft = clamp((VERTEX.z - v.z / v.w) * .9, 0.0, 1.0) * clamp(-VERTEX.z * .5 - .2, 0.0, 1.0);
	float lift = .6 + .5 * cloud + .24 * above;
	ALBEDO = mix(tint * daylight * lift, vec3(4.2, 1.1, .16) * cloud * cloud * 2.0, prm.z);
	ALPHA = mask * prm.y * soft * (1.0-smoothstep(.74, .998, radius));
}
