#include <metal_stdlib>
using namespace metal;
struct U { float2 res; float time; float spp; float idx; float pad; };
static float h1(float2 p){ p=fract(p*float2(123.34,456.21)); p+=dot(p,p+45.32); return fract(p.x*p.y); }
static float h3(float3 p){ p=fract(p*float3(.1031,.1030,.0973)); p+=dot(p,p.yxz+33.33); return fract((p.x+p.y)*p.z); }
static float3 nd(float2 x){ // value noise + derivatives
  float2 i=floor(x), f=fract(x); float2 u=f*f*f*(f*(f*6-15)+10), du=30*f*f*(f*(f-2)+1);
  float a=h1(i),b=h1(i+float2(1,0)),c=h1(i+float2(0,1)),d=h1(i+1);
  return float3(a+(b-a)*u.x+(c-a)*u.y+(a-b-c+d)*u.x*u.y, du*(float2(b-a,c-a)+(a-b-c+d)*u.yx)); }
static float n2(float2 x){ return nd(x).x; }
static float n3(float3 x){ float3 i=floor(x),f=fract(x); f=f*f*(3-2*f);
  return mix(mix(mix(h3(i),h3(i+float3(1,0,0)),f.x),mix(h3(i+float3(0,1,0)),h3(i+float3(1,1,0)),f.x),f.y),
             mix(mix(h3(i+float3(0,0,1)),h3(i+float3(1,0,1)),f.x),mix(h3(i+float3(0,1,1)),h3(i+1),f.x),f.y),f.z); }
static float fbm(float2 p,int o){ float s=0,a=.5; for(int i=0;i<o;i++){ s+=a*n2(p); p=float2x2(1.6,1.2,-1.2,1.6)*p+3.1; a*=.5;} return s; }
static float3 aces(float3 x){ return clamp((x*(2.51*x+.03))/(x*(2.43*x+.59)+.14),0.,1.); }
static float3 grade(float3 x,float sat){ x=aces(x); x=pow(x,float3(1.22)); float l=dot(x,float3(.25,.65,.10)); return max(mix(float3(l),x,sat),0.); }
static float2 jit(uint2 g, constant U&u){ return float2(h1(float2(g)+u.idx*7.13+.5), h1(float2(g.yx)+u.idx*3.71+9.5)); }

// ---------------- mountain lake
static float terr(float2 p,int oct){
  float2 q=p*0.62+float2(4.2,1.3); float a=0,b=1; float2 d=0;
  for(int i=0;i<oct;i++){ float3 n=nd(q); d+=n.yz; a+=b*n.x/(1+dot(d,d)); b*=.5; q=float2x2(1.6,1.2,-1.2,1.6)*q; }
  float valley=smoothstep(2.2,8.5,p.y*0.8+(sqrt((p.x-.1)*(p.x-.1)+.10)-.12)*1.5);
  float2 k=(p-float2(.35,11.))*float2(.42,.34); float peak=exp(-dot(k,k)); float2 k2=(p-float2(-2.6,9.5))*float2(.6,.4); float pk2=exp(-dot(k2,k2));
  float h=a*(1.15*valley+peak*.62+pk2*.35)+peak*1.85+pk2*.75;
  float shore=smoothstep(1.9,3.1,p.y*0.8+(sqrt((p.x-.1)*(p.x-.1)+.10)-.12)*1.5+.25*sin(p.x*3.+p.y));
  return h*shore-.05*(1-shore)*2+shore*.02; }
static float3 sunL(){ return normalize(float3(-.75,.30,-.35)); }
static float3 skyL(float3 rd){ float t=clamp(rd.y,0.,1.);
  float3 c=mix(float3(.98,.62,.42),float3(.42,.52,.72),smoothstep(0.,.22,t)); c=mix(c,float3(.12,.24,.50),smoothstep(.15,.75,t));
  float2 q=rd.xz/(rd.y+.16)*float2(.55,1.5); float cl=smoothstep(.52,.80,fbm(q+2.,6));
  return mix(c,float3(1.,.66,.52),cl*.55*smoothstep(.02,.25,t)); }
static float marchL(float3 ro,float3 rd,float tm){ float t=.02; for(int i=0;i<900;i++){ float3 p=ro+rd*t; if(p.y>5.4&&rd.y>0) return -1; float d=p.y-terr(p.xz,9); if(d<.0009*t) return t; t+=max(d*.13,.0004*t); if(t>tm) return -1; } return t; }
static float3 shadeL(float3 p,float t,float3 rd){ float e=.0011*t+.0006;
  float3 n=normalize(float3(terr(p.xz-float2(e,0),13)-terr(p.xz+float2(e,0),13),2*e,terr(p.xz-float2(0,e),13)-terr(p.xz+float2(0,e),13)));
  float3 L=sunL(); float sh=1; float s=.03; for(int i=0;i<48;i++){ float3 q=p+L*s; float d=q.y-terr(q.xz,7); sh=min(sh,12*d/s); if(sh<0||s>7)break; s+=clamp(d,.03,.25);} sh=clamp(sh,0.,1.);
  float dif=clamp(dot(n,L),0.,1.)*sh;
  float r=fbm(p.xz*9,5); float3 rock=mix(float3(.11,.105,.12),float3(.27,.25,.26),r);
  float tree=smoothstep(.85,.35,p.y+.35*r)*smoothstep(.45,.72,n.y+.1); float tex=n2(p.xz*70)*.6+n2(p.xz*150)*.4;
  float3 al=mix(rock,mix(float3(.015,.035,.02),float3(.06,.09,.035),tex),tree);
  float snow=smoothstep(.85,1.45,p.y+.8*(fbm(p.xz*5,4)-.4))*smoothstep(.20,.46,n.y); al=mix(al,float3(.86,.88,.93),snow);
  float3 c=al*(dif*float3(4.2,2.25,1.25)+(.5+.5*n.y)*float3(.28,.40,.66)+clamp(-n.z,0.,1.)*float3(.16,.12,.11));
  float f=1-exp(-pow(t*.055,1.35)); float mist=exp(-p.y*7.)*(1-exp(-t*.13))*.75;
  c=mix(c,float3(.62,.56,.62),f*.75); return mix(c,float3(.92,.74,.66),mist); }
kernel void lake(device float4*o[[buffer(0)]],constant U&u[[buffer(1)]],uint2 g[[thread_position_in_grid]]){
  float2 uv=(2*(float2(g)+jit(g,u))-u.res)/u.res.y; uv.y=-uv.y;
  float3 ro=float3(0,.16,-.6), rd=normalize(float3(uv.x,uv.y+.30,2.15));
  float t=marchL(ro,rd,24); float tw=rd.y<0?-ro.y/rd.y:1e9; float3 c;
  if(tw<1e8&&(t<0||tw<t)){ float3 p=ro+rd*tw; float amp=.010*smoothstep(0.,.8,tw)/(1+tw*.5);
    float2 w=float2(fbm(p.xz*float2(7,26),4)-.47,fbm(p.xz*float2(9,30)+7,4)-.47)*amp*5;
    float3 n=normalize(float3(w.x,1,w.y)); float3 r=reflect(rd,n); r.y=abs(r.y); float tr=marchL(p+float3(0,.002,0),r,24);
    float3 rc=tr>0?shadeL(p+r*tr,tr+tw,r):skyL(r); float fr=.04+.96*pow(1-clamp(dot(n,-rd),0.,1.),4.);
    float3 bed=mix(float3(.02,.07,.08),float3(.10,.13,.10),fbm(p.xz*14,4))*exp(-tw*.7)+float3(.012,.035,.05);
    c=mix(bed,rc*.92,clamp(fr+.18,0.,1.)); float mist=(1-exp(-tw*.13))*.5; c=mix(c,float3(.92,.74,.66),mist*smoothstep(2.,5.,tw)); }
  else if(t>0) c=shadeL(ro+rd*t,t,rd); else c=skyL(rd);
  c=grade(c*.62,1.18); c*=1-.16*dot(uv*float2(1.1,.7),uv*float2(1.1,.7)); c=pow(c,2.2/2.2);
  o[g.y*uint(u.res.x)+g.x]+=float4(c,1); }

// ---------------- dunes
static float dune(float2 p){ float h=0;
  float2 q=p; q.x+=.9*fbm(p*.28+5,3)*2.2; q.y+=.8*fbm(p*.33,3);
  float a=q.x*.42+q.y*.30; float k=fract(a), am=.55+.75*n2(float2(floor(a)*3.7,q.y*.35)+2.);
  float pr=k<.68?pow(smoothstep(0.,1.,k/.68),1.15):1-smoothstep(0.,1.,(k-.68)/.32)*1.; pr=k<.68?(k/.68)*(k/.68)*(1.6-.6*k/.68):pow(1-(k-.68)/.32,1.35);
  h+=pr*am*.95; h+=.35*fbm(p*.55+9,3); return h; }
static float marchD(float3 ro,float3 rd){ float t=.05; for(int i=0;i<320;i++){ float3 p=ro+rd*t; float d=p.y-dune(p.xz); if(d<.0007*t) return t; if(p.y>3&&rd.y>0) return -1; t+=max(d*.3,.0007*t); if(t>45) return -1;} return -1; }
kernel void dunes(device float4*o[[buffer(0)]],constant U&u[[buffer(1)]],uint2 g[[thread_position_in_grid]]){
  float2 uv=(2*(float2(g)+jit(g,u))-u.res)/u.res.y; uv.y=-uv.y;
  float3 ro=float3(0.3,2.35,-3.), rd=normalize(float3(uv.x+.05,uv.y-.17,2.1)); float3 L=normalize(float3(-.80,.30,.32));
  float el=clamp(rd.y,0.,1.); float3 sky=mix(float3(1.,.55,.38),float3(.62,.50,.62),smoothstep(0.,.22,el)); sky=mix(sky,float3(.13,.24,.50),smoothstep(.15,.65,el));
  sky+=float3(1.,.5,.2)*.35*pow(clamp(dot(rd,L),0.,1.),5.); float3 c=sky; float t=marchD(ro,rd);
  if(t>0){ float3 p=ro+rd*t; float e=.002*t+.002; float3 n=normalize(float3(dune(p.xz-float2(e,0))-dune(p.xz+float2(e,0)),2*e,dune(p.xz-float2(0,e))-dune(p.xz+float2(0,e))));
    float rp=p.x*30+p.z*17+4*fbm(p.xz*1.7,3); float fade=exp(-t*.22); n=normalize(n+float3(1,0,.55)*cos(rp+1.2*n2(p.xz*6))*.16*fade*smoothstep(.55,.9,n.y));
    float sh=1,s=.03; for(int i=0;i<60;i++){ float3 q=p+L*s; float d=q.y-dune(q.xz); sh=min(sh,(14.*d+.02*t)/s); if(sh<0||s>12)break; s+=clamp(d*.6,.03,.4);} sh=smoothstep(0.,1.,clamp(sh,0.,1.));
    float dif=clamp(dot(n,L),0.,1.)*sh; float grain=.94+.12*h1(floor(p.xz*900));
    float3 al=mix(float3(.80,.36,.17),float3(.87,.46,.25),fbm(p.xz*2,3))*mix(1.,grain,fade);
    c=al*(dif*float3(3.3,2.0,1.1)+(.5+.5*n.y)*float3(.17,.18,.34)+.05*float3(1,.5,.3)+pow(clamp(dot(reflect(rd,n),L),0.,1.),12.)*sh*.25);
    c=mix(c,float3(.95,.60,.42),1-exp(-pow(t*.045,1.6))); }
  c=grade(c*.62,1.12); c*=1-.14*dot(uv,uv); o[g.y*uint(u.res.x)+g.x]+=float4(c,1); }

// ---------------- above the clouds
static float cden(float3 p){ float b=fbm(p.xz*.30+3.,3); float top=-.75+3.0*b*b*1.35+.35*n2(p.xz*.9+4.); if(p.y>top+.75) return 0; float3 r=p*float3(1.05,1.25,1.05); float s=0,a=.5; for(int i=0;i<6;i++){ float n=n3(r); s+=a*(i<3?1-abs(2*n-1):n); r=r*2.07+float3(1.7,3.1,2.3); a*=.5; }
  return clamp((top-p.y+(s-.56)*1.7)*3.2,0.,1.); }
kernel void clouds(device float4*o[[buffer(0)]],constant U&u[[buffer(1)]],uint2 g[[thread_position_in_grid]]){
  float2 j=jit(g,u); float2 uv=(2*(float2(g)+j)-u.res)/u.res.y; uv.y=-uv.y;
  float3 ro=float3(2.,2.35,0), rd=normalize(float3(uv.x,uv.y-.20,1.75)); float3 L=normalize(float3(.32,.13,1.));
  float el=rd.y; float3 sky=mix(float3(1.,.60,.36),float3(.93,.55,.55),smoothstep(0.,.12,el)); sky=mix(sky,float3(.40,.42,.68),smoothstep(.06,.32,el)); sky=mix(sky,float3(.10,.19,.45),smoothstep(.25,.7,el));
  float sd=clamp(dot(rd,L),0.,1.); sky+=float3(1.,.7,.4)*(.55*pow(sd,24.)+3.5*smoothstep(.9994,.9997,sd)+.25*pow(sd,5.)); float3 c=0; float tr=1;
  if(rd.y<-.004){ float t0=(1.75-ro.y)/rd.y, t1=min((-.7-ro.y)/rd.y,46.); float n=150; float t=t0;
    for(int i=0;i<150;i++){ float dt=max((t1-t0)/n,.02+t*.006); if(t>t1||tr<.01)break; float3 p=ro+rd*(t+dt*h3(float3(float2(g),u.idx*13.+i))); float d=cden(p);
      if(d>.01){ float l=0,ls=.09; float3 q=p; for(int k=0;k<6;k++){ q+=L*ls; l+=cden(q)*ls; ls*=1.55; }
        float sh=exp(-l*5.5), pw=1-exp(-d*3.); float ph=.55+1.5*pow(sd,6.); float3 lit=float3(3.0,1.45,.75)*sh*ph*mix(1.,pw,.5)+mix(float3(.11,.12,.25),float3(.26,.27,.46),smoothstep(-.5,.9,p.y));
        float3 cc=mix(sky*.95,lit,exp(-pow(t*.036,1.7))); float al=1-exp(-d*dt*7.5); c+=tr*al*cc; tr*=1-al; } t+=dt; }
    c+=tr*sky; } else c=sky;
  c=grade(c*.66,1.12); o[g.y*uint(u.res.x)+g.x]+=float4(c,1); }

// ---------------- koi pond, loops exactly over time 0..1
constant float TAU=6.2831853;
struct Fish { float body,fin,s,v,w; float2 side; };
static float wid(float s){ return .098*pow(max(sin(3.14159*pow(clamp(s*.965+.012,0.,1.),.60)),0.),.85); }
static float2 spine(float s,float T,int k){ float r=.47+.035*sin(TAU*T*2+k*2.1); float L=k==0?.80:.70; float th=TAU*T+k*3.05-s*L/r; float2 c=float2(cos(th),sin(th));
  float am=.006+.050*s*s; float w=am*sin(TAU*(T*(k==0?9.:10.)-s*.95)); return c*(r+w)*float2(1.0,1.06); }
static Fish fish(float2 p,float T,int k){ float bd=1e9; float bs=0,bv=0; float2 bd2=0; float2 a=spine(0,T,k); const int N=40;
  for(int i=1;i<=N;i++){ float2 b=spine(1.22*i/N,T,k); float2 ab=b-a; float h=clamp(dot(p-a,ab)/dot(ab,ab),0.,1.); float2 d=p-a-ab*h; float l=length(d);
    float s=1.22*(i-1+h)/N; float sc=l-(s<.92?wid(s):.012); if(sc<bd){ bd=sc; bs=s; bv=l*sign(ab.x*d.y-ab.y*d.x); bd2=normalize(float2(-ab.y,ab.x)); } a=b; }
  Fish f; f.s=bs; f.side=bd2; float w=max(wid(bs),.004); f.w=w; f.v=bv/w; f.body=bs<.99?w-abs(bv):-1;
  float tw=mix(.010,.115,smoothstep(.84,1.18,bs)); float tv=bv/tw; float end=1.06+.13*pow(abs(tv),1.4); f.fin=(bs>.84&&bs<1.215)?min(tw-abs(bv),(end-bs)*.8):-1;
  // pectoral and pelvic fins
  for(int j=0;j<4;j++){ float at=j<2?.235:.56; float sg=(j&1)?1.:-1.; float2 o=spine(at,T,k), q=spine(at+.03,T,k); float2 back=normalize(q-o), si=float2(-back.y,back.x)*sg; float fl=.22*sin(TAU*(T*(k==0?4.:5.)+.1*j)); float an=(j<2?.80:.55)+fl; float2 ax=back*cos(an)+si*sin(an); float2 pr=float2(-ax.y,ax.x);
    float len=j<2?.150:.080; float2 d=p-(o+si*wid(at)*.70); float x=dot(d,ax)/len,y=dot(d,pr)/len; float hw=.40*sqrt(clamp(x,0.,1.))*sqrt(max(1-x*x,0.)); float m=(x>0&&x<1)?(hw-abs(y))*len:-1; f.fin=max(f.fin,m); }
  return f; }
static float loopN(float2 p,float T,float R,float seed){ float a=TAU*T; return .5*(n2(p+R*float2(cos(a),sin(a))+seed)+n2(p*1.07-R*float2(sin(a+1.),cos(a+1.))+seed*2.3+17.)); }
static float caust(float2 p,float T){ float2 q=p*3.6; q+=1.1*(float2(loopN(q*.6,T,.9,3.),loopN(q*.6,T,.9,8.))-.5); float a=1-abs(2*loopN(q,T,1.1,1.)-1), b=1-abs(2*loopN(q*1.55+4.,T,1.3,5.)-1); return pow(a,9.)*.9+pow(b,11.)*.7; }
static float3 stones(float2 p){ float3 col=0; float2 q=p*12.5; float2 i=floor(q); float d1=9,d2=9; float id=0; float2 dv=0; for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){ float2 c=i+float2(x,y); float2 o=c+.5+.72*(float2(h1(c),h1(c+7.7))-.5); float2 v=q-o; v*=float2(1,.85+.4*h1(c+3.)); float d=length(v); if(d<d1){d2=d1;d1=d;id=h1(c+1.3);dv=v;} else d2=min(d2,d); }
  float e=smoothstep(.02,.32,d2-d1); float3 base=mix(float3(.030,.060,.062),float3(.10,.125,.11),id*id); base=mix(base,float3(.13,.10,.07),step(.86,id)*.6); base*=.75+.5*fbm(q*2.5,3); float sh=clamp(.75-.5*dot(dv,float2(.7,-.7)),.3,1.3); col=base*sh*mix(.22,1.,e); return col; }
static float pad(float2 p,float2 c,float r,float rot){ float2 d=p-c; float l=length(d); float a=atan2(d.y,d.x)-rot; a=abs(atan2(sin(a),cos(a))); float rr=r*(1+.018*sin(a*9.)); float notch=l*sin(min(a,1.57))-.010-l*.10; return min(rr-l,a<1.57?notch:1.); }
kernel void koi(device float4*o[[buffer(0)]],constant U&u[[buffer(1)]],uint2 g[[thread_position_in_grid]]){
  float2 uv=(2*(float2(g)+jit(g,u))-u.res)/u.res.y; uv.y=-uv.y; float T=u.time; float px=2./u.res.y;
  float e=.02; float2 rq=uv*2.1; float r0=loopN(rq,T,.8,2.)+.4*loopN(rq*2.7,T,1.2,6.); float2 gr=float2(loopN(rq+float2(e,0),T,.8,2.)+.4*loopN(rq*2.7+float2(e*2.7,0),T,1.2,6.)-r0,loopN(rq+float2(0,e),T,.8,2.)+.4*loopN(rq*2.7+float2(0,e*2.7),T,1.2,6.)-r0)/e;
  float2 pf=uv+gr*.020, pb=uv*1.04+gr*.040;
  float3 c=stones(pb+float2(2.3,1.1)); float ca=caust(pb,T); c*=.60+1.7*ca; c+=float3(.05,.15,.14)*ca*.32;
  float sh=0; for(int k=0;k<2;k++){ Fish f=fish(uv+gr*.03+float2(-.085,.105),T,k); sh=max(sh,max(smoothstep(-.045,.05,f.body),.55*smoothstep(-.03,.03,f.fin))); }
  c*=1-.74*sh; c=mix(c,float3(.006,.075,.098),.50); c*=1.12;
  for(int k=0;k<2;k++){ Fish f=fish(pf,T,k); float cf=.80+.55*caust(uv*1.0+.3,T);
    float fa=smoothstep(-px,px*2,f.fin); if(fa>0){ float ray=.90+.10*sin((f.s>.84?f.v*f.w*620.:(pf.x*1.3+pf.y)*480.)); float3 fc=mix(float3(.90,.86,.80),float3(.95,.45,.25),k==0?.10:.32)*ray*cf*.85; c=mix(c,fc,fa*(f.s>.84?.62:.55)*smoothstep(0.,.012,f.fin+.006)); }
    float ba=smoothstep(-px,px*1.5,f.body); if(ba>0){ float v=clamp(f.v,-1.,1.); float z=sqrt(max(1-v*v,0.)); float3 n=normalize(float3(f.side*v*.95,z+.15)); float3 L=normalize(float3(-.55,.62,.75));
      float seed=k==0?3.7:21.4; float pat=fbm(float2(f.s*5.2,v*1.15)+seed,4)+.10*z; float red=smoothstep(.505,.535,pat)*smoothstep(1.02,.90,f.s); if(k==0) red=max(red,smoothstep(.030,.024,length(float2((f.s-.135)*.8,v*.05))));
      float3 white=float3(.93,.89,.82), ver=mix(float3(.86,.13,.035),float3(.93,.27,.05),fbm(float2(f.s*9,v*2),2)); float3 al=mix(white,ver,red);
      if(k==1){ float bl=smoothstep(.60,.625,fbm(float2(f.s*7.5,v*1.5)+50.,4)); al=mix(al,float3(.035,.035,.045),bl*step(.2,f.s)); }
      float2 sc=float2(f.s*62.,v*f.w*88.); sc.y+=.5*fmod(floor(sc.x),2.); float2 sf=fract(sc)-.5; float scale=smoothstep(.62,.30,length(sf+float2(.22,0))); al*=mix(1.,.80+.24*scale,.75*smoothstep(.20,.30,f.s)*smoothstep(1.,.85,f.s)*z);
      float ey=length(float2((f.s-.075)*.80,(abs(v)-.80)*f.w)); al=mix(al,float3(.015),smoothstep(.0105,.0075,ey));
      float dors=smoothstep(.10,.02,abs(v))*smoothstep(.30,.36,f.s)*smoothstep(.70,.60,f.s); al=mix(al,al*.62+.12,dors*.8);
      float dif=clamp(dot(n,L),0.,1.); float sp=pow(clamp(dot(n,normalize(L+float3(0,0,1))),0.,1.),50.); float3 fc=al*(dif*1.05+.24)*float3(1.05,1.,.93)*cf+sp*.30; fc=mix(fc,float3(.03,.20,.22),.10+.18*pow(abs(v),3.)); c=mix(c,fc,ba); } }
  // surface light
  float3 sn=normalize(float3(-gr*.11,1)); float gl=pow(clamp(dot(sn,normalize(float3(-.10,.13,1.))),0.,1.),900.); c+=float3(.75,.90,.95)*gl*.22; c+=float3(.10,.17,.20)*smoothstep(.55,.95,r0)*.25;
  // lily pads
  float3 ps[6]={float3(-1.42,.70,.40),float3(-1.02,1.00,.24),float3(1.50,-.66,.44),float3(1.06,-.98,.25),float3(1.62,.18,.17),float3(-.34,1.02,.17)};
  for(int i=0;i<6;i++){ float2 b=.012*float2(sin(TAU*(T+i*.21)),cos(TAU*(T+i*.37))); float rot=i*2.13+.06*sin(TAU*(T+i*.3)); float s2=pad(uv+float2(-.045,.055),ps[i].xy+b,ps[i].z,rot); c*=1-.55*smoothstep(-.03,.03,s2); }
  for(int i=0;i<6;i++){ float2 b=.012*float2(sin(TAU*(T+i*.21)),cos(TAU*(T+i*.37))); float rot=i*2.13+.06*sin(TAU*(T+i*.3)); float2 ct=ps[i].xy+b; float m=pad(uv,ct,ps[i].z,rot); float a=smoothstep(-px,px*1.5,m); if(a>0){ float2 d=(uv-ct)/ps[i].z; float l=length(d), an=atan2(d.y,d.x)-rot; float vein=smoothstep(.05,.0,abs(sin(an*6.5))*l)*smoothstep(1.,.55,l);
      float3 gc=mix(float3(.022,.085,.030),float3(.075,.19,.060),.35+.5*fbm(d*3.+i*5.,4)); gc=mix(gc,float3(.17,.29,.12),vein*.45); gc=mix(gc,float3(.16,.10,.05),smoothstep(.90,1.,l)*.6); gc*=.78+.34*dot(normalize(float3(d*.35,1)),normalize(float3(-.55,.62,.75))); gc+=.05*pow(max(0.,1-length(d-float2(-.35,.4))),2.); c=mix(c,gc,a); } }
  c=pow(max(c,0.),float3(1.04))*1.28; c=aces(c*.95); c*=1-.10*dot(uv*float2(.55,.9),uv*float2(.55,.9)); o[g.y*uint(u.res.x)+g.x]+=float4(c,1); }

// ---------------- pancakes (small path tracer)
static uint rngn(thread uint&s){ s=s*747796405u+2891336453u; uint w=((s>>((s>>28)+4))^s)*277803737u; return (w>>22)^w; }
static float rnd(thread uint&s){ return float(rngn(s))/4294967295.; }
static float smin(float a,float b,float k){ float h=max(k-abs(a-b),0.)/k; return min(a,b)-h*h*k*.25; }
static float disc(float3 p,float r,float h,float rr){ float2 d=abs(float2(length(p.xz),p.y))-float2(r-rr,h-rr); return min(max(d.x,d.y),0.)+length(max(d,0.))-rr; }
constant float PH=.205;
static float3 pc(int i){ return float3(.05*sin(i*2.4+.6),.17+i*PH,.05*cos(i*3.1)); }
static float cakes(float3 p,thread int&id){ float d=1e9; for(int i=0;i<5;i++){ float3 c=pc(i); float a=atan2(p.z-c.z,p.x-c.x); float r=1.0+.022*sin(a*3.+i*1.7)+.012*sin(a*5.+i*4.)-.015*i; float3 q=p-c; q.y+=.03*dot(q.xz,q.xz)*.6; float e=disc(q,r,.108,.092); if(e<d){d=e;id=i;} } return d; }
static float syrup(float3 p){ float top=.17+4*PH+.108; float3 q=p-float3(.02,top,.0); q.y+=.018*dot(q.xz,q.xz); float a=atan2(q.z,q.x); float R=.66+.12*sin(a*2.+.7)+.09*sin(a*3.+2.1)+.05*sin(a*5.); float d=disc(q,R,.030,.028);
  float an[6]={-1.25,-1.78,-.62,-2.45,.15,2.9}; float ln[6]={.62,.34,.86,.72,.40,.5}; float wd[6]={.075,.060,.070,.066,.058,.06};
  for(int i=0;i<6;i++){ float2 dir=float2(cos(an[i]),sin(an[i])); float2 sd=float2(-dir.y,dir.x); float x=dot(q.xz,dir),y=dot(q.xz,sd); float t=clamp(x,.35,.93); float e=length(float3(x-t,(q.y+.012*smoothstep(.7,.93,t)*3.)*1.9,y))-wd[i]*(1.+.5*smoothstep(.8,.4,x)); d=smin(d,e,.10);
    float yy=clamp(-q.y,.03,ln[i]); float bul=.045*abs(cos((p.y-.17)/PH*3.14159)); float ox=1.012-.055+bul; float w=wd[i]*(.72+.42*smoothstep(ln[i]-.18,ln[i],yy)); d=smin(d,length(float3((x-ox)*1.25,q.y+yy,y))-w,.07); }
  return d; }
static float berry(float3 p,float r,float3 ax){ float d=length(p)-r; float h=dot(p,ax); float rad=length(p-ax*h); float a=length(float2(rad-r*.34,h-r*.93))-r*.10; d=smin(d,a,r*.12); return max(d,-(length(p-ax*r*1.08)-r*.30)); }
constant float3 BP[9]={float3(.30,1.285,-.30),float3(.52,1.262,-.10),float3(.20,1.285,.02),float3(1.33,.125,-.62),float3(1.12,.125,-.92),float3(-1.36,.125,-.55),float3(1.52,.125,-.36),float3(.42,1.45,-.14),float3(-1.18,.125,-.86)};
static float butter(float3 p){ float3 q=p-float3(-.17,1.215,-.12); float c=cos(.5),s=sin(.5); q.xz=float2(c*q.x-s*q.z,s*q.x+c*q.z); q.xy=float2(q.x+.10*q.y,q.y-.06*q.x); float3 d=abs(q)-float3(.19,.070,.17)+.035; float b=length(max(d,0.))+min(max(d.x,max(d.y,d.z)),0.)-.035; float m=disc(p-float3(-.17,1.140,-.12),.30,.020,.019); return smin(b,m,.07); }
static float map(float3 p,thread int&m){ int id=0; float d=cakes(p,id); m=1; float s=syrup(p); if(s<d){d=s;m=2;} float b=butter(p); if(b<d){d=b;m=3;}
  for(int i=0;i<9;i++){ float r=(i%3==0)?.125:.115; float e=length(p-BP[i])-r*1.2; if(e<.05) e=berry(p-BP[i],r,normalize(float3(sin(i*2.3)*.7,.75,-.55+.3*cos(i*1.9)))); if(e<d){d=e;m=4;} }
  float l=length(p.xz); float pl=max(abs(p.y-.035-.11*smoothstep(1.25,1.95,l)*smoothstep(1.25,1.95,l))-.022,l-1.92); pl=pl*.8-.006; if(pl<d){d=pl;m=5;} float f=p.y+.01; if(f<d){d=f;m=6;} return d; }
static float hit(float3 ro,float3 rd,thread int&m){ float t=.004; for(int i=0;i<220;i++){ int k; float d=map(ro+rd*t,k); if(d<.0006*(1+t*.2)){m=k;return t;} t+=d*.72; if(t>16) break; } return -1; }
static float3 nrm(float3 p){ int k; float2 e=float2(.0012,0); return normalize(float3(map(p+e.xyy,k)-map(p-e.xyy,k),map(p+e.yxy,k)-map(p-e.yxy,k),map(p+e.yyx,k)-map(p-e.yyx,k))); }
static float3 env(float3 d,bool spec){ float3 c=mix(float3(.62,.56,.50),float3(.78,.84,.95),clamp(d.y*.8+.2,0.,1.))*.62; float3 w=normalize(float3(-.80,.62,.45)); float k=smoothstep(.80,.90,dot(d,w)); return c+(spec?float3(7.,6.3,5.4)*k:0.); }
static float3 cosd(float3 n,thread uint&s){ float a=6.28318*rnd(s),z=2*rnd(s)-1; float r=sqrt(1-z*z); return normalize(n+float3(r*cos(a),r*sin(a),z)*.999); }
kernel void pancakes(device float4*o[[buffer(0)]],constant U&u[[buffer(1)]],uint2 g[[thread_position_in_grid]]){
  uint s=g.x*1973u+g.y*9277u+uint(u.idx)*26699u+1u; rngn(s); float2 uv=(2*(float2(g)+float2(rnd(s),rnd(s)))-u.res)/u.res.y; uv.y=-uv.y;
  float3 ro=float3(.35,2.75,-5.3),ta=float3(.02,.50,0); float3 f=normalize(ta-ro),r=normalize(cross(float3(0,1,0),f)),up=cross(f,r); float3 rd=normalize(uv.x*r+uv.y*up+3.75*f);
  float fd=dot(float3(0,.8,-.75)-ro,f); float3 fp=ro+rd*fd/dot(rd,f); float la=6.283*rnd(s),lr=.055*sqrt(rnd(s)); ro+=r*cos(la)*lr+up*sin(la)*lr; rd=normalize(fp-ro);
  float3 col=0,th=1; bool spec=true; float3 L0=normalize(float3(-.80,.62,.45));
  for(int b=0;b<5;b++){ int m=0; float t=hit(ro,rd,m); if(t<0){ col+=th*(b==0?float3(.75,.66,.56):env(rd,spec)); break; } float3 p=ro+rd*t,n=nrm(p); if(dot(n,rd)>0) n=-n; float3 al; float ks=.0,ro2=0;
    if(m==1){ int id; cakes(p,id); float3 c=pc(id); float h=(p.y-c.y+.018*dot(p.xz-c.xz,p.xz-c.xz))/.108; float l=length(p.xz-c.xz); float nz=fbm(p.xz*5.+id*7.,4), sm=fbm(float2(atan2(p.z,p.x)*7.,p.y*22.)+id*3.,4); float face=smoothstep(.50,.86,abs(h)+.35*(sm-.5));
        float3 side=mix(float3(.90,.66,.32),float3(.95,.76,.44),sm); float3 brown=mix(float3(.42,.155,.04),float3(.66,.30,.09),nz); brown=mix(brown,float3(.80,.48,.19),smoothstep(.86,.99,l)*.6); al=mix(side,brown,face); al*=.90+.2*n3(p*70.); n=normalize(n+.20*(float3(n3(p*46.),n3(p*46.+9.),n3(p*46.+19.))-.5)*(1-.6*face)); ks=.02; ro2=.4; }
    else if(m==2){ al=float3(.13,.028,.004); ks=1; ro2=.012; } else if(m==3){ al=float3(.96,.80,.36); ks=.6; ro2=.18; }
    else if(m==4){ float bl=fbm(p.xy*13.+p.z*9.,4); al=mix(float3(.022,.030,.085),float3(.13,.17,.31),smoothstep(.35,.75,bl)); ks=.5; ro2=.30; } else if(m==5){ al=float3(.86,.85,.82); ks=1; ro2=.04; }
    else { float3 q=p*float3(1.,1,1.); float pl=floor(q.z*.85+.35); float gr=fbm(float2(q.x*1.1+pl*13.,q.z*17.),5); float gr2=n2(float2(q.x*3.+pl*5.,q.z*85.)); al=mix(float3(.33,.185,.10),float3(.56,.36,.21),gr*.8+.2*gr2); float sg=abs(fract(q.z*.85+.35)-.5); al*=mix(1.,.35,smoothstep(.488,.498,sg)); ks=.25; ro2=.35; }
    float fr=(.04+.96*pow(1-clamp(-dot(rd,n),0.,1.),5.))*ks; ro=p+n*.0025;
    if(rnd(s)<fr){ rd=reflect(rd,n); rd=normalize(rd+ro2*(float3(rnd(s),rnd(s),rnd(s))-.5)*1.2); if(dot(rd,n)<0) break; spec=true; continue; }
    if(m==2){ // see warm cake through thin syrup
      al=mix(al,float3(.42,.11,.012),pow(clamp(-dot(rd,n),0.,1.),2.)*.55); }
    th*=al; float3 Lr=normalize(L0+.30*(float3(rnd(s),rnd(s),rnd(s))*2-1)); float nl=dot(n,Lr); float wrap=(m==1||m==3)?.12:0.; nl=(nl+wrap)/(1+wrap); if(nl>0){ int k; if(hit(ro,Lr,k)<0) col+=th*nl*float3(2.35,2.0,1.6); }
    rd=cosd(n,s); spec=false; }
  col=min(col,float3(6.)); float v=1-.10*dot(uv,uv); o[g.y*uint(u.res.x)+g.x]+=float4(col*v,1); }

// ---------------- the back of a phone (path traced). Original model: no logo, no traced product photo.
static float rr2(float2 p,float2 b,float r){ float2 q=abs(p)-b+r; return length(max(q,0.))+min(max(q.x,q.y),0.)-r; }
static float slab(float d2,float z,float h,float e){ float2 d=float2(d2,abs(z)-h)+e; return min(max(d.x,d.y),0.)+length(max(d,0.))-e; }
constant float2 LC[3]={float2(-2.08,6.23),float2(-2.08,4.33),float2(-.42,5.28)};
constant float PT=.72; // top of the camera plateau
static float phone(float3 p,thread int&m){
  float b=slab(rr2(p.xy,float2(3.60,7.50),1.28),p.z,.44,.30);
  float pl=slab(rr2(p.xy-float2(0,5.28),float2(3.30,1.96),1.42),p.z-.36,.36,.14); float d=smin(b,pl,.20); m=1;
  float g=rr2(p.xy-float2(0,-2.02),float2(3.22,5.10),.98); if(p.z>0&&g<.012){ d=max(d,-max(abs(g)-.012,.425-p.z)); if(g<-.010&&p.z>.40) m=2; }
  for(int s=-1;s<=1;s+=2){ float by=s<0?3.1:2.6, bh=s<0?.62:.98; float k=slab(rr2(float2(p.y-by,p.z),float2(bh,.13),.13),p.x-s*3.60,.045,.03); if(k<d){d=k;m=1;} }
  { float k=slab(rr2(float2(p.y-1.3,p.z),float2(.62,.13),.13),p.x+3.60,.045,.03); if(k<d){d=k;m=1;} }
  for(int i=0;i<3;i++){ float l=length(p.xy-LC[i]); float o=slab(l-.86,p.z-PT,.17,.055); o=max(o,-slab(l-.715,p.z-PT-.17,.05,.01)); if(o<d){d=o;m=3;}
    float gl=slab(l-.715,p.z-PT,.135,.01); if(gl<d){d=gl;m=4;} }
  float f=slab(length(p.xy-float2(2.25,6.25))-.36,p.z-PT,.012,.008); if(f<d){d=f;m=5;}
  float li=slab(length(p.xy-float2(2.25,4.32))-.36,p.z-PT,.012,.008); if(li<d){d=li;m=6;}
  float mi=length(p.xy-float2(2.25,5.29))-.075; if(mi<.0&&p.z>PT-.02&&d<.01) m=7;
  return d; }
static float hitP(float3 ro,float3 rd,thread int&m){ float t=.004; for(int i=0;i<260;i++){ int k; float d=phone(ro+rd*t,k); if(d<.0007){m=k;return t;} t+=d*.85; if(t>60) break; } return -1; }
static float3 nrmP(float3 p){ int k; float2 e=float2(.0015,0); return normalize(float3(phone(p+e.xyy,k)-phone(p-e.xyy,k),phone(p+e.yxy,k)-phone(p-e.yxy,k),phone(p+e.yyx,k)-phone(p-e.yyx,k))); }
static float box1(float3 d,float3 c,float3 u,float3 v,float a,float b,float s){ float k=dot(d,c); if(k<=0) return 0; float x=abs(dot(d,u)/k),y=abs(dot(d,v)/k); return smoothstep(a+s,a-s,x)*smoothstep(b+s,b-s,y); }
static float3 studio(float3 d){ // big key at upper left, tall strip at right, soft top fill
  float3 c=mix(float3(.020,.028,.060),float3(.10,.13,.22),smoothstep(-.6,1.,d.y));
  float3 k=normalize(float3(-.62,.52,.62)),ku=normalize(cross(float3(0,1,0),k)),kv=cross(k,ku); c+=float3(5.4,5.5,5.8)*box1(d,k,ku,kv,.52,.40,.05);
  float3 s=normalize(float3(.90,.12,.40)),su=normalize(cross(float3(0,1,0),s)),sv=cross(s,su); c+=float3(3.6,4.1,5.2)*box1(d,s,su,sv,.13,1.1,.04);
  float3 t=normalize(float3(.15,.95,.30)),tu=normalize(cross(float3(0,0,1),t)),tv=cross(t,tu); c+=float3(1.5,1.6,1.8)*box1(d,t,tu,tv,.9,.35,.10); return c; }
static float3 rotP(float3 v,bool inv){ float a=.36,b=-.13,c=.075; if(inv){ a=-a;b=-b;c=-c; }
  if(inv){ v.xy=float2(cos(c)*v.x-sin(c)*v.y,sin(c)*v.x+cos(c)*v.y); v.yz=float2(cos(b)*v.y-sin(b)*v.z,sin(b)*v.y+cos(b)*v.z); v.xz=float2(cos(a)*v.x+sin(a)*v.z,-sin(a)*v.x+cos(a)*v.z); }
  else { v.xz=float2(cos(a)*v.x+sin(a)*v.z,-sin(a)*v.x+cos(a)*v.z); v.yz=float2(cos(b)*v.y-sin(b)*v.z,sin(b)*v.y+cos(b)*v.z); v.xy=float2(cos(c)*v.x-sin(c)*v.y,sin(c)*v.x+cos(c)*v.y); } return v; }
kernel void phoneback(device float4*o[[buffer(0)]],constant U&u[[buffer(1)]],uint2 g[[thread_position_in_grid]]){
  uint s=g.x*1973u+g.y*9277u+uint(u.idx)*26699u+1u; rngn(s); float2 uv=(2*(float2(g)+float2(rnd(s),rnd(s)))-u.res)/u.res.y; uv.y=-uv.y;
  float3 ro=float3(0,2.05,34.), rd=normalize(float3(uv*.205,-1.)); float3 col=0,th=1; const float WZ=-2.6;
  for(int b=0;b<6;b++){ int m=0; float3 lo=rotP(ro,true),ld=rotP(rd,true); float t=hitP(lo,ld,m); float tw=rd.z<0?(WZ-ro.z)/rd.z:-1.;
    if(t<0&&tw<=0){ col+=th*studio(rd); break; }
    float3 n,p; if(t<0||(tw>0&&tw<t)){ m=9; p=ro+rd*tw; n=float3(0,0,1); } else { p=ro+rd*t; n=normalize(rotP(nrmP(lo+ld*t),false)); }
    float3 lp=lo+ld*t; if(dot(n,rd)>0) n=-n; float c=clamp(-dot(rd,n),0.,1.); float f5=pow(1-c,5.);
    float3 al=0,F=.04+.96*f5; float rough=.05; bool metal=false;
    if(m==1){ metal=true; F=mix(float3(.115,.195,.39),float3(1),f5); rough=.34; }
    else if(m==2){ al=float3(.030,.066,.175); rough=.30; F=.045+.7*f5; }
    else if(m==3){ metal=true; F=mix(float3(.17,.25,.44),float3(1),f5); rough=.14; }
    else if(m==4){ float3 q=lp+ld*(.38/max(.2,-ld.z)); int k=0; for(int i=1;i<3;i++) if(length(lp.xy-LC[i])<length(lp.xy-LC[k])) k=i; float r=length(q.xy-LC[k]),r0=length(lp.xy-LC[k]);
      float3 e=float3(.004,.005,.009); e+=float3(.030,.034,.048)*smoothstep(.02,0.,abs(r-.50)); e+=float3(.022,.026,.040)*smoothstep(.02,0.,abs(r-.40)); e=mix(e,float3(.0015),smoothstep(.27,.25,r));
      e+=float3(.10,.05,.20)*smoothstep(.20,0.,length(q.xy-LC[k]-float2(-.07,.08)))*.55; e+=float3(.02,.13,.12)*smoothstep(.10,0.,length(q.xy-LC[k]-float2(.10,-.10)))*.6; e=mix(e,float3(.003),smoothstep(.60,.66,r0)); col+=th*e; rough=.0; F=.034+.966*f5; }
    else if(m==5){ float r=length(lp.xy-float2(2.25,6.25)); al=float3(.80,.76,.62)*(.82+.18*cos(r*95.)); rough=.06; }
    else if(m==6){ al=float3(.006); rough=.02; } else if(m==7){ col+=0; break; }
    else { float v=1-.5*smoothstep(3.,14.,length(p.xy-float2(-2.,5.))); al=float3(.0085,.0125,.040)*v; F=0; }
    ro=p+n*.003; float pf=metal?1.:clamp(max(F.x,max(F.y,F.z)),0.,1.);
    if(rnd(s)<pf){ th*=F/pf; float3 h=normalize(n+rough*cosd(n,s)*.9*(rough>0?1.:0.)); if(rough<=0) h=n; rd=reflect(rd,h); if(dot(rd,n)<=0) rd=normalize(rd-2*dot(rd,n)*n); }
    else { if(m==4) break; th*=al/max(1e-3,1-pf)*(1-pf); rd=cosd(n,s); }
  }
  col=min(col,float3(8.)); col=aces(col*1.12); float l=dot(col,float3(.25,.65,.10)); col=max(mix(float3(l),col,1.08),0.); o[g.y*uint(u.res.x)+g.x]+=float4(col,1); }
