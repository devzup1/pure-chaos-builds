shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 tint : source_color = vec3(.06,1.,.26);
uniform float opacity = .14;
uniform float frequency = 28.;
uniform bool nova = false;
void fragment(){
	float rim=pow(clamp(1.-abs(dot(normalize(NORMAL),normalize(VIEW))),0.,1.),2.);
	float line=smoothstep(.955,1.,cos(UV.y*frequency*6.283185-TIME*3.));
	float band=pow(.5+.5*sin(UV.y*24.-TIME*2.2),6.);
	ALBEDO=tint*(1.2+rim*2.+line*.9);
	ALPHA=min(.68,opacity*(.62+band+rim*3.+line*.52));
	if(nova){
		ALBEDO=tint*(1.3+band*.62)+vec3(.36,.85,.38)*rim;
		ALPHA=opacity;
	}
}
