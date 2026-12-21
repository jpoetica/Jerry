#include <metal_stdlib>
using namespace metal;

struct Params {
    float4 simulation; // form, delta, reset, reduce motion
    float4 screen; // width, height, time, scale
    float4 face; // jaw, spread, emphasis, listening
    float4 mood; // smile, concern, curiosity, burst
    float4 pose; // yaw, pitch, roll, blink
    float4 touch; // location, pressure and ripple age
    float4 motion;
    float4 speech; // rounding, closure, teeth, tongue
    float4 caress; // hand xy and eased stroke
    float4 vista;
    float4 art;
    float4 eyes;
    float4 mouth;
    float4 costume; // gaze x, gaze y, thinking, energy
};
struct Dot {
    float4 position [[position]];
    float size [[point_size]];
    float3 color;
    float glyph;
};
float hash(float n) {
    float3 p=fract(float3(n)*float3(.1031,.1123,.1378));
    p+=dot(p,p.yzx+19.19);
    return fract((p.x+p.y)*p.z);
}
float bump(float2 p,float2 span) {
    float2 d=p/span;
    return exp(-dot(d,d));
}
float2 rotate2(float2 v,float a) {
    float c=cos(a),s=sin(a);
    return float2(c*v.x-s*v.y,s*v.x+c*v.y);
}
float depth(float x,float y,float z){
    float2 p=float2(abs(x),y);
    float d=z*.79;
    d+=.14*bump(p-float2(.0,.0),float2(.093,.29));
    d+=.18*bump(p-float2(.0,-.145),float2(.113,.092));
    d+=.08*bump(p-float2(.09,-.17),float2(.05,.048));
    d-=.127*bump(p-float2(.28,.103),float2(.19,.108));
    d+=.067*bump(p-float2(.28,.25),float2(.24,.082));
    d+=.085*bump(p-float2(.38,-.10),float2(.18,.145));
    d+=.086*bump(p-float2(0,-.401),float2(.24,.105));
    d+=.126*bump(p-float2(0,-.69),float2(.23,.15));
    return d;
}
// All dimensions are measured in portrait heights, with +y pointing down.
struct Relief {
    float4 position [[position]];
    float2 uv;
    float3 normal;
    float depth;
    float2 plane;
};
float catWeight(float2 p){
    float r=length((p-float2(0,.046))/float2(.395,.347));
    return 1.-smoothstep(.12,1.24,r);
}
float catHeight(float2 p){
    float2 q=float2(abs(p.x),p.y);
    return .291*catWeight(p)+.091*bump(p-float2(0,.125),float2(.083,.085))
         +.067*bump(q-float2(.061,.168),float2(.076,.05))
         +.038*bump(q-float2(.134,-.042),float2(.062,.055));
}
float articulation(constant Params& u){
    return saturate(1.23*u.face.x)*(1.-.67*smoothstep(.40,.95,u.speech.y));
}
float2 catProjection(float2 p,float z,constant Params& u) {
    float t=u.screen.z, energy=u.face.z;
    float paper=float(u.simulation.x==8.);
    float w=catWeight(p);
    float fur=smoothstep(.205,.46,length(p*float2(.96,1.08)));
    // Rotate around the skull. Keep the entire eye/muzzle triangle rigid,
    // feathering into field motion only at the fringe of the coat.
    float pet=u.caress.z*(1.-paper);
    float core=1.-smoothstep(.245,.50,length(p*float2(1.,1.08)));
    float jaw=articulation(u);
    float2 q=p;
    float2 lips=q-float2(0.,.185);
    float mandible=smoothstep(-.002,.08,lips.y)*bump(lips-float2(0,.09),float2(.135,.102));
    q.y+=jaw*.024*mandible;
    // Lift the two fleshy cushions above the moving jaw, with the nose fixed.
    float pad=bump(float2(abs(lips.x)-.044,lips.y+.021),float2(.061,.025));
    q.y-=jaw*.007*pad;
    q.x+=jaw*.066*lips.x*pad;
    q.x+=lips.x*(.05*u.face.y-.05*u.speech.x)*bump(lips,float2(.122,.058));
    q.y-=.013*pet*bump(float2(abs(p.x)-.112,p.y-.128),float2(.075,.06));
    float ear=smoothstep(.22,.42,-p.y)*smoothstep(.105,.245,abs(p.x))*w;
    float flick=pow(max(0.,sin(t*2.1+sign(p.x)*.81)),19.);
    q.x+=sign(p.x)*ear*(.022*flick+pet*(.054+.019*sin(t*13.+p.x*8.)));
    q.y+=pet*ear*.049;
    q.x-=ear*sign(p.x)*(.058*u.caress.w+.018*u.mood.w); // attend to human voice
    q.y-=ear*.037*u.caress.w;
    float field=sin(9.*p.x+2.1*t+3.*p.y)+.48*sin(16.*p.y-1.56*t);
    q.y+=fur*(.009+.009*energy)*field;
    q.x+=fur*.011*cos(t*1.13+9.*p.y);
    float angle=u.pose.z+.018*sin(t*1.8);
    float skull=max(core,.85*w);
    float pivot=.213*skull;
    // The eye sockets sit on one bony plane. Decouple their relief normals
    // from broad rigid rotation so the lids keep their aspect at high pitch.
    float eyePlane=.35-.34*dot(q,q);
    float axial=mix(z,eyePlane,.69*core);
    float2 az=rotate2(float2(q.x,axial-pivot),u.pose.x*.86*skull);
    float2 bz=rotate2(float2(q.y,az.y),-u.pose.y*.93*skull);
    q=rotate2(float2(az.x,bz.x),angle*skull);
    float advance=.042*sin(t*1.21)+.086*u.mood.w+.043*u.motion.z+.092*pet;
    float reach=1.+(advance+.24)*skull;
    q+=skull*float2(.010*sin(t*.84),.009*sin(t*1.67));
    q+=u.motion.xy*float2(.38,-.42)*skull;
    z+=bz.y+pivot-axial-.024*jaw*mandible;
    float pointScale=.90*min(1.,(u.screen.x/u.screen.y)/1.03);
    float2 finger=float2(u.touch.x,-u.touch.y)*pointScale*.54;
    float2 d=q-finger;
    float dist=length(d);
    float contact=exp(-dot(d,d)*23.)*u.touch.z;
    float ring=exp(-pow(abs(dist-.71*u.touch.w)/.055,2.))*exp(-2.9*u.touch.w);
    q+=(float2(-d.y,d.x)*contact*.17+d*(ring*.082+contact*.13))*(1.-core);
    float h=z*(1.-.6*paper)*reach + .018*field*fur + contact*.030*(1.-core);
    float perspective=3.65/(3.65-h);
    float aspect=u.screen.x/u.screen.y;
    return q*float2(1./aspect,-1.)*1.79*min(1.,aspect/1.14)*perspective;
}
vertex Relief felineSurface(uint id [[vertex_id]],constant Params& u [[buffer(0)]]) {
    int2 grid=int2(int(id%321),int(id/321));
    float aspect=max(1.14,u.screen.x/u.screen.y);
    float2 p=(float2(grid)/float2(320,192)-.5)*float2(aspect*1.26,1.28);
    float z=catHeight(p);
    float dx=catHeight(p+float2(.003,0))-z;
    float dy=catHeight(p+float2(0,.003))-z;
    Relief v;
    v.position=float4(catProjection(p,z,u),0,1);
    v.normal=normalize(float3(-dx,-dy,.003));
    v.depth=z;
    v.uv=.5+p/float2(1.5,1);
    v.plane=p;
    return v;
}
// Procedural wardrobe in portrait space. Preserve the central face and whiskers.
float border11(float d) {return 1.-smoothstep(-.002,.002,d);}
float box11(float2 uv,float2 size,float radius) {
    float2 v=abs(uv)-size+radius;
    return length(max(v,0.))+min(max(v.x,v.y),0.)-radius;
}
float3 wardrobe(float2 p,float3 base,float4 w,float t) {
    if(max(max(w.x,w.y),max(w.z,w.w))<.002) return base;
    float2 q=float2(abs(p.x),p.y);
    float2 d=p-float2(0,.005);
    float r=length(d),a=atan2(d.y,d.x);
    float rim=smoothstep(.214,.315,r);
    float3 rgb=base;
    if(w.x>.001) {
        float wind=sin(t*1.83+a*7.)*.015;
        float phase=a+wind+sin(6.*r-2.*t+3.*a)*.037;
        float lock=.5+.5*sin(phase*37.+sin(phase*17.)*2.);
        float strand=.5+.5*sin(271.*phase+12.*r+sin(phase*55.)*4.);
        float edge=.394+.046*lock+.024*sin(12.*phase)+.01*strand;
        float hair=smoothstep(.19,.295+.033*lock,r)*(1.-smoothstep(edge-.036,edge+.012,r));
        float glow=.36*lock+.26*strand+.21*sin(phase*8.)+.35*smoothstep(.3,.43,r);
        float3 mane=mix(float3(.23,.048,.017),float3(1.,.63,.154),saturate(glow));
        mane+=float3(.48,.26,.08)*pow(max(0.,cos(r*49.+phase*4.+.8*sin(t))),9.);
        rgb=mix(base*float3(1.08,.96,.78),mane,hair*.95);
    }
    if(w.y>.001) {
        float2 b=d*float2(.89,1.);
        float l=length(b);
        float2 uv=b*8.5;
        float2 step=float2(1.73205,1.);
        float2 h1=uv-step*round(uv/step);
        float2 h2=uv-step*(round(uv/step-.5)+.5);
        float2 h=abs(dot(h1,h1)<dot(h2,h2)?h1:h2);
        float cell=.5-max(dot(h,float2(.866025,.5)),h.y);
        float3 emerald=mix(float3(.027,.094,.074),float3(.06,.54,.39),smoothstep(.012,.135,cell));
        emerald*=.88+.25*sin(37.*l+2.*a)+.20*cos(13.*a);
        emerald+=float3(.41,.84,.56)*exp(-pow(abs(cell-.07)*36.,2.));
        float arc=abs(l-.328)-.088;
        float3 shell=mix(emerald,float3(.83,.83,.42),smoothstep(-.022,-.014,arc));
        shell*=.8+.19*sin(55.*l)+.22*cos(a+2.);
        rgb=mix(rgb*float3(.86,1.08,.88),shell,border11(arc));
    }
    if(w.z>.001) {
        float y=q.y-.12*(q.x-.24)+.016*sin(3.*t);
        float wing=box11(float2(q.x-.454,y),float2(.274,.09-.074*(q.x-.2)),.03);
        float3 chrome=mix(float3(.085,.18,.33),float3(.86,.96,1.),smoothstep(-.032,.07,-y));
        chrome+=.24*exp(-pow(abs(y+.025)*86.,2.));
        chrome=mix(chrome,float3(1.,.21,.06),step(.64,q.x));
        rgb=mix(rgb,chrome,border11(wing)*rim);
        float2 hub=float2(q.x-.433,y-.058);
        float rotor=length(hub);
        float3 turbine=chrome;
        if(rotor<.068){
            float v=.5+.5*sin(atan2(hub.y,hub.x)*11.+t*22.+rotor*35.);
            turbine=mix(float3(.017,.05,.11),float3(.20,.43,.61),v);
            if(rotor<.017)turbine=float3(.92,.96,1.);
        }
        rgb=mix(rgb,turbine,border11(rotor-.078));
        rgb+=float3(1.,.28,.05)*bump(float2(q.x-.712,y),float2(.018,.018))*(1.+sin(6.*t));
        float glass=box11(float2(q.x-.134,q.y+.206),float2(.116,.062),.05);
        rgb=mix(rgb,mix(float3(.08,.23,.37)+.37*pow(max(0.,cos(29.*p.x+19.*p.y)),12.),float3(.82,.49,.21),smoothstep(-.013,-.006,glass)),border11(glass));
    }
    if(w.w>.001) {
        float2 b=q-float2(.353,.145);
        float tread=box11(b,float2(.139,.073),.065);
        float3 rubber=float3(.12,.16,.15)*(.75+.24*sin(196.*b.x+6.*t));
        float hub=length(float2(b.x-.084*round(b.x/.084),b.y));
        if(hub<.04)rubber=float3(.36,.44,.28)*(.72+.35*cos(hub*145.));
        rgb=mix(rgb,rubber,border11(tread)*rim);
        float hat=box11(float2(p.x,p.y+.275),float2(.237,.077),.052);
        float barrel=box11(float2(p.x-.39,p.y+.278),float2(.248,.031),.008);
        float3 olive=mix(float3(.126,.19,.12),float3(.52,.62,.34),.52+.32*sin(52.*p.x+sin(p.y*96.))-.21*cos(41.*p.y));
        rgb=mix(rgb,olive,border11(hat));
        rgb=mix(rgb,float3(.40,.50,.32)*(.78+.52*sin((p.y+.31)*90.)),border11(barrel));
        rgb=mix(rgb,float3(.15,.21,.13),border11(box11(float2(p.x-.625,p.y+.277),float2(.035,.044),.009)));
        float heart=length(float2(abs(p.x)-.015,p.y+.275+abs(p.x)*.6))-.024;
        rgb=mix(rgb,float3(1.,.52,.44),border11(heart));
    }
    return mix(base,rgb,saturate(dot(w,float4(1.))));
}

// Full-screen scene layers in normalized screen space. They stay upright as
// the field turns; fur and edge highlights remain in portrait coordinates.
float seed12(float2 p) {
    float3 q=fract(float3(p.xyx)*float3(.1031,.103,.0973));
    q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);
}
float noise12(float2 p){
    float2 i=floor(p),f=fract(p); f=f*f*(3.-2.*f);
    return mix(mix(seed12(i),seed12(i+float2(1,0)),f.x),mix(seed12(i+float2(0,1)),seed12(i+1.),f.x),f.y);
}
float cloud12(float2 p) {
    return .57*noise12(p)+.27*noise12(2.21*p)+.116*noise12(4.72*p)+.044*noise12(10.53*p);
}
float dust12(float2 p,float radius,float time) {
    float2 id=floor(p); float rand=seed12(id);
    float2 offset=fract(float2(rand,rand*13.))*.8+.1;
    float r=length(fract(p)-offset);
    return (1.-smoothstep(.0,radius*(.36+1.42*rand),r))*(.65+.35*sin(time+rand*21.));
}
float3 vista12(float2 p,int scene,float t,float3 base){
    if(scene==0)return base;
    float3 c;
    if(scene==1){
        float2 nc=rotate2(p,.51)*float2(2.5,5.3)+float2(t*.017,1.);
        float n=cloud12(nc+1.41*cloud12(nc*1.3));
        c=float3(.014,.019,.071)+float3(.43,.23,.82)*n*n*n+float3(.025,.064,.12);
        c+=float3(.13,.49,.51)*pow(cloud12(nc*1.22+21.),4.);
        c+=float3(.84,.85,1.)*(dust12(p*51.,.129,t*.97)+.61*dust12(103.*p,.127,t));
        float2 q=p-float2(.566,-.212);
        float l=length(q);
        float sun=1.-smoothstep(.108,.111,l);
        c+=float3(.44,.25,.53)*exp(-abs(l-.108)*24.);
        float2 u=rotate2(q,-.32);
        float3 planet=mix(float3(.282,.15,.47),float3(.92,.55,.43),saturate(.5-3.7*u.y+.11*sin(320.*u.y+2.*sin(25.*u.x))));
        float shade=saturate(.49-6.2*u.x-3.6*u.y);
        c=mix(c,planet*(.24+.76*shade)+float3(.85,.65,.38)*smoothstep(.095,.110,l)*shade,sun);
        float ring=length(u*float2(1.,5.24));
        c+=float3(.94,.64,.51)*(1.-smoothstep(.016,.021,abs(ring-.176)))*max(1.-sun,step(0.,u.y))*(.45+.24*sin(654.*ring));
    }else if(scene==2){
        float sun=length(p+float2(.56,.235));
        c=mix(float3(.034,.15,.21),float3(.77,.88,.59),smoothstep(-.54,.15,p.y));
        c+=float3(1.,.78,.31)*(exp(-sun*6.8)+.51*(1.-smoothstep(.038,.044,sun)));
        for(int i=0;i<4;i++){
            float k=float(i), scale=13.-2.52*k;
            float x=p.x*scale+21.*k;
            float rnd=seed12(float2(floor(x),k));
            float h=.225+k*.075+rnd*.214;
            float y=(p.y-.088-k*.103+.126*sin(4.*p.x+3.*k))/h+1.;
            float a=abs(fract(x)-.5+.032*sin(1.25*t+7.*rnd)*(1.-y));
            float branches=.56+.36*fract(y*8.3+.39*noise12(p*131.))+.086*noise12(p*436.);
            float tree=smoothstep(-.02,.02,y)*border11((a-.455*branches*y)*.3);
            float cover=max(tree,smoothstep(.94,1.,y));
            float3 deep=mix(float3(.16,.39,.33),float3(.011,.065,.071),k*.31);
            c=mix(c,deep,cover*(.64+.117*k));
        }
        c+=float3(.96,.76,.28)*.14*pow(.5+.5*cos(54.*p.x-23.*p.y+t*.18),4.)*exp(-sun*2.);
        float fog=cloud12(p*float2(2.5,9.3)+float2(t*.029,1.));
        c+=float3(.57,.84,.65)*fog*.36*exp(-abs(p.y-.137)*8.);
        float2 mote=(p+float2(.02*sin(t*.5),.008*t))*5.;
        c+=float3(.94,1.,.17)*(.47*dust12(mote,.18,t*1.4)+dust12(mote,.029,t*1.4));
        c+=float3(.87,1.,.29)*dust12((p+float2(.009*sin(t),.014*t))*8.,.044,t*1.29);
    }else if(scene==3){
        float2 sun=p-float2(-.552,-.052);
        float horizon=.068;
        float3 amber=float3(1.,.48,.19);
        c=mix(float3(.19,.13,.43),float3(.97,.38,.34),smoothstep(-.52,.06,p.y));
        c+=float3(1.,.68,.31)*(.7*exp(-5.*length(sun))+1.-smoothstep(.074,.076,length(sun)));
        c+=float3(.94,.64,.61)*smoothstep(.52,.78,cloud12(p*float2(3.,16.)+float2(.05*t,0.)))*.42;
        if(p.y>horizon){
            float d=p.y-horizon;
            float2 q=float2(p.x*6.,1./(.046+d)*3.+t*.32);
            float v=noise12(q*2.+float2(t*.27,0.));
            float wave=.5+.5*sin(9.*q.y+6.*v);
            c=mix(float3(.26,.16,.4),float3(.015,.24,.33),smoothstep(0.,.22,d));
            c+=.14*wave*float3(.51,.45,.75)+amber*exp(-abs(sun.x+.056*(v-.5))*10.)*(.6+v*wave);
            float coast=d-.312-.079*sin(6.*p.x+.32*t)-.015*noise12(p*24.)+.022*sin(t*.98);
            c=mix(c,float3(.49,.24,.26)+.10*noise12(p*157.),smoothstep(-.015,.002,coast));
            c+=float3(.98,.68,.56)*exp(-abs(coast)*84.);
        }
    }else{
        float glow=exp(-length(p-float2(.48,-.22))*4.);
        c=mix(float3(.018,.078,.18),float3(.57,.81,.95),smoothstep(-.5,.20,p.y))+float3(.88,.63,.48)*glow;
        for(int i=0;i<3;i++){
            float k=float(i),xx=p.x*5.+28.*k;
            float ridge=.055+.14*k-.21*abs(sin(xx*1.76))-.105*noise12(float2(xx*6.,k))-.029*noise12(float2(xx*26.,k));
            float rock=noise12(p*float2(61.,17.)+p.y*36.);
            float shade=.28+.58*smoothstep(-.68,.12,cos(xx*3.52)+rock-.44);
            float3 mountain=mix(float3(.12,.24,.39),float3(.88,.94,1.),shade*(1.-smoothstep(.015,.21,p.y-ridge+rock*.092)));
            c=mix(c,mountain*(.97-.211*k),smoothstep(-.003,.003,p.y-ridge));
        }
        c+=dust12((p-float2(.035,.12)*t)*14.,.078,.6*t)*.9+.75*dust12((p-float2(.021,.068)*t)*31.,.074,t);
    }
    return c*(1.-.44*smoothstep(.36,.75,length(p*float2(.59,1.))));
}
// Scene illumination is evaluated per vertex interpolated normal. The
// albedo stays fixed across camera angles, including the whisker beds.
float3 key13(int scene){
    if(scene==1)return float3(.69,.52,1.);
    if(scene==2)return float3(1.,.80,.34);
    if(scene==3)return float3(1.,.42,.13);
    if(scene==4)return float3(.68,.87,1.);
    return float3(.41,.74,1.);
}
float3 robot12(float2 p,float3 c,float t) {
    float2 q=float2(abs(p.x),p.y);
    float3 light=float3(.12,.81,1.);
    float bevel=.013*noise12(p*110.);
    float3 metal=mix(float3(.055,.106,.177),float3(.49,.58,.69),.37+.27*cos(16.*q.x+9.*q.y)+bevel);
    metal+=float3(.62,.83,1.)*.44*exp(-abs(.03+p.y-q.x*.48)*44.);
    float shoulder=box11(rotate2(q-float2(.357,.236),-.33),float2(.126,.106),.048);
    float plate=box11(float2(q.x,p.y-.358),float2(.288,.132),.061);
    float chassis=min(shoulder,plate);
    c=mix(c,metal*(.64+.55*smoothstep(-.025,-.006,chassis)),border11(chassis)*smoothstep(.264,.312,length(p)));
    float jacket=border11(chassis)*smoothstep(.286,.326,length(p));
    c+=jacket*(.16*light+.24)*exp(-abs(chassis+.011)*391.);
    c*=1.-jacket*.71*(1.-smoothstep(.001,.005,abs(chassis+.022)));
    float vent=box11(q-float2(.154,.403),float2(.063,.03),.011);
    c=mix(c,mix(.035*light,.47*light,smoothstep(.1,.9,sin(p.x*444.+p.y*115.))),border11(vent));
    float joint=length(q-float2(.401,.231));
    float core=length(p-float2(0.,.394));
    float r=min(core,joint);
    c=mix(c,metal*.3+light*(1.-smoothstep(.022,.032,r)+.89*exp(-abs(r-.051)*303.))*(.85+.15*sin(t*4.)),border11(r-.065));
    float pad=box11(q-float2(.326,.014),float2(.046,.097),.039);
    c=mix(c,metal*(.28+.78*smoothstep(-.038,-.012,pad)),border11(pad));
    c+=light*.89*exp(-abs(pad+.017)*310.);
    return c;
}

fragment half4 felineColor(Relief in [[stage_in]],constant Params& u [[buffer(0)]],texture2d<float> coat [[texture(0)]],texture2d<float> backdrop [[texture(1)]]) {
    constexpr sampler sampleCoat(coord::normalized,address::clamp_to_zero,filter::linear);
    float2 p=in.plane,uv=in.uv;
    float time=u.screen.z;
    bool paper=u.simulation.x==8.;
    float2 eye=p.x<0 ? float2(-.138,-.047) : float2(.128,-.038);
    float2 radius=float2(.056,.045);
    float2 mouth=float2(0,.185);
    uv=(p+float2(0,.058))/.81+.5;
    float2 d=(p-eye)/radius;
    bool custom=u.art.y>.5;
    float2 a=float2(-.138,-.047),b=float2(.128,-.038),m=float2(0,.185);
    float2 col=b-a,row=m-a;
    float2x2 inverseRig=float2x2(float2(row.y,-col.y),float2(-row.x,col.x))/(col.x*row.y-row.x*col.y);
    float2x2 rig=float2x2(u.eyes.zw-u.eyes.xy,u.mouth.xy-u.eyes.xy)*inverseRig;
    if(custom)uv=u.eyes.xy+rig*(p-a);
    float edge=length(d);
    float blink=smoothstep(.01,1.,u.pose.w);
    float2 direction=float2(u.motion.x,-u.motion.y);
    float2 gaze=clamp(direction,float2(-.038),float2(.038))*(1.-smoothstep(.26,1.05,edge))*.32;
    uv-=gaze/.81;
    float4 texel=coat.sample(sampleCoat,uv);
    float3 color=texel.rgb;
    if(paper)color=floor(color*5.+.5)/5.;
    if(custom && any(abs(uv-.5)>.5))texel.a=0.;
    if(edge<1.30) {
        float mask=1.-smoothstep(.93,1.28,edge);
        float curve=.16-.30*d.x*d.x-.25*u.caress.z*(1.-d.x*d.x);
        float aperture=(1.-blink)*1.55;
        float eyelid=smoothstep(-.05,.025,abs(d.y-curve)-aperture);
        float2 lid=float2(d.x*radius.x/1.5,-radius.y*1.41+.39*radius.y*d.y);
        float3 fur=coat.sample(sampleCoat,(eye+float2(0,.058))/.81+.5+lid).rgb;
        if(custom)fur=coat.sample(sampleCoat,u.eyes.xy+rig*(eye-a+lid)).rgb;
        if (!paper) {
            float2 under=float2(d.x*radius.x/1.5,radius.y*1.48+.32*radius.y*d.y);
            float3 low=coat.sample(sampleCoat,(eye+float2(0,.058))/.81+.5+under).rgb;
            if(custom)low=coat.sample(sampleCoat,u.eyes.xy+rig*(eye-a+under)).rgb;
            fur=mix(fur,low,smoothstep(-.08,.12,d.y-curve));
        }
        float lashDist=abs(d.y-curve+aperture);
        fur*=1.-.55*exp(-lashDist*5.);
        color=mix(color,fur,mask*eyelid);
        float lash=1.-smoothstep(.014,.097,lashDist);
        color=mix(color,float3(.09,.045,.04),mask*lash*blink);
        float glint=bump(d-float2(-.22,-.24)-direction*6.,float2(.069,.079));
        color+=float3(.53,.77,1.)*glint*(1.-blink);
        if (!paper) {
            float2 sphere=d-direction*5.;
            float halo=exp(-abs(length(sphere)-.61)*17.);
            float3 caustic=float3(.24,.64,.91)*halo*smoothstep(.05,.65,sphere.y);
            caustic+=float3(.89,.94,1.)*bump(sphere+float2(.26,.19),float2(.115,.044));
            caustic+=float3(.64,.86,1.)*bump(sphere-float2(.13,-.26),float2(.033,.054));
            color+=caustic*.46*(1.-blink);
        }
    }
    float jaw=articulation(u);
    float2 lip=p-mouth;
    if(abs(lip.x)<.129 && abs(lip.y)<.111 && jaw>.001) {
        float width=(.042+.021*jaw+.006*u.mood.x+.010*u.face.y)*(1.-.15*u.speech.x);
        float x=lip.x/max(width,.025), xx=x*x;
        float bell=sqrt(saturate(1.-xx));
        float curl=(-.006*u.mood.x+.004*u.mood.y)*xx;
        float center=.022*jaw+curl+.0052*(1.-exp(-xx*7.))-.012*jaw*min(1.,xx);
        float height=(.034+.005*u.speech.x-.004*u.speech.z)*jaw*(1.-.23*min(1.,xx));
        float edge=max(abs(lip.y-center)-height*bell,(abs(x)-1.)*width);
        float y=saturate(.5+.5*(lip.y-center)/max(height,.001));
        float light=smoothstep(.20,.87,y);
        float3 inner=mix(float3(.072,.025,.031),float3(.325,.087,.12),light);
        // Tongue is visible only deep in an open mouth and remains in shadow.
        float tip=.75-.095*u.speech.w+.22*xx-.014*sin(x*3.);
        float3 pink=mix(float3(.42,.105,.128),float3(.736,.315,.346),smoothstep(.0,.25,y-tip));
        pink*=1.-.17*exp(-xx*63.);
        inner=mix(inner,pink,smoothstep(tip-.107,tip+.084,y)*smoothstep(.21,.78,jaw));
        inner*=.59+.41*smoothstep(.0,.58,bell);
        float activity=smoothstep(.0,.22,jaw);
        color*=1.-.16*activity*bump(float2(lip.x,lip.y-center-height*bell),float2(.064,.013));
        float aa=paper?.0018:.0049;
        color*=1.-activity*.27*exp(-abs(edge)*121.);
        color=mix(color,inner,(1.-smoothstep(-aa,aa,edge))*activity);
    }
    float rim=pow(max(0.,1.-in.normal.z),2.);
    float3 light=normalize(float3(-.45+.35*sin(time),-.65,1.));
    float shading=dot(in.normal,light);
    float3 ice=float3(.32,.69,1.);
    float3 gold=float3(1.,.52,.26);
    float3 accent=mix(ice,gold,smoothstep(-.25,.25,p.x));
    if(!paper) {
        color*=1.+.15*(shading-.7)+.047*u.face.z;
        color+=accent*rim*.24;
        color+=accent*.035*u.mood.w*exp(-abs(in.depth-.16)*20.);
    }

    float fade=(1.-smoothstep(.63,1.05,abs(p.x)))*(1.-smoothstep(.463,.506,abs(p.y)));
    color=mix(float3(.007,.017,.033),color,texel.a);
    float blend=smoothstep(.0,1.,u.vista.z);
    int first=int(u.vista.x),second=int(u.vista.y);
    float3 foreground=color;
    if(custom) color=mix(float3(.008,.017,.035),color,texel.a);
    if(second!=0 || (first!=0 && blend<1.)){
        float2 scene=(in.position.xy-.5*u.screen.xy)/u.screen.y;
        scene+=float2(.055*u.pose.x,.034*u.pose.y);
        float2 ear=float2(abs(p.x),p.y);
        float earMask=1.-smoothstep(.0,.048,max(max(ear.x-.326+.10*(ear.y+.392),-ear.y-.431),-ear.y-.96*ear.x-.082));
        earMask*=smoothstep(.061,.16,-p.y);
        float radius=length((p-float2(0,.021))*float2(.993,.993));
        float tuft=.013*(noise12(p*104.)-.5)+.011*(noise12(p*39.)-.5);
        float coatMask=texel.a;
        if(custom)coatMask=texel.a;
        float3 sky=blend<1.?vista12(scene,first,time,color):color;
        sky=mix(sky,vista12(scene,second,time,color),blend);
        float fadeIn=mix(float(first!=0),float(second!=0),blend);
        float3 key=mix(key13(first),key13(second),blend);
        float side=mix(first==4 || first==1 ? 1.:-1.,second==4 || second==1 ? 1.:-1.,blend);
        float facing=dot(in.normal,normalize(float3(side,-.57,.10)));
        float3 fill=mix(float3(.74,.81,1.),key,saturate(.47+.45*facing));
        float contour=smoothstep(.195,.376,radius);
        float glow=.08+.88*smoothstep(.08,.41,p.x*side-.34*p.y);
        if(!paper){
            float3 lit=color*(.46+.58*fill)+.028*key;
            lit+=key*(.074+.48*contour)*glow*(.7+tuft*21.);
            lit+=sky*.155*contour;
            float3 hot=max(float3(0.),lit-.86);
            lit-=hot*hot/(hot+.18);
            lit+=key*.19*glow*(1.-blink)*bump(d+float2(-side*.41,.15),float2(.164,.26));
            color=mix(color,lit,fadeIn);
        }
        color=mix(sky,color,coatMask);
        color+=fadeIn*glow*key*.106*exp(-abs(radius-.368)*14.);
        color*=1.-fadeIn*.27*smoothstep(.31,.65,length(scene*float2(.66,1.)));
    }
    if(u.art.x>0.) {
        constexpr sampler bg(coord::normalized,address::clamp_to_edge,filter::linear);
        float2 st=in.position.xy/u.screen.xy-.5;
        float ratio=(u.screen.x/u.screen.y)*float(backdrop.get_height())/float(backdrop.get_width());
        st*=min(float2(1.),float2(ratio,1./ratio))*.968;
        st+=.5+u.pose.xy*.023;
        float3 view=backdrop.sample(bg,st).rgb;
        view*=.89-.33*dot(st-.5,st-.5);
        float alpha=texel.a;
        float3 light=backdrop.sample(bg,float2(.5,.28)).rgb;
        color=mix(color,mix(view,foreground*(.90+.17*light),alpha),smoothstep(0.,1.,u.art.x));
    }
    if(!paper)color=wardrobe(p,color,u.costume,u.screen.z);
    if(!paper && u.vista.w>.001)color=mix(color,robot12(p,color,time),u.vista.w);
    return half4(half3(color),1.);
}

struct Particle {
    float2 point;
    float2 velocity;
    float4 radiance;
    float code;
};
kernel void integrate(uint index [[thread_position_in_grid]], constant Params &u [[buffer(0)]], device Particle *particles [[buffer(1)]]) {
    int style=int(u.simulation.x);
    Dot out;
    float t=u.screen.z, scale=u.screen.w;
    float aspect=u.screen.x/u.screen.y;
    float i=float(index),r=hash(i+1),s=hash(i+9283),n=hash(i+871);
    float3 tint=mix(float3(.065,1,.47),float3(.02,.96,.92),u.mood.z*.85);
    tint=mix(tint,float3(.32,1,.21),u.mood.x*.66);
    tint=mix(tint,float3(.09,.65,1),u.mood.y*.88);
    if(style==4) tint=mix(float3(.19,.54,1.),float3(.82,.31,1.),u.mood.x+.3*u.face.x);
    if(style==5) tint=mix(float3(1.,.33,.068),float3(1.,.72,.12),u.mood.x+.3*u.face.x);
    float2 pos;
    float size=1;
    float3 color=0;
    out.glyph=-1;
    // Each row runs from one screen edge through the facial relief to the other.
    float column=fmod(i,512.);
    float row=floor(i/512.);
    float across=(column-255.5)/128.;
    float lane=abs(across);
    float side=sign(across);
    float baseY=(row+.5)/128.-1.;
    float border=smoothstep(.47,1.28,lane);
    float flow=t*.68+u.motion.z*.7;
    float wave=sin(6.5*baseY+3.3*lane+flow+side)+.46*cos(13.*baseY-5.*lane+t);
    float lift=.16*u.mood.w+.065*u.motion.z+.045*u.motion.w;
    float warp=(.058+lift)*wave;
    float y=baseY+(n-.5)*.004;
    float z=sqrt(max(0.,1.-y*y));
    float strip=clamp(lane+(r-.5)*.006,0.,1.);
    float a=side*strip*1.40;
    float x=sin(a)*z*(.61+.122*smoothstep(-.83,.02,y));
    float front=z*cos(a);
    if(style==4) {
        x*=.76+.28*smoothstep(-.64,.3,y);
        y+=.24*pow(abs(x),2.)*smoothstep(.15,.65,y);
    } else if(style==5) {
        x*=1.06+.17*smoothstep(-.55,.10,y);
        y*=.93;
    }
    float2 projected;
    {
        float absX=abs(x);
        float smile=u.mood.x, worry=u.mood.y, ask=u.mood.z;
        float jaw=u.face.x;
        float width=.229+smile*.053+u.face.y*.13;
        float lipX=absX/width;
        float line=-.411+(.038+.09*smile-.09*worry)*min(1.,lipX*lipX);
        float lipY=y-line;
        float mouth=clamp(1.-lipX*lipX,0.,1.);
        float open=.009+.107*jaw;
        float slope=style==4 ? .38 : (style==5 ? -.09:.125);
        float eyeLine=.113+(absX-.275)*slope;
        float2 eye=float2(absX-.275, y-eyeLine);
        float eyeWidth=style==4 ? .19 : (style==5 ? .132:.161);
        float lid=max(.045,1.-u.pose.w);
        float eyeH=(style==4 ? .055 : (style==5 ? .122:.083));
        eyeH*=lid*(1.+.27*ask-.13*smile+.075*u.face.z);
        float eyeShape=length(eye/float2(eyeWidth,eyeH));
        float brow=.244+.038*ask*sign(x)+.028*u.face.z-.055*pow(abs(absX-.267)/.18,2.)+worry*(.27-absX)*.37;
        float ridge=bump(float2(absX-.275,y-brow),float2(.16,.025));
        float d=depth(x,y,front);
        float dx=depth(x+.008,y,front)-d;
        float dy=depth(x,y+.008,front)-d;
        float3 normal=normalize(float3(-dx*125.+x*1.45,-dy*125.+y,max(.15,front)));
        float key=max(0.,dot(normal,normalize(float3(-.45,.72,.48))));
        float rim=pow(1.-abs(normal.z),2.);
        float value=.119+.62*key+.32*rim;
        value*=.74+.48*r;
        value*=.8+.2*cos(row*1.57);
        value+=ridge*.79;
        value+=.29*bump(float2(x+.026,y+.061),float2(.039,.126));
        value+=.34*bump(float2(x+.019,y+.151),float2(.067,.041));
        value*=1.-.85*bump(eye,float2(.19,.096));
        value*=1.-.98*bump(float2(absX-.077,y+.193),float2(.046,.024));
        float shine=0;
        if(eyeShape<1.12) {
            float2 center=float2(sign(x)*.258,.113)+u.motion.xy;
            float2 offset=float2(x,y)-center;
            float radius=style==5 ? .091:.064;
            float pupil=length(offset)/radius;
            value=(.16+.19*r)*lid;
            if(pupil<1.) value=(.44+.42*cos(atan2(offset.y,offset.x)*23.))*.78*lid;
            if(pupil<.59) value=.001;
            if(pupil>.90 && pupil<1.02)shine=.84;
            if(eyeShape>.94)shine=.65;
            shine+=1.3*bump(offset+float2(.016,-.018),float2(.013));
            shine+=.62*bump(offset-float2(.019,-.018),float2(.006));
        }
        if(style==4) {
            float mask=abs(y-.32-.17*cos(6.*x));
            value+=.86*exp(-mask*86.);
        }
        if(style==5) {
            value+=.67*bump(float2(absX-.39,y+.097),float2(.115,.068));
        }
        if(lipX<1.05) {
            float edge=abs(lipY)-open*sqrt(mouth);
            value+=1.42*mouth*exp(-abs(edge)*36.);
            if(edge<0.)value=.002;
        }
        y-=.068*jaw*smoothstep(.31,.62,-y);
        d+=.024*ridge;
        float2 xz=rotate2(float2(x,d),u.pose.x);
        float2 yz=rotate2(float2(y,xz.y),u.pose.y);
        pos=rotate2(float2(xz.x,yz.x),u.pose.z);
        projected=pos;
        float scan=pow(max(0.,cos(y*4.3+t*2.1)),28.);
        value+=scan*.07;
        color=(tint*value+float3(.77,1,.93)*shine)*(.85+.15*sin(2.*t+n*6.28));
        size=(1.7+r*1.48+shine)*scale;
    }
    float width=max(1.18,aspect*1.18);
    float centerPull=pow(abs(baseY),3.)+.22*smoothstep(.8,1.,abs(baseY));
    float leak=smoothstep(.49,1.12,lane+centerPull*.54+warp*.45);

    float cycle=fract(t*(.11+.066*sin(row*1.2))+r*.55+s*.45);
    float migration=smoothstep(.64,1.,cycle)*(1.-smoothstep(.94,1.,cycle));
    float boundary=clamp(leak+(migration-.32)*.52*sin(leak*3.14159),0.,1.);
    float travel=max(0.,lane-.67);
    float pathX=side*(.63*z*min(1.,lane*1.5)+travel*(width-.55*z)/1.29);
    float pathY=baseY*(1.+.35*travel)+warp*(.53+.57*travel);
    pathY+=.19*sin(pathX*3.1+t*.8)*sin(3.14159*travel*.72);
    pathY+=.04*sin(pathX*8.+t*1.63+baseY*7.);
    float2 field=float2(pathX,pathY);
    pos=mix(projected,field,boundary);
    float fine=sin(lane*11.-t*1.6+baseY*4.);
    pos.y+=(s-.5)*(.008+boundary*.017);
    pos+=float2(.13*wave,.13*fine)*lift*(.2+border);
    float filament=pow(.5+.5*sin(row*1.095),6.);
    float current=pow(.5+.5*cos(9.*lane-3.4*t+2.*baseY+side),8.);
    float density=.043+.34*filament+.24*current;
    float filamentGlow=exp(-32.*abs(sin(row*.367+1.3)));
    density+=filamentGlow*(.22+.59*current);
    float3 threadColor=tint*density*(.54+.46*r);
    color=mix(color,threadColor,boundary);
    color+=tint*(.1+current*.23)*sin(boundary*3.14159);
    size=mix(size,(1.3+1.26*filament)*scale,boundary);
    // Typeset digits directly on the same flowing surface.
    if(fmod(column,4.)==1. && fmod(row,4.)==1. && (lane>.62 || s>.82)) {
        out.glyph=floor(hash(i+floor(t*2.))*12.);
        size=(5.3+3.6*boundary)*scale;
        color*=1.7;
    }
    if(style==4 || style==5) {
        if(style==4) pos.x+=boundary*.26*sin(3.*t+baseY*4.);
        if(style==5) {
            float flame=.17*(.5+.5*sin(t*2.+x*23.))*smoothstep(.25,.92,y);
            pos.y+=flame+boundary*(.12*sin(7.*lane+t*3.));
        }
    }
    if(style==6 || style==7) {
        // Closed parametric paths, swept by separate particle strands.
        float phase=6.2831853*(column+r*.48)/512.;
        float band=6.2831853*(row+s*.5)/256.;
        float energy=u.face.x+.42*u.face.z+.22*u.motion.w;
        float3 v;
        float filamentEnergy=pow(.5+.5*cos(band*24.+phase*3.+t*1.6),5.);
        if(style==6) {
            float latitude=asin(baseY);
            float swirl=phase+sin(3.*latitude+t*1.5)*.38;
            float radius=.73+.075*sin(swirl*5.+latitude*8.+t*2.)+.075*cos(latitude*9.-t*1.65);
            radius+=.14*energy*cos(latitude*6.+t*3.)+.06*u.mood.z;
            v=radius*float3(cos(swirl)*cos(latitude),baseY,sin(swirl)*cos(latitude));
            v.xy=rotate2(v.xy,.21*sin(t*.58));
            tint=mix(float3(.08,.71,1.),float3(.72,.11,1.),.5+.48*sin(latitude*3.+t*.58+u.mood.x));
        } else {
            float spin=phase+t*.21;
            float tube=.115+.045*sin(phase*9.+t*2.)+energy*.065;
            float wind=band+phase*4.+t;
            float radius=.59+.26*cos(spin*3.)+tube*cos(wind);
            v=float3(radius*cos(2.*spin),radius*sin(2.*spin),.28*sin(3.*spin)+tube*sin(wind));
            v.xy=rotate2(v.xy,-t*.29);
            tint=mix(float3(1.,.12,.42),float3(1.,.72,.11),.5+.49*sin(phase*3.+t));
        }
        v.xz=rotate2(v.xz,u.pose.x+.22*sin(t*.62));
        v.yz=rotate2(v.yz,u.pose.y+.25*cos(t*.54));
        pos=v.xy;
        float corona=smoothstep(.884,1.,n);
        pos+=corona*float2(sin(band+t),cos(phase+t))*(.55+energy*.24);
        color=tint*(.15+.79*filamentEnergy+.19*energy)*(.74+.49*v.z)*(1.-.87*corona);
        size=scale*(1.45+r*.91);
        out.glyph=-1;
    }
    if(style>=8) {
        float2 sheet=float2((column+r)/512.-.5,(row+s)/256.-.5);
        sheet*=float2(max(1.14,aspect)*1.26,1.24);
        float radius=length(sheet);
        float strength=smoothstep(.22,.445,radius);
        float side=smoothstep(-.39,.39,sheet.x);
        float frequency=9.*sheet.x+1.72*t+row*.017;
        sheet.y+=strength*(.046+.026*u.face.z)*sin(frequency+sheet.y*6.);
        sheet.x+=strength*.016*cos(13.*sheet.y+t);
        float height=catHeight(sheet)+strength*(.075*sin(frequency)+.09*n);
        float2 clip=catProjection(sheet,height,u);
        float unit=.90*min(1.,aspect/1.03);
        pos=clip*float2(aspect,1.)/unit;
        float flare=pow(.5+.5*sin(row*.69+sheet.x*9.-t),12.);
        float strand=pow(.5+.5*cos(3.*sheet.x+t*.31+row*.44),8.);
        float3 ice=float3(.18,.64,1.);
        float3 amber=float3(1.,.48,.25);
        float3 glow=mix(ice,amber,clamp(side+.35*sin(row*.31),0.,1.));
        float fade=1.-smoothstep(.76,1.12,abs(clip.y));
        color=glow*fade*(.013+.62*flare*strand)*strength*(.64+u.face.z*.8);
        size=scale*(.78+1.83*r+1.3*flare);
        if(n>.997) {
            size=scale*(5.+22.*s);
            color=glow*strength*fade*(.023+.061*r);
        }
        float scenery=mix(float(u.vista.x!=0.),float(u.vista.y!=0.),smoothstep(0.,1.,u.vista.z));
        color*=1.-.89*scenery;
        if(style==8)color*=.36;
        out.glyph=-1;
    }

    if(style<8){
        float radius=length(pos);
        float waveFront=.94*exp(-abs(radius-(1.-u.mood.w)*1.44)*14.)*u.mood.w;
        float response=waveFront+.27*u.caress.w;
        color+=response*color.gbr*.40;
        color+=response*color.brg*.45;
        pos*=1.+.025*response;
    }
    float2 delta=pos-u.touch.xy;
    float distance=length(delta);
    float2 direction=delta/max(.001,distance);
    float force=u.touch.z;
    float ripple=exp(-pow(abs(distance-u.touch.w*1.38)/.095,2.))*exp(-2.45*u.touch.w);
    float vortex=force*exp(-distance*distance*6.8)*smoothstep(0.,.16,distance);
    float2 curl=float2(-direction.y,direction.x);
    pos+=direction*(vortex*(.057+.098*boundary+.032*r)+ripple*.052)+curl*(vortex*(.045+.065*s));
    float3 touchLight=style==9 ? float3(1.,.60,.32)*(.03+.47*smoothstep(.46,.86,length(pos))) : float3(.28,1.,.81);
    color+=touchLight*(ripple*.58+vortex*.43)*(.32+.68*n);
    size*=1.+.32*ripple+.24*vortex;
    color*=1.-smoothstep(.94,1.14,abs(pos.y));
    Particle particle=particles[index];
    float dt=clamp(u.simulation.y,.001,.034);
    float spring=22.+n*12.;
    if(u.simulation.z>.5 || u.simulation.w>.5) {
        particle.point=pos;
        particle.velocity=0;
    } else {
        // Analytically damped spring. The eyes and mouth stay locked to speech.
        float2 offset=particle.point-pos;
        float2 impulse=particle.velocity+spring*offset;
        float damping=exp(-dt*spring);
        float faceLock=style<6 ? (1.-boundary)*.93 : .14;
        particle.point=pos+(offset+dt*impulse)*damping*(1.-faceLock);
        particle.velocity=(particle.velocity-dt*spring*impulse)*damping*(1.-faceLock);
    }
    particle.radiance=float4(color,max(1.,size));
    particle.code=out.glyph;
    particles[index]=particle;
}
vertex Dot project(uint index [[vertex_id]], constant Params &u [[buffer(0)]], device const Particle *particles [[buffer(1)]]) {
    Particle p=particles[index];
    Dot out;
    float aspect=u.screen.x/u.screen.y;
    float2 unit=float2(1./aspect,1.)*.90*min(1.,aspect/1.03);
    out.position=float4(p.point*unit,0.,1.);
    out.color=p.radiance.xyz;
    out.size=p.radiance.w;
    out.glyph=p.code;
    return out;
}
fragment half4 illuminate(Dot dot [[stage_in]],float2 uv [[point_coord]]) {
    float brightness=1.-smoothstep(.12,.5,length(uv-.5));
    if(dot.glyph>=0.) {
        constexpr uint glyphs[12]={31599,11415,29671,29647,23497,31183,31215,29257,31727,31695,1488,18624};
        uint2 pixel=uint2(uv*float2(5.,6.));
        if(pixel.x==0||pixel.x>3||pixel.y>=5)discard_fragment();
        brightness=float((glyphs[uint(dot.glyph)%12]>>(pixel.y*3+pixel.x-1))&1u);
    }
    return half4(half3(dot.color*brightness),1.);
}
