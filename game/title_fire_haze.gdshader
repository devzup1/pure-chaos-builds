shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform int detail=2;
varying vec2 uv;
varying flat float strength;
void vertex(){
	uv=VERTEX.xy;
	vec4 d=INSTANCE_CUSTOM;
	float a=TIME*(.66+.45*d.b);
	float phase=d.r*111.4;
	strength=d.g*(1.-d.a*.7)*(.9+.115*sin(phase+3.1*a)+.081*sin(phase*1.8+5.7*a));
}
void fragment(){
	float r=dot(uv,uv);
	float falloff=max(0.,exp2(-31.*r)-.005);
	ALBEDO=vec3(.49,.042,.0015)*strength;
	ALPHA=falloff;
}
