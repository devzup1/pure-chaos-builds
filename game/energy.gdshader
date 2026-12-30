shader_type spatial;
render_mode unshaded, fog_disabled,blend_add,cull_back,depth_draw_never,shadows_disabled;
uniform vec3 aura:source_color=vec3(1.,.045,.194);
uniform float power=1.0;
uniform int mode=0;
uniform float seed=0.;
#include "res://shaders/fx_noise.gdshaderinc"
varying vec3 p;
void vertex(){p=VERTEX;}
void fragment(){
 float face=clamp(abs(dot(NORMAL,VIEW)),0.,1.);
 float rim=(1.-face)*(1.-face);
 // shock spheres are a bright edge around nothing: skip the middle, which also saves the noise
 if(mode>=2&&rim<.03){discard;}
 float t=TIME*1.33+seed;
 vec3 q=p*4.;
 // Fold the noise through itself: the filaments curl and braid instead of drifting past.
 vec3 fold=vec3(flow_noise(q+vec3(0.,-t*.7,0.)),flow_noise(q.yzx+vec3(5.2,t*.5,1.3)),flow_noise(q.zxy+vec3(1.7,9.2,-t*.6)))-.5;
 vec3 w=q+fold*2.6+vec3(t*.3,-t,.2*t);
 float a=flow_noise(w)*.62+flow_noise(w*2.7)*.27+flow_noise(w*6.)*.11;
 float vein=pow(clamp(1.-abs(a-.5)*8.,0.,1.),4.);
 float thread=pow(clamp(1.-abs(flow_noise(w*1.9+7.)-.5)*11.,0.,1.),3.);
 float v=.1;
 float white=0.;
 float alpha=clamp(power,0.,1.);
 if(mode==0){v=.006+rim*rim*.95+.2*vein*(.35+rim)+.11*thread*(.2+rim)+smoothstep(.46,.85,a)*.05;white=vein*rim*.24;}
 // A burning core that thins out before its silhouette, so it never reads as a hard ball.
 if(mode==1){float body=smoothstep(.02,.62,face);v=body*(.5+1.35*vein+.8*thread+.8*a);white=pow(face,5.)*(.62+.6*a)+vein*body*.3;alpha*=body;}
 if(mode==2){v=rim*rim*(.4+1.6*vein+.9*thread+.6*a);white=vein*rim*rim*.35;}
 if(mode==3){v=rim*rim*(.3+.8*vein+.5*thread);white=thread*rim*rim*.12;}
 vec3 deep=mix(aura*vec3(.62,.8,1.25),aura,clamp(a*1.5,0.,1.));
 ALBEDO=(deep*v+vec3(1.,.66,.55)*white)*1.8;
 ALPHA=alpha;
}
