shader_type spatial;
render_mode unshaded, cull_disabled, depth_prepass_alpha, depth_draw_never;
uniform sampler2D pigment : source_color, filter_linear_mipmap, hint_default_white;
uniform float threshold=0.;
instance uniform float presence = 1.;
instance uniform float phase = 0.;
varying vec3 local;
void vertex(){
	local=VERTEX;
}
void fragment(){
	vec4 base=texture(pigment,UV);
	if(base.a<threshold) discard;
	float rim=pow(clamp(1.-abs(dot(VIEW,NORMAL)),0.,1.),2.15);
	float lum=dot(base.rgb,vec3(.24,.66,.1));
	float w=local.y*13.+phase;
	float light=sin(w+sin(local.x*9.+w*.2+phase)+cos(local.z*7.7+phase*.4));
	float filament=pow(.5+.5*light,7.);
	vec3 crimson=vec3(1.,.012,.146);
	vec3 lilac=vec3(.66,.195,1.);
	vec3 hue=mix(crimson,lilac,.5+.46*cos(w*.27+local.x*2.));
	ALBEDO=base.rgb*.64+vec3(.07,.001,.025);
	ALBEDO+=hue*(.064+lum*.49+rim*1.64+filament*.23)+vec3(.74,.27,.42)*rim;
	ALPHA=presence*clamp(.63+rim*.52+filament*.16,0.,1.)*smoothstep(.32,1.4,length(VERTEX));
}
