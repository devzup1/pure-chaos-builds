// Lettered boards. The atlas holds one white-on-black line per name.
// INSTANCE_CUSTOM: row, 1 = street plate, columns used, brightness
shader_type spatial;
render_mode world_vertex_coords;
#include "res://shaders/city.gdshaderinc"
uniform sampler2D atlas : filter_linear_mipmap_anisotropic, repeat_disable;
varying flat vec4 prm;
varying flat vec3 tint;
varying vec3 at;
instance uniform float outage = 0.;
varying flat float supply;
void vertex() {
	supply = step(.001,COLOR.a) * (1.-outage);
	prm = INSTANCE_CUSTOM; tint = COLOR.rgb;
	at = vec3(UV, abs(normalize(inverse(mat3(MODEL_MATRIX)) * NORMAL).z));
	VERTEX = warp_city(VERTEX);
}
void fragment() {
	vec2 uv = fract(at.xy * vec2(3.0, 2.0));
	float ink = at.z > .7 ? texture(atlas, vec2(uv.x, (prm.x + clamp(uv.y, .02, .98)) / 64.0)).r : 0.0;
	vec3 paper = prm.y > .5 ? vec3(.01, .16, .07) : tint;
	vec3 letters = prm.y > .5 ? vec3(.85) : (dot(tint, vec3(.3, .6, .1)) > .3 ? vec3(.03, .025, .03) : vec3(1.0, .93, .8));
	ALBEDO = mix(paper, letters, ink);
	EMISSION = letters * ink * (prm.y > .5 ? .1 : .12 + 1.5 * dusk) * prm.w + paper * .25 * dusk;
	EMISSION *= supply;
	ROUGHNESS = .42;
}
