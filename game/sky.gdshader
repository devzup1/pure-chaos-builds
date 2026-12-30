shader_type sky;
uniform vec3 sunlight=vec3(.23,.21,-.94);
uniform vec3 top_color:source_color=vec3(.13,.2,.47);
uniform vec3 mid_color:source_color=vec3(.72,.54,.62);
uniform vec3 horizon:source_color=vec3(1.,.71,.5);
uniform vec3 ground:source_color=vec3(.5,.46,.42);
uniform float blood_moon=0.;
uniform float day=1.;
uniform float drift=0.0;
uniform float cover=0.; // how much of the sky is shut
uniform vec3 grey:source_color=vec3(.6);
float hash(vec2 p){ vec3 q=fract(vec3(p.xyx)*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z); }
float noise(vec2 p){
 vec2 i=floor(p),u=fract(p);u=u*u*(3.-2.*u);
 return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),u.x),u.y);
}
void sky(){
 vec3 d=EYEDIR;
 float y=max(0.,d.y);
 float sun=max(dot(d,sunlight),0.);
 vec3 c=mix(horizon,mid_color,smoothstep(0.,.32,y));
 c=mix(c,top_color,pow(smoothstep(.08,.92,y),.66));
 vec2 p=d.xz/(y+.12)*vec2(1.25,2.25);
 p.x+=drift;
 float f=.53*noise(p)+.27*noise(p*2.2)+.14*noise(p*5.)+.06*noise(p*12.);
 float open=1.-cover;
 float k=smoothstep(.49-.72*cover,.73-.5*cover,f)*smoothstep(.02,.2-.16*cover,y);
 vec3 cloud=mix(mid_color*.55,horizon*1.6,smoothstep(.72,.52,f));
 // a closed sky: heavy undersides, thinner and lighter between them
 cloud=mix(cloud,grey*mix(1.3,.52,smoothstep(.3,.72,f))*mix(1.,.82,smoothstep(.1,.9,y)),cover);
 c=mix(c,cloud,k*mix(.75,1.,cover));
 sun*=1.-.35*cover*k;
 c+=vec3(1.,.6,.3)*pow(sun,9.)*.42*day*mix(1.,.25,cover);
 c+=vec3(1.,.75,.5)*pow(sun,110.)*1.4*day*open*open;
 c+=vec3(12.,8.,4.)*smoothstep(.99973,.99993,sun)*day*open*open*smoothstep(-.004,.004,d.y);
 float star=hash(floor(d.xz/(y+.18)*430.));
 c+=smoothstep(.9992,1.,star)*smoothstep(.1,.48,y)*(1.-day)*open*(1.-k);
 // light bounced up from the streets, so undersides and shade are not lit like open sky
 if(AT_CUBEMAP_PASS) c=mix(c,ground*.55,smoothstep(.0,-.12,d.y));
 if(blood_moon>0.0){
  float line=pow(max(0.,1.-abs(f-.54)*14.),3.);
  vec3 red=mix(vec3(.42,.005,.029),vec3(.025,.001,.019),smoothstep(.08,.65,y));
  red+=vec3(.76,.023,.035)*(.82*k+.24*line+.5*pow(sun,14.));
  red+=vec3(3.,.19,.025)*smoothstep(.998,.9998,sun);
  c=mix(c,red,blood_moon*(AT_CUBEMAP_PASS?smoothstep(-.105,.025,d.y):1.));
 }
 COLOR=c;
}
