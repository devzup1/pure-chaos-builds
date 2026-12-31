// Opaque inner front. This draws even if the depth-sampled volume is skipped.
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled;
uniform float age = 0.;
varying vec3 sphere;
float folds(vec3 p) {
	return sin(p.x+sin(p.y*1.7))*cos(p.y+sin(p.z))*sin(p.z+cos(p.x*1.2));
}
void vertex() {
	sphere = normalize(VERTEX);
	VERTEX *= 1.+.028*folds(sphere*12.-vec3(0.,age,0.));
}
void fragment() {
	vec3 p = sphere*10. - vec3(0.,age*2.3,0.);
	float eddy = folds(p)*.55+folds(p*2.9)*.26+folds(p*6.2)*.14+folds(p*15.)*.05;
	float rim = pow(clamp(1.-abs(dot(normalize(NORMAL),normalize(VIEW))),0.,1.),2.);
	float hot = smoothstep(-.42,.55,eddy+.2*rim+.65*exp(-age*4.));
	vec3 plasma = mix(vec3(.008,.19,.035),vec3(.035,1.18,.19),hot);
	ALBEDO = plasma+vec3(.78,1.,.68)*(1.7*pow(hot,5.)+rim*.85);
}
