// INSTANCE_CUSTOM = wheel angle, damage, beacon on, brake. COLOR = paint. CUSTOM0 = hub y, hub z, part, roughness.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://world_lacquer.gdshaderinc"
varying vec3 hex_point;
varying vec3 enamel;
uniform sampler2D look : source_color, filter_linear_mipmap;
uniform float clock = 0.0;
uniform float dusk = 0.0;
uniform float half_length = 2.3;
varying flat vec3 paint;
varying flat float part;
varying flat float rough;
varying flat float lamp;
varying flat float hurt;
varying float scorch;
void vertex() {
	part = CUSTOM0.z; rough = CUSTOM0.w; paint = COLOR.rgb;
	hurt = INSTANCE_CUSTOM.y; scorch = 0.0;
	if (part > 4.5 && part < 5.5) {
		float a = -INSTANCE_CUSTOM.x, c = cos(a), s = sin(a);
		mat2 m = mat2(vec2(c, s), vec2(-s, c));
		VERTEX.yz = m * (VERTEX.yz - CUSTOM0.xy) + CUSTOM0.xy;
		NORMAL.yz = m * NORMAL.yz;
	}
	if (hurt > 0.0) {
		// the nose folds, the roof buckles, then soot covers the lot
		vec3 p = VERTEX;
		float front = smoothstep(.35, 1.0, -p.z / half_length), rear = smoothstep(.4, 1.0, p.z / half_length);
		float crush = smoothstep(.14, 1.0, hurt), roof = smoothstep(.8, 1.5, p.y);
		float crease = sin(9.9 * p.x + 7.0 * p.z) * .05 + sin(p.y * 13.0 + p.z * 8.0) * .04;
		VERTEX.z += hurt * (front * (.62 - p.x * .1) - rear * .3);
		VERTEX.x += hurt * (front * .12 + crease * .55);
		VERTEX.y += hurt * (front * (.18 + crease * 2.0) + rear * (crease * 1.6 + .08)) + crush * (roof * (-.36 + .12 * p.x + crease * 1.6) - .09);
		VERTEX.y = max(.01, VERTEX.y);
		scorch = clamp(hurt * (front * .7 + .15) + crush * .75 - crease * 1.6, 0.0, 1.0) * smoothstep(.2, .9, hurt);
	}
	lamp = part > 3.5 && part < 4.5 ? .25 + dusk * 2.6 + max(INSTANCE_CUSTOM.w, -.6) * 4.0 : (part > 2.5 && part < 3.5 ? .25 + dusk * 9.0 : 0.0);
	lamp *= 1.0 - step(.6, hurt);
	if (INSTANCE_CUSTOM.z > .5 && part > 2.5 && part < 4.5) lamp *= .4 + 1.6 * step(0.0, sin(clock * 16.0 + sign(VERTEX.x) * 1.57));
	hex_point=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	enamel=VERTEX;
}
void fragment() {
	vec3 c = texture(look, UV).rgb;
	if (part > 7.5) c *= paint;
	bool glass = part > 1.5 && part < 2.5;
	if (glass && hurt > .27) { c = vec3(.45, .5, .52) * step(.45, fract(sin(dot(floor(UV * 60.0), vec2(12.99, 78.2))) * 43758.5)); }
	ALBEDO = mix(c, vec3(.018, .016, .015), scorch);
	ROUGHNESS = mix(part > 7.5 ? .3 : rough, .95, scorch);
	METALLIC = part > 6.5 && part < 7.5 ? .8 : 0.0;
	SPECULAR = part > 7.5 || glass ? .7 : .45;
	EMISSION = c * lamp + vec3(1.0, .25, .03) * smoothstep(.96, 1.0, hurt) * scorch * .12 * (.6 + .4 * sin(clock * 9.0 + UV.x * 40.0));
	if(part>7.5 || glass) gild(hex_point,vec3(1.,0.,0.),ALBEDO,EMISSION,ROUGHNESS,METALLIC,false,enamel);
}
