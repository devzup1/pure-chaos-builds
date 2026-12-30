// Scarlet eclipse. The limb is evaluated at the depth of the focus point.
// A continuous polar field gives the plasma a flowing, seam-free edge.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;
uniform float age_s = 0.;
uniform float strength = 0.;
uniform bool detail = true;
varying vec2 disc;
float h(vec2 p) {
	vec3 v=fract(p.xyx*vec3(.1031,.1030,.0973));
	v+=dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float noise2(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+1.),f.x),f.y);
}
float cloud(vec2 p) {
	mat2 m=mat2(vec2(1.71,1.13),vec2(-1.13,1.71));
	float v=.54*noise2(p);
	p=m*p+3.17;
	v+=.265*noise2(p);
	p=m*p+3.17;
	v+=.134*noise2(p);
	if(detail)v+=.061*noise2(m*p);
	return v;
}
mat2 turn(float a){
	float c=cos(a),s=sin(a);
	return mat2(vec2(c,s),vec2(-s,c));
}
void vertex() {
	disc=VERTEX.xy;
	vec3 center=(VIEW_MATRIX*MODEL_MATRIX[3]).xyz;
	VERTEX=center+vec3(disc*length(MODEL_MATRIX[0].xyz),0.);
	MODELVIEW_MATRIX=mat4(1.);
}
void fragment(){
	vec2 p=disc;
	float r=length(p);
	float aa=max(.002,fwidth(r));
	if(r>2.2 || strength<.005) discard;
	float t=age_s;
	vec2 radial=p/max(.001,r);
	float d=r-1.;
	vec2 q=turn(t*.157+max(0.,d)*.78)*radial;
	float heat=cloud(q*4.8-vec2(d*2.2,.45*t));
	float plasma=cloud(q*12.5+vec2(heat*3.-.85*t,d*5.-.53*t));
	float filament=noise2(q*42.+heat*7.-.9*t);
	float flare=.31+1.46*heat*plasma;
	float puff=max(.0,d+.07-plasma*.16);
	float arcs=exp(-puff*(8.+7.*(1.-heat)))*flare;
	float flame=exp(-puff*5.7)*smoothstep(.23,.84,plasma*.69+heat*.42+filament*.21);
	float side=dot(radial,vec2(.8,.6));
	float crescent=pow(max(.0,.52+.48*side),4.);
	float offset=d-.024*(filament-.5)-.042*(plasma-.47);
	float thread=exp(-abs(offset)/(.009+aa+.027*crescent));
	float edge=exp(-abs(d)/(.014+aa+.089*crescent));
	float halo=exp(-max(0.,d)*2.8);
	vec3 ruby=vec3(1.17,.004,.042);
	vec3 aura=ruby*(3.3*arcs+1.85*flame+.31*halo);
	aura+=vec3(2.3,.15,.018)*arcs*arcs+vec3(1.8,.028,.11)*filament*flame;
	// Deep umbra with a faint red penumbra and a moving star field.
	vec2 sky=turn(-.033*t)*p;
	vec2 cells=sky*31.;
	float point=length(fract(cells)-.5);
	float star=step(.968,h(floor(cells)))*(1.-smoothstep(.015,.082+aa*7.,point));
	vec3 umbra=vec3(.009,.001,.016)+vec3(.051,.002,.026)*heat*heat*smoothstep(.02,.79,r);
	umbra+=vec3(.34,.15,.088)*star+vec3(.28,.001,.015)*pow(min(1.,r),8.);
	float outside=smoothstep(-aa*1.5,aa*1.5,offset);
	vec3 c=mix(umbra,aura,outside);
	c+=vec3(2.61,.34,.071)*edge+vec3(3.02,1.34,.64)*thread*(.48+crescent);
	// A thin, tilted band of hot dust sweeps across the obscured sun.
	vec2 plane=turn(-.26)*p;
	float bend=pow(max(0.,1.-plane.x*plane.x*.32),.65);
	float curve=plane.y+.21*bend;
	float gap=abs(curve);
	float extent=1.-smoothstep(1.29,2.02,abs(plane.x));
	float waves=.46+.54*noise2(vec2(plane.x*2.95+t*2.4,curve*76.-t*.39));
	float band=extent*waves*(exp(-gap/(.008+aa))*1.82+.46*exp(-gap*22.));
	band+=extent*exp(-abs(curve-.051)/(.004+aa))*.43*waves;
	c+=vec3(2.96,.42,.086)*band;
	// Hot point on the limb. Use bounded spikes instead of a lens overlay.
	vec2 v=p-vec2(.8,.6);
	float glint=exp(-length(v)*13.)+.36*exp(-abs(v.x)*4.-abs(v.y)*118.);
	c+=vec3(4.2,2.1,.84)*glint*(.75+.25*cos(t*4.46));
	float coverage=1.-smoothstep(1.,1.16,r);
	float fade=1.-smoothstep(1.86,2.2,r);
	float opacity=clamp(coverage+halo*.48+1.9*(flame+arcs)+band*3.+glint,0.,1.);
	ALBEDO=c;
	ALPHA=opacity*fade*strength;
}
