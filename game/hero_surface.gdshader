shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Hero-only surface pass. Every costume keeps its authored albedo and normal map.
// Kinds are outfit, skin, hair, face, iris and jewel, respectively.
uniform sampler2D pigment : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bump : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float bump_strength = 0.0;
uniform int kind = 0;
uniform float threshold = 0.;
uniform float surge = 0.;
uniform bool polar = false;
uniform float spell = 0.;
uniform float vibrance = 1.115;
uniform bool dedicated_iris = false;
uniform vec3 fabric_tint : source_color = vec3(1.0);

void fragment(){
	vec4 sample_color = texture(pigment, UV);
	if(sample_color.a < threshold){discard;}
	// With her back to a wall the camera ends up inside her hair: dissolve whatever is closest to the lens.
	if(!IN_SHADOW_PASS && smoothstep(.3,1.0,length(VERTEX)) < fract(52.98*fract(dot(floor(FRAGCOORD.xy),vec2(.0671,.00584))))){discard;}
	vec3 base = sample_color.rgb * fabric_tint;
	float luminance = dot(base,vec3(.2126,.7152,.0722));
	float rim = pow(1. - clamp(dot(NORMAL,VIEW),0.,1.), 3.4);
	float thick = smoothstep(.016,.17,luminance);
	float saturate = vibrance;
	float fill = .09;
	float edge = .13;
	float matte = .57;
	float metal = .08;
	float reflectivity = .31;
	vec3 aura = vec3(0.);
	vec3 warm = vec3(1.,.84,.73);
	vec3 crimson = polar ? vec3(.035,.56,1.) : vec3(1.,.012,.052);
	if(kind==1 || kind==3){
		saturate = 1.042;
		matte = .68;
		metal = .0;
		reflectivity = .21;
		fill = kind==3 ? .233 : .187;
		edge = .18;
		if(kind==3){
			// Preserve inked facial planes and the soft warmth of shadowed skin.
			aura += base * vec3(.077,.031,.013) * (1.-rim);
		}
	} else if(kind==2){
		matte = .61;
		reflectivity = .28;
		metal = .035;
		fill = .137;
		edge = .28;
		saturate = 1.155;
		// The lightest alternate costumes have very bright painted hair.
		base *= (1.0 - smoothstep(.48,1.,luminance) * .26);
		aura += warm * rim * thick * .034;
	} else if(kind==4){
		metal = 0.;
		fill = .2;
		reflectivity = .31;
		matte = .36;
		edge = .04;
		aura += crimson * surge * (dedicated_iris ? .04 : .72);
		if(dedicated_iris){
			float rad = distance(fract(UV),vec2(.5));
			float iris = 1.-smoothstep(.105,.129,rad);
			float dark = 1.-smoothstep(.03,.055,rad);
			float corona = iris * (1.-dark);
			base *= 1. - iris * .34;
			base = mix(base,vec3(.012,.003,.009),dark*.8);
			vec2 glint = (fract(UV)-vec2(.466,.45))*vec2(.91,1.24);
			float highlight = 1.-smoothstep(.009,.021,length(glint));
			aura += vec3(1.2) * highlight;
			aura += crimson * corona * (surge * 8.7 + spell * .33);
		}
	} else if(kind==5){
		matte = .23;
		metal = .31;
		fill = .39;
		edge = .28;
		aura += base * (.18+spell);
	} else {
		// Gold and enamel highlights keep the supplied ornamental texture detail.
		float gold = smoothstep(.07,.29,base.g-base.b)*smoothstep(.25,.51,base.r);
		metal += .29*gold;
		matte -= .165*gold;
	}
	base = max(mix(vec3(luminance),base,saturate),base*.47);
	ALBEDO = base;
	METALLIC = metal;
	ROUGHNESS = matte;
	SPECULAR = reflectivity;
	NORMAL_MAP = texture(bump, UV).rgb;
	NORMAL_MAP_DEPTH = bump_strength;
	EMISSION = base * fill + aura + (warm*.21+base) * edge * rim;
	EMISSION += crimson * (.49*surge+.055*spell) * rim;
}
