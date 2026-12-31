shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,shadows_disabled,fog_disabled;
uniform float strength=1.0;
uniform float turn=0.;
uniform vec3 tint : source_color = vec3(.02,.98,.22);
float grain(vec2 p){
	return fract(sin(dot(p,vec2(41.89,63.35)))*43758.545);
}
float flow(vec2 p){
	vec2 a=floor(p);
	vec2 u=fract(p);
	u=u*u*(3.-2.*u);
	return mix(mix(grain(a),grain(a+vec2(1.,0.)),u.x),mix(grain(a+vec2(0.,1.)),grain(a+vec2(1.,1.)),u.x),u.y);
}
void fragment(){
	vec2 v=UV*2.-1.;
	float r=length(v);
	if(r>1.)discard;
	float a=atan(v.y,v.x);
	float t=turn;
	vec2 p=vec2(cos(a+t*.9),sin(a+t*.9))*(4.+r*6.);
	float w=flow(p+vec2(r*3.-t,t*.4));
	float h=flow(p*2.4+vec2(t*.8,-t*1.3));
	float band=.5+.5*cos(19.*a+13.*r+6.*w-t*4.);
	float edge=smoothstep(.53,.91,r)*(1.-smoothstep(.92,1.,r));
	float line=pow(band,9.)*edge;
	float core=exp(-abs(r-.87-.04*w)*46.);
	float value=pow(w*.7+h*.3,2.)*(.4+1.5*edge)+line*1.8+core*1.75;
	// Nothing to see on the other side: a flat, blank green.
	ALBEDO=mix(tint*.34, tint*value, smoothstep(.70,.95,r))+tint*(line*.6+core);
	ALPHA=strength*(1.-smoothstep(.96,1.,r));
}
