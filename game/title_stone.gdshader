shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
varying vec3 local;
varying vec3 face;
void vertex(){
	local=VERTEX;
	face=NORMAL;
}
float hash(vec3 p){
	p=fract(p*.1031);p+=dot(p,p.yzx+33.33);return fract((p.x+p.y)*p.z);
}
float n(vec3 p){
	vec3 f=fract(p),i=floor(p);
	f=f*f*(3.-2.*f);
	vec2 v=vec2(0.);
	for(int j=0;j<2;j++){
		vec3 t=i+vec3(0.,0.,float(j));
		v[j]=mix(mix(hash(t),hash(t+vec3(1,0,0)),f.x),mix(hash(t+vec3(0,1,0)),hash(t+vec3(1,1,0)),f.x),f.y);
	}
	return mix(v.x,v.y,f.z);
}
void fragment(){
	vec3 p=local*vec3(6.,12.,7.);
	p.y+=p.x*.32-p.z*.4;
	float strata=n(p)+n(p*3.3)*.39+n(p*9.2)*.19+n(p*24.)*.125;
	float fissure=smoothstep(.012,.061,abs(fract(strata*.98+local.x*.31)-.4));
	float pale=smoothstep(.45,1.12,strata);
	float orange=max(0.,dot(face,normalize(vec3(.88,.12,-.55))));
	float cool=max(0.,dot(face,normalize(vec3(-.04,1.,-.4))));
	float glint=(.8+.14*sin(TIME*3.3+local.x)+.06*sin(TIME*7.1+local.y));
	vec3 lit=vec3(.018,.014,.021)+cool*vec3(.135,.144,.18);
	lit+=vec3(.47,.092,.02)*orange*glint;
	lit*=mix(.14,1.,pale)*mix(.27,1.,fissure);
	vec2 contact=vec2(local.x,local.z);
	float boots=min(length((contact-vec2(.08,-.14))*vec2(4.5,10.)),length((contact-vec2(-.074,.14))*vec2(4.5,10.)));
	float shadow=(1.-.68*exp(-dot(local.xz*vec2(2.7,6.),local.xz*vec2(2.7,6.))))*(1.-.89*exp(-boots*boots));
	ALBEDO=lit*mix(1.,shadow,smoothstep(-.15,.005,local.y))*.43;
}
