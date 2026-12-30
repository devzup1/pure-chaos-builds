shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform int detail=2;
varying vec2 uv;
varying flat float strength;
void vertex(){
	vec4 d=INSTANCE_CUSTOM;
	vec2 p=VERTEX.xy;
	uv=p;
	float t=TIME*(.34+d.b*.51)+d.r*43.;
	float u=fract(t);
	float cycle=fract(sin(floor(t)*3.82+d.r*332.2)*918.52);
	float drift=u*(.12+.55*d.b)+.062*sin(u*8.+d.b*55.);
	vec2 off=vec2(drift+.72*(cycle-.5),.2+u*(.53+d.g*1.16))*d.a/.06;
	p.x+=p.y*.5;
	VERTEX.xy=p+off/vec2(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz));
	strength=smoothstep(.0,.1,u)*(1.-smoothstep(.51,1.,u))*(.53+.44*sin(t*26.));
	if(detail==0)strength*=.25;
}
void fragment(){
	ALBEDO=vec3(5.2,1.05,.064)*strength;
	ALPHA=max(0.,1.-dot(uv,uv)*4.);
}
