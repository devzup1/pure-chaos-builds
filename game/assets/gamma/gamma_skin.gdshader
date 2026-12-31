shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
uniform float roughness = .72;
uniform float relief = .9;
uniform int part = 0; // 1 skin, 2 hair, 3 irises, 4 eyes, 5 face
instance uniform vec4 gamma_state = vec4(0.0); // disintegration, gamma pulse, fury, jaw
varying vec3 point;

float grain(vec3 p){
	p=fract(p*vec3(.1031,.1030,.0973));
	p+=dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}
void vertex(){
	point=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	vec4 sample_color = texture(albedo_tex, UV) * tint;
	if(part==2 && sample_color.a<.27) discard;
	if(!FRONT_FACING) NORMAL=-NORMAL;
	vec3 c = sample_color.rgb;
	float r = roughness*texture(rough_tex,UV).g;
	NORMAL_MAP=texture(normal_tex,UV).rgb;
	NORMAL_MAP_DEPTH=relief;
	SPECULAR=.32;
	if(part==1 || part==5){
		c*=vec3(.94,1.12,.92);
		r=clamp(r,.4,.74);
		SPECULAR=.39;
	} else if(part==2) {
		r=.68;
	} else if(part==4) {
		r=.24;
		SPECULAR=.71;
	}
	float rim=pow(1.-max(dot(normalize(NORMAL),VIEW),0.),3.);
	vec3 power=vec3(.2,1.,.025);
	vec3 glow=power*gamma_state.y*(.12+rim*1.5);
	if(part==1 || part==5){
		if(part==5 && !FRONT_FACING){
			// The lips open onto the reverse of the skinned cheek.
			c=vec3(.019,.004,.005);
			SPECULAR=.015;
			glow=vec3(0.);
		} else {
			float strength=part==5 ? .24 : 1.;
			glow+=power*rim*strength*(.028+.14*gamma_state.z+.18*gamma_state.w)+c*.09;
		}
	} else if(part==3) {
		glow+=power*(.42+1.05*gamma_state.z+.56*gamma_state.w);
	}
	if(gamma_state.x>0.){
		vec3 cell=point*vec3(7.,16.,9.);
		float grain_a=grain(floor(cell*.45));
		float grain_b=grain(floor(cell*2.));
		float value=.56*grain_a+.28*grain_b+.16*grain(floor(cell*6.));
		float edge=value-gamma_state.x*1.15;
		if(edge<0.)discard;
		glow+=vec3(1.,.021,.057)*(1.-smoothstep(.01,.19,edge))*6.;
	}
	ALBEDO=c;
	ROUGHNESS=r;
	EMISSION=glow;
}
