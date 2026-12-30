shader_type spatial;
render_mode unshaded,cull_back,depth_draw_never,blend_mix,shadows_disabled;
uniform float seed=0.;
uniform float power=1.;
uniform int mode=4;
uniform vec3 aura:source_color=vec3(1.,.06,.15);
varying vec3 local;
void vertex(){local=VERTEX*2.;}
#include "res://shaders/fx_noise.gdshaderinc"
void fragment(){
	float a=TIME*.32+seed;
	vec3 p=local*1.85+vec3(a*.25,a*.083,-a*.43);
	float f=.58*flow_noise(p)+.25*flow_noise(p*2.65)+.12*flow_noise(p*6.0)+.05*flow_noise(p*14.);
	float face=clamp(dot(VIEW,NORMAL),0.,1.);
	float line=pow(max(0.,1.-abs(f-.54)*10.),4.);
	if(mode==4){
		float flash=pow(max(0.,sin(a*20.8)),13.);
		vec3 color=mix(vec3(.016,.007,.039),vec3(.37,.015,.068),smoothstep(.29,.76,f));
		ALBEDO=color + aura*(line*(.2+flash*2.)+.67*pow(f,2.6)) + vec3(.045,.03,.075)*(1.-face);
		ALPHA=clamp(power,0.,1.)*smoothstep(.01,.59,face)*smoothstep(.18,.6,f);
	}else{
		float ring=pow(1.-face,2.2);
		ALBEDO=vec3(.012,.004,.031)+aura*(ring*5.+line*.22*face);
		ALPHA=power;
	}
}
