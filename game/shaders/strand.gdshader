// A single static quad. The four instance columns carry the four world
// positions of the strip. UV.x runs across it and UV.y runs along it.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/slip.gdshaderinc"
varying vec3 world;
#include "res://shaders/fx_noise.gdshaderinc"
uniform bool smoky = false;
void vertex() {
	world = mix(mix(MODEL_MATRIX[0].xyz, MODEL_MATRIX[1].xyz, UV.x),
		mix(MODEL_MATRIX[2].xyz, MODEL_MATRIX[3].xyz, UV.x), UV.y);
	VERTEX = world + carried(world);
	MODELVIEW_MATRIX = VIEW_MATRIX;
}
void fragment() {
	float a = abs(UV.x * 2.0 - 1.0);
	vec3 hot = vec3(1.0, .74, .64);
	if (!smoky) {
		float core = exp(-a * a * 34.0), halo = pow(max(0.0, 1.0 - a), 2.7);
		ALBEDO = COLOR.rgb * (halo * 1.05 + core * 1.9) + hot * core * core * .95;
	} else {
		float broad = flow_noise(world * 3.7 + vec3(0.0, -TIME * 1.7, TIME * .6));
		float fine = flow_noise(world * 12.0 + broad * 3.5 - TIME * vec3(.4, 2.1, .3));
		float vein = pow(max(0.0, 1.0 - abs(broad * .7 + fine * .3 - .5) * 3.4), 5.0);
		float soft = pow(max(0.0, 1.0 - a * a), 2.0);
		ALBEDO = COLOR.rgb * soft * (.16 + .5 * fine * broad + 1.5 * vein) * 1.5 + hot * vein * vein * soft * .4;
	}
	ALPHA = COLOR.a;
}
