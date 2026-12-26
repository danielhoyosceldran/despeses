// Path tracer of the canut figures. See render.py.
precision highp float; precision highp int;
uniform sampler2D prev; uniform vec2 res; uniform float frame; uniform float viewH; uniform vec3 camP, camT;
out vec4 o;
uint st; uint pcg(){st=st*747796405u+2891336453u;uint w=((st>>((st>>28u)+4u))^st)*277803737u;return (w>>22u)^w;}
float rnd(){return float(pcg())/4294967296.;}
mat2 R(float a){float c=cos(a),s=sin(a);return mat2(c,-s,s,c);}
float smin(float a,float b,float k){float h=max(k-abs(a-b),0.)/k;return min(a,b)-h*h*k*.25;}
float smax(float a,float b,float k){return -smin(-a,-b,k);}
float rb(vec2 p,vec2 b,float r){vec2 q=abs(p)-b+r;return length(max(q,0.))+min(max(q.x,q.y),0.)-r;}
// coin lying flat: rim, sunk face, a little tube struck on it, milled edge
float coin(vec3 p,float r,float h){
  float l=length(p.xz);if(l>r+.3||abs(p.y)>h+.3)return length(vec2(max(l-r,0.),max(abs(p.y)-h,0.)));
  float a=atan(p.z,p.x);vec2 q=vec2(l,abs(p.y));
  float d=rb(q,vec2(r+.006*cos(a*64.)*smoothstep(h*.8,h*.4,q.y),h),h*.42);
  d=smax(d,-rb(q-vec2(0,h),vec2(r*.8,h*.3),h*.12),h*.18);
  vec2 f=R(.6)*p.xz;f.y-=clamp(f.y,-r*.3,r*.3);float pill=abs(length(f)-r*.2)-r*.055;
  return smin(d,max(pill,q.y-h*.98)+.004,h*.12)*.85;}
// smooth token, softly dished
float token(vec3 p,float r,float h){vec2 q=vec2(length(p.xz),abs(p.y));return smax(rb(q,vec2(r,h),h*.8),-(length(q-vec2(0,h+r*1.9))-r*1.96),h*.5);}
float tube(vec3 p,float ri,float ro,float H,float lip){vec2 q=vec2(length(p.xz),p.y);float w=(ro-ri)*.5;
  float d=rb(q-vec2(ri+w,H*.5),vec2(w,H*.5),w*.98);
  d=smin(d,rb(q-vec2(0,w*1.3),vec2(ro-.02,w*1.3),w*.9),w*1.2);
  d=smin(d,length((q-vec2(ri+w*1.15,H-w*1.1))*vec2(1,1.0))-w*lip,w*1.4);return d;}
float ring(vec3 p,float r,float y,float hh){vec2 q=vec2(length(p.xz),p.y-y);return rb(q-vec2(r,0),vec2(.045,hh),.035);}
// materials: 0 none 2 gold 3 green 4 coral 7 cream
vec2 U(vec2 a,float d,float m){return d<a.x?vec2(d,m):a;}
vec3 rot(vec3 p,float ax,float ay,float az){p.xz=R(ay)*p.xz;p.xy=R(az)*p.xy;p.yz=R(ax)*p.yz;return p;}
vec2 map(vec3 p){vec2 r=vec2(1e3,0);
#if SCENE==1
  vec3 q=p-vec3(-.75,0,0);r=U(r,tube(q,.70,.88,2.95,1.25),3.);r=U(r,ring(q,.88,2.42,.10),2.);r=U(r,ring(q,.88,2.16,.035),2.);
  r=U(r,token(p-vec3(1.05,.13,.55),.62,.13),4.);r=U(r,token(p-vec3(1.12,.39,.50),.62,.13),7.);
  r=U(r,coin(p-vec3(1.02,.62,.56),.58,.10),2.);
  r=U(r,coin(rot(p-vec3(1.72,.56,-.55),1.32,.45,.0),.56,.10),2.);
  r=U(r,length(p-vec3(-2.05,.33,.75))-.33,7.);
  r=U(r,coin(rot(p-vec3(-.42,3.72,.1),.62,.2,.55),.50,.09),2.);
#elif SCENE==2
  vec3 q=p-vec3(1.75,1.0,-.9),ax=normalize(vec3(-1.,0,.62)),bx=vec3(0,1,0),cx=cross(bx,ax);q=vec3(dot(q,bx),dot(q,ax),dot(q,cx));
  r=U(r,tube(q,.74,.92,2.9,1.25),3.);r=U(r,ring(q,.92,2.36,.10),2.);r=U(r,ring(q,.92,2.10,.035),2.);
  r=U(r,coin(rot(p-vec3(-1.95,.50,.55),1.5708,.75,.0),.50,.09),2.);
#endif
  return r;}
vec3 nrm(vec3 p){vec2 e=vec2(.0012,-.0012);return normalize(e.xyy*map(p+e.xyy).x+e.yyx*map(p+e.yyx).x+e.yxy*map(p+e.yxy).x+e.xxx*map(p+e.xxx).x);}
vec3 env(vec3 d){
  vec3 c=mix(vec3(.20,.19,.18),vec3(.95,.97,1.),smoothstep(-.5,.8,d.y))*.62;
  vec3 k=normalize(vec3(-.62,.78,.52)),u=normalize(cross(k,vec3(0,1,0))),v=cross(u,k);float z=dot(d,k);
  if(z>0.){vec2 s=vec2(dot(d,u),dot(d,v))/z;c+=vec3(1.,.97,.92)*7.5*smoothstep(.62,.50,abs(s.x))*smoothstep(.46,.36,abs(s.y));}
  k=normalize(vec3(.95,.25,.18));u=normalize(cross(k,vec3(0,1,0)));v=cross(u,k);z=dot(d,k);
  if(z>0.){vec2 s=vec2(dot(d,u),dot(d,v))/z;c+=vec3(.9,.96,1.)*3.6*smoothstep(.20,.13,abs(s.x))*smoothstep(1.2,.9,abs(s.y));}
  c*=1.-.6*smoothstep(.25,.05,abs(d.x-.35))*smoothstep(.5,.1,abs(d.y-.1));return c;}
vec3 cosd(vec3 n){float a=6.28318*rnd(),z=rnd()*2.-1.;return normalize(n*1.0001+vec3(sqrt(1.-z*z)*cos(a),sqrt(1.-z*z)*sin(a),z));}
vec3 sph(){float a=6.28318*rnd(),z=rnd()*2.-1.;return vec3(sqrt(1.-z*z)*cos(a),sqrt(1.-z*z)*sin(a),z)*pow(rnd(),.333);}
float march(vec3 ro,vec3 rd,out float m){float t=0.;m=0.;for(int i=0;i<150;i++){vec2 h=map(ro+rd*t);float d=h.x;if(d<.0006){m=h.y;return t;}t+=d*.92;if(t>16.)break;}return -1.;}
void main(){st=uint(gl_FragCoord.x)*1973u+uint(gl_FragCoord.y)*9277u+uint(frame)*26699u+7u;for(int i=0;i<4;i++)pcg();
 vec4 sum=vec4(0);
 for(int s=0;s<SPP;s++){
  vec2 uv=((gl_FragCoord.xy+vec2(rnd(),rnd()))/res-.5)*vec2(res.x/res.y,1.)*viewH;
  vec3 f=normalize(camT-camP),rt=normalize(cross(f,vec3(0,1,0))),up=cross(rt,f);
  float D=length(camT-camP);vec3 ro=camP,rd=normalize(f*D+rt*uv.x+up*uv.y);
  vec3 th=vec3(1),L=vec3(0);float alpha=1.;bool pass=true,ended=false;
  for(int b=0;b<9;b++){
   float m;float t=march(ro,rd,m);
   float tf=1e9;
   if(rd.y<0.)tf=-ro.y/rd.y;if(tf<0.)tf=1e9;
   if(t<0.||tf<t){
     if(tf<1e8){ if(pass){ // shadow catcher
        vec3 p=ro+rd*tf+vec3(0,.002,0);float mm;vec3 k=normalize(normalize(vec3(-.62,.78,.52))+sph()*.42);
        float oc=march(p,k,mm)>0.?1.:0.,ao=march(p,cosd(vec3(0,1,0)),mm)>0.?1.:0.;vec2 e=abs(gl_FragCoord.xy/res-.5)*2.;alpha=max(oc*.30+ao*.42-.02,0.)*smoothstep(1.,.72,e.x)*smoothstep(1.,.80,e.y);L=vec3(.012,.02,.018)*alpha;}
       else L+=th*vec3(.80,.79,.76)*.75;}
     else if(pass){alpha=1.-dot(th,vec3(.3333));L=vec3(1.5)*alpha;}
     else L+=th*env(rd);
     ended=true;break;}
   vec3 p=ro+rd*t,n=nrm(p);if(dot(n,rd)>0.)n=normalize(n-rd*dot(n,rd)*1.01);
   float c=clamp(-dot(n,rd),0.,1.),F=.04+.96*pow(1.-c,5.);
   pass=false;
   if(m<2.5&&m>1.5){vec3 g=vec3(1.0,.66,.23)*1.16;th*=g+(1.-g)*pow(1.-c,5.);rd=normalize(reflect(rd,n)+sph()*.17);if(dot(rd,n)<0.)rd=reflect(rd,n);ro=p+n*.003;continue;}
   if(rnd()<F){rd=normalize(reflect(rd,n)+sph()*.07);ro=p+n*.003;continue;}
   vec3 a=m<3.5?vec3(.018,.175,.085):m<4.5?vec3(.78,.125,.055):vec3(.88,.80,.66);
   th*=a;rd=cosd(n);ro=p+n*.003;
   if(b>3){float q=max(th.x,max(th.y,th.z));if(rnd()>q)break;th/=q;}
  }
  if(!ended&&pass)alpha=1.-dot(th,vec3(.3333));L=min(L,vec3(7.));sum+=vec4(L,alpha);}
 o=texture(prev,gl_FragCoord.xy/res)+sum/float(SPP);}
