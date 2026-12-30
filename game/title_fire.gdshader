shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform int detail=2;
varying flat vec4 data;
varying vec2 uv;
void vertex(){
	data=INSTANCE_CUSTOM;
	uv=VERTEX.xy+vec2(0.,.365);
}

float field(vec2 p){
	vec2 i=floor(p);
	vec2 f=fract(p);
	f=f*f*(3.-2.*f);
	vec4 n=fract(mod(i.x+i.y*113.+vec4(0.,1.,113.,114.),4093.)*.1031);
	n*=n+33.33;
	n=fract(n*(n+n));
	vec2 a=mix(n.xz,n.yw,f.x);
	return mix(a.x,a.y,f.y);
}

void fragment(){
	float y=max(uv.y,0.);
	float seed=data.r*111.4;
	float t=TIME*(.73+.5*data.b);
	float breath=.9+.115*sin(seed+3.1*t)+.081*sin(seed*1.8+5.7*t);
	float x=uv.x-y*(.114+.064*sin(seed+t*1.85));
	vec2 p=vec2(11.4*x,6.35*y)+vec2(seed,-t*3.87);
	float warp=field(p*.48+vec2(.33*t,seed))-.5;
	p.x+=warp*(2.03+4.7*y);
	p.y+=.84*field(p*1.4+vec2(-.24*t,0.));
	float heat=.50*field(p)+.26*field(p*2.08+vec2(.42*t,-1.32*t))+.18*field(p*4.34+2.3);
	heat+=detail>0?.06*field(p*8.43+vec2(t,-2.*t)):.03;
	float density=.58+(heat-.5)*2.16-y*1.32/breath-x*x*3.06;
	density+=.28*warp+.15*sin(13.*x+t*1.15+seed);
	float base=smoothstep(-.135,.075,uv.y+warp*.135);
	float edge=(1.-smoothstep(.255,.493,abs(uv.x)))*(1.-smoothstep(.65,.858,y));
	float fire=smoothstep(-.10,.30,density)*base*edge;
	vec3 radiance=mix(vec3(.76,.021,.001),vec3(3.18,.297,.004),smoothstep(-.06,.54,density));
	radiance=mix(radiance,vec3(6.3,1.6,.112),smoothstep(.44,1.09,density));
	radiance+=vec3(1.8,1.1,.41)*smoothstep(1.02,1.32,density);
	ALBEDO=radiance*data.g*breath*(1.-.36*data.a);
	ALPHA=fire;
}
