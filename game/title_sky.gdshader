shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform float aspect = 1.77778;
uniform bool simple = false;
void vertex(){
	POSITION=vec4(VERTEX.xy,0.000005,1.);
}
float hash(vec2 p){
	vec3 q = fract(p.xyx*vec3(.1031,.1030,.0973));
	q+=dot(q,q.yzx+33.33);
	return fract((q.x + q.y)*q.z);
}
float field(vec2 p){
	vec2 c=floor(p), f=fract(p); f=f*f*(3.-2.*f);
	return mix(mix(hash(c),hash(c+vec2(1.,0.)),f.x),mix(hash(c+vec2(0.,1.)),hash(c+vec2(1.)),f.x),f.y);
}
float clouds(vec2 p){
	float sum=0.,amp=.5;
	for(int i=0;i<7;i++){
		sum+=amp*field(p);
		p=mat2(vec2(1.73,1.24),vec2(-1.24,1.73))*p+vec2(33.,91.);
		amp*=.51;
		if(simple && i==3)break;
	}
	return sum;
}
void fragment(){
	vec2 uv=SCREEN_UV;
	vec2 off=(uv-.5)*vec2(aspect,1.)*max(1.,1.77778/aspect)+vec2(.176,.368);
	float d=length(off);
	float age=TIME*.009;
	vec2 p=(uv-.5)*vec2(aspect,1.)*4.7+vec2(16.42-age,8.3);
	vec2 curl=vec2(field(p*1.85+age),field(p*2.6+1.5-age*.6));
	float billow=clouds(p+curl*.76);
	float wisp=clouds(p*2.5+vec2(age*1.4,0.)+billow*1.9);
	float veil=smoothstep(.29,.68,mix(billow,wisp,.34)+.11*uv.y-.19*exp(-d*11.));
	float surface=clouds(off*64.+.12);
	vec3 silver=vec3(.49,.69,1.);
	float rim=exp(-d*10.5)*(.35+.95*wisp);
	vec3 base=vec3(.005,.012,.035)+silver*(.031+.21*rim);
	vec3 moon=mix(vec3(.08,.11,.13),vec3(.85,.92,1.1),smoothstep(.31,.68,surface));
	base+=moon*(1.-smoothstep(.044,.0456,d));
	base+=silver*.15*exp(-abs(d-.044)*75.);
	vec3 clouds_lit=mix(vec3(.005,.008,.017),vec3(.047,.073,.110),wisp*wisp);
	clouds_lit+=silver*rim*(.13+.34*wisp);
	vec3 color=mix(base,clouds_lit,veil);
	float horizon=smoothstep(.15,.63,uv.y+.084*(billow-.5));
	color+=vec3(.21,.049,.021)*horizon*(.23+wisp*1.4);
	color+=vec3(.23,.078,.044)*smoothstep(.21,.65,uv.y)*pow(wisp,2.);
	ALBEDO=color*(1.-.29*smoothstep(.51,1.1,abs(off.x)));
}
