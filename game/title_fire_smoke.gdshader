shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform int detail=2;
varying flat vec4 data;
varying vec2 uv;
void vertex(){
	uv=VERTEX.xy+vec2(.20,.48);
	data=INSTANCE_CUSTOM;
}

// Smooth lattice in three dimensions. The z slices of each pocket use the
// same field so its folds remain attached while travelling upward.
vec4 hash4(vec4 q){
	vec4 h=fract(mod(q,4093.)*.1031);
	h*=h+33.33;
	return fract(h*(h+h));
}
float gas(vec3 p){
	vec3 i=floor(p);
	vec3 f=fract(p);
	f=f*f*(3.-2.*f);
	vec4 key=dot(i,vec3(1.,67.,157.))+vec4(0.,1.,67.,68.);
	vec4 a=mix(hash4(key),hash4(key+157.),f.z);
	vec2 b=mix(a.xz,a.yw,f.x);
	return mix(b.x,b.y,f.y);
}

void fragment(){
	float y=uv.y;
	float primary=data.g;
	float clock=TIME*(.090+.048*data.b)*(1.5-.5*primary);
	float seed=71.*data.r;
	float wind=.31+.19*data.b;
	float x=uv.x-wind*y*(.46+.66*y)-.07*sin(seed+4.*clock-7.*y)*y;
	float width=.112+.193*smoothstep(0.,.59,y)+.033*sin(17.*y-clock*6.+seed)+.07*(1.-primary);
	float side=abs(x)/width;
	if(side>1.6){discard;}
	vec3 p=vec3(x*6.3+seed,y*8.4-clock*6.7,clock*1.21);
	float swirl=gas(p*.57+vec3(-.53*clock,seed,2.3))-.5;
	p.xy+=vec2(1.76*swirl,.92*swirl);
	float v=.55*gas(p)+.27*gas(p*2.24+vec3(.27*clock,-clock,2.1))+.12*gas(p*5.2);
	v+=detail>1?.06*gas(p*11.):.03;
	float density=(v-.47)*2.24+.68-side*side*.59;
	float fade=smoothstep(-.02,.10,y)*(1.-smoothstep(.65,.985,y));
	fade*=1.-smoothstep(.38,.5,abs(uv.x-.20));
	float mass=0.;
	float scatter=0.;
	if(primary>.5 && detail>0){
		// Integrate the nearer clouds in depth, compositing the volume from
		// the front. Shadow the far folds with soot from the nearer ones.
		int count=detail+2;
		for(int i=0;i<5;i++){
			if(i>=count){break;}
			float z=((float(i)+.5)/float(count))*2.-1.;
			vec3 q=p+vec3(.49*z,swirl*z,1.64*z);
			float n=.69*gas(q)+.31*gas(q*2.31+vec3(4.,-clock,.3));
			float pocket=smoothstep(.05,.78,density+(n-.5)*1.27-z*z*.63);
			float opacity=1.-exp2(-pocket*6.5/float(count));
			float weight=(1.-mass)*opacity;
			mass+=weight;
			scatter+=weight*(.91-.78*n-.16*z);
		}
		scatter/=max(mass,.0001);
	}else{
		mass=smoothstep(.05,.8,density);
		scatter=.93-v;
	}
	float rim=clamp(-.36+1.09*scatter+.24*side+.76*(.5-v),0.,1.);
	vec3 cold=mix(vec3(.0024,.0025,.0045),vec3(.067,.081,.112),rim*rim);
	// Ember glow catches the undersides of the curls before the soot
	// becomes almost black, with a cool moonlit edge at the top.
	float fire=exp2(-y*(5.4+6.3*primary))*(.33+max(0.,scatter))*(.85+.15*sin(clock*21.+seed));
	vec3 lit=cold+vec3(.78,.083,.007)*fire*(.23+rim*2.);
	ALBEDO=mix(lit,vec3(.029,.026,.030),data.a*.38);
	ALPHA=clamp(mass*fade*(.76+.24*primary)*(1.-.32*data.a),0.,1.);
}
