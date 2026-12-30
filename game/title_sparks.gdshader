shader_type spatial;
render_mode blend_add, unshaded, fog_disabled, cull_disabled, depth_draw_never;
varying float hot;
void vertex(){
	float t=fract(TIME*INSTANCE_CUSTOM.x+INSTANCE_CUSTOM.y);
	float seed=INSTANCE_CUSTOM.z;
	vec3 p=vec3(0.,t*3.7,0.);
	p.x=-t*.84+sin(seed+t*6.5)*.14+sin(2.*seed+t*14.)*.076;
	p.z=cos(t*4.+seed)*.21;
	float k=.55+.45*sin(seed+25.*t);
	float size=INSTANCE_CUSTOM.w;
	VERTEX.xy*=vec2(size,size*(1.8+1.9*k));
	VERTEX.x-=VERTEX.y*(.31+.43*sin(seed+8.*t));
	VERTEX+=p;
	hot=smoothstep(.06,.28,t)*(1.-smoothstep(.65,.94,t))*(.15+k*.87);
}
void fragment(){
	float d=length(UV-.5)*2.;
	ALBEDO=vec3(4.6,1.12,.14);
	ALPHA=pow(max(0.,1.-d),1.4)*hot;
}
