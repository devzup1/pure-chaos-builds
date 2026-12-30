// Furniture, street props. One material for all of them; CUSTOM0 = texture layer, -, part, roughness.
shader_type spatial;
render_mode cull_disabled;
#include "res://world_lacquer.gdshaderinc"
varying vec3 hex_point;
uniform sampler2DArray kit : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float dusk = 0.0;
varying flat vec4 part;
varying vec4 tint; // smooth: carries the baked ambient shading
varying float room;
// COLOR.a = night glow + 4 for each step of indoor light
void vertex() {
	hex_point=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	part = CUSTOM0; tint = COLOR;
	float level = floor(COLOR.a * .25);
	tint.a = COLOR.a - level * 4.0;
	room = level * .5 * (.40 + .16 * normalize(MODEL_NORMAL_MATRIX * NORMAL).y);
}
void fragment() {
	vec3 c = texture(kit, vec3(UV, part.x)).rgb;
	ALBEDO = c * tint.rgb;
	ROUGHNESS = part.z > 1.5 && part.z < 3.0 ? .08 : part.w;
	EMISSION = (part.z > 8.5 ? c * 1.1 : c * tint.a * dusk) + ALBEDO * vec3(1.0, .93, .83) * room;
	METALLIC = 0.;
	gild(hex_point, vec3(0.,0.,1.),ALBEDO,EMISSION,ROUGHNESS,METALLIC,false,hex_point);
}
