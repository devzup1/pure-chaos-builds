shader_type spatial;
render_mode unshaded, fog_disabled,blend_add,cull_disabled,depth_draw_never,shadows_disabled;
#include "res://shaders/slip.gdshaderinc"
varying vec4 c;
void vertex(){
 c=COLOR;
 mat4 m=MODELVIEW_MATRIX;
 m[0].xyz=vec3(length(MODEL_MATRIX[0].xyz),0.,0.);
 m[1].xyz=vec3(0.,length(MODEL_MATRIX[1].xyz),0.);
 m[2].xyz=vec3(0.,0.,1.);
 m[3].xyz+=mat3(VIEW_MATRIX)*carried(MODEL_MATRIX[3].xyz);
 MODELVIEW_MATRIX=m;
}
void fragment(){
 vec2 p=abs(UV*2.-1.);
 float r=length(p);
 if(r>=1.0){discard;}
 float v=1.19*pow(max(0.,1.-r),4.)+3.7*exp(-r*26.)+1.23*exp(-p.y*63.-p.x*7.);
 ALBEDO=c.rgb*v*.88;
 ALPHA=c.a*(1.0-smoothstep(.68,1.0,r));
}
