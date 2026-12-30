shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;

uniform float clock_s = 0.0;
uniform float polarity = 1.0;
float hash(vec2 p){
	vec3 t = fract(vec3(p.xyx)*vec3(.1031,.11369,.13787));
	t += dot(t,t.yzx+19.19);
	return fract((t.x+t.y)*t.z);
}
float noise(vec2 p){
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
}
vec2 spin(vec2 p,float a){
	vec2 s=vec2(cos(a),sin(a));
	return mat2(s,vec2(-s.y,s.x))*p;
}
void fragment(){
	vec2 p = (UV-.5)*2.;
	float r = length(p);
	if(r >= .99) discard;
	float t = clock_s*polarity;
	// Swirling filaments and two speckle fields at different apparent depths.
	vec2 q = spin(p,4.7*r-t*.61);
	float cloud = noise(q*4.+t*.21);
	cloud += noise(spin(q,cloud*.6)*10.-t*.37)*.41;
	float stream = noise(spin(q,4.*r-cloud*.63)*21.+t*.46);
	float lip = r-.689+.046*(cloud-.65)+.015*(stream-.5);
	float threads = pow(.5+.5*sin(80.*r+cloud*11.+9.*t+stream*3.),5.);
	float corona = exp(-abs(lip)*12.)*(.53+cloud+threads*.85);
	float core = exp(-abs(lip)*114.);
	float stars = 0.;
	for(int j=0;j<2;j++){
		vec2 st=spin(p,t*(float(j)*.11-.066))*(42.+float(j)*26.)/(.81+r);
		vec2 i=floor(st);
		float d=length(fract(st)-.5);
		stars+=smoothstep(.985,1.,hash(i+3.))*(1.-smoothstep(.0,.19,d));
	}
	vec3 tint=mix(vec3(.48,.012,1.),vec3(1.,.012,.086),.5+.5*polarity);
	vec3 void_color=vec3(.014,.001,.036)+vec3(.18,.011,.29)*pow(cloud,3.)*(.4+r);
	ALBEDO=void_color+stars*vec3(1.95,1.49,2.);
	ALBEDO+=tint*corona*1.44+core*vec3(2.8,1.1,.94)+tint*threads*cloud*.25;
	ALPHA=(1.-smoothstep(.71,.98,r))*smoothstep(.24,.94,length(VERTEX));
}
