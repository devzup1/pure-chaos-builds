// Brushed metal. Streaks run up walls and across tops; they part the reflections without hiding them.
// Everything is measured in metres in the part's own space, so it stays put on parts that move or are stretched.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec3 tint : source_color = vec3(.62, .66, .70);
uniform float streak_width : hint_range(.002, 1.) = .07;
uniform float streak_length : hint_range(.05, 20.) = 3.2;
uniform float smoothest : hint_range(0., 1.) = .12;
uniform float roughest : hint_range(0., 1.) = .32;
uniform float anisotropy : hint_range(0., 1.) = .5;
uniform float relief : hint_range(0., .3) = .05;
varying vec3 spot;
varying vec3 face;

float grain(vec3 p) {
	p = fract(p * vec3(.1031, .1030, .0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float noise(vec3 p) {
	vec3 c = floor(p), u = fract(p);
	u = u * u * (3. - 2. * u);
	vec2 e = vec2(1., 0.);
	return mix(
		mix(mix(grain(c), grain(c + e.xyy), u.x), mix(grain(c + e.yxy), grain(c + e.xxy), u.x), u.y),
		mix(mix(grain(c + e.yyx), grain(c + e.xyx), u.x), mix(grain(c + e.yxx), grain(c + e.xxx), u.x), u.y), u.z);
}

void vertex() {
	spot = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	face = NORMAL;
	vec3 along = abs(NORMAL.y) < .7 ? vec3(0., 1., 0.) : vec3(1., 0., 0.);
	TANGENT = normalize(along - NORMAL * dot(along, NORMAL));
	BINORMAL = cross(NORMAL, TANGENT);
}

void fragment() {
	vec3 q = abs(face.y) < .7 ? spot : spot.yxz; // the streaks lie along y
	vec3 fine = q / vec3(streak_width, streak_length, streak_width);
	// streaks thinner than a pixel would only flicker: they give way to their mean
	float seen = 1. - smoothstep(.35, 1.1, length(fwidth(fine.xz)));
	float thin = mix(.5, noise(fine), seen);
	float wide = noise(q / vec3(streak_width * 6., streak_length * 2., streak_width * 6.) + 17.);
	float worn = noise(spot * .4 + 5.);
	ROUGHNESS = mix(smoothest, roughest, smoothstep(.22, .78, thin * .45 + wide * .3 + worn * .25));
	NORMAL = normalize(NORMAL + BINORMAL * ((thin - .5) + (wide - .5) * .35) * relief);
	ALBEDO = tint * (.93 + .1 * wide);
	METALLIC = 1.;
	SPECULAR = .5;
	ANISOTROPY = anisotropy;
}
