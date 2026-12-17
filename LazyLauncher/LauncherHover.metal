#include <metal_stdlib>
using namespace metal;

// All distances are fractions of the original icon width, with y pointing up.
struct HoverUniforms {
    float4 canvas;   // centre in pixels, pixels per icon, elapsed seconds
    float4 motion;   // displacement, scale, angle
    float4 effect;   // strength, shader index, icon aspect correction
    float4 interaction; // local pointer, exit progress, transition envelope
};

vertex float4 hoverVertex(uint index [[vertex_id]]) {
    constexpr float2 corners[] = {float2(-1,-1), float2(3,-1), float2(-1,3)};
    return float4(corners[index], 0, 1);
}

static float hash(float2 p) {
    float3 q = fract(p.xyx * float3(.1031, .1030, .0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

static float noise(float2 p) {
    float2 i = floor(p), f = fract(p);
    f = f * f * (3 - 2 * f);
    return mix(mix(hash(i), hash(i + float2(1,0)), f.x),
               mix(hash(i + float2(0,1)), hash(i + 1), f.x), f.y);
}

static float turbulence(float2 p) {
    const float2x2 turn = float2x2(float2(1.68,1.22), float2(-1.22,1.68));
    float result = 0, weight = .535;
    for (int i = 0; i < 4; ++i) {
        result += weight * noise(p);
        p = turn * p + 8.19;
        weight *= .5;
    }
    return result;
}

// Both layers use premultiplied color. Overlapping flames and spray fade
// together and never change the user's opacity setting for the icon.
static float4 over(float4 front, float4 back) {
    return front + back * (1 - front.a);
}

static float4 tint(float3 rgb, float alpha) {
    return float4(rgb * alpha, alpha);
}

static float4 fire(float2 p, float t, bool front) {
    float rim = smoothstep(.18, .52, abs(p.x));
    float y = p.y + .52 - .34 * p.x * p.x + .05 * (noise(float2(p.x * 9, t * 1.8)) - .5);
    float2 uv = float2(p.x * 5.7, y * 2.25 - t * 1.94);
    if (front) uv += 17.63;
    // Advect finer detail through a slower moving curl field. Hot filaments
    // stretch upward and break apart as they reach the cooler tips.
    float curl = turbulence(uv * .66 + float2(t * .22, t * .46));
    uv.x += (curl - .5) * (1.7 + 1.1 * y);
    uv.y += .44 * noise(uv + 2.0);
    float n = turbulence(uv);
    float filaments = turbulence(uv * float2(2.4,1.45) + n * 2.9);
    float fuel = n * .74 + filaments * .26;
    float height = front ? .14 + .37 * rim : 1.16 - .2 * rim;
    float heat = height - y + (fuel - .5) * (front ? .85 : 1.33);
    heat -= .62 * smoothstep(.72, 1.02, p.y);
    heat -= 1.7 * smoothstep(.47, .77, abs(p.x + .09 * (curl - .5)));
    float root = smoothstep(-.02, .10, y + .09 * (n - .5));
    float temp = saturate(.12 + heat * (front ? 2.08 : 1.19) + .36 * (filaments - .5));
    float3 hue = mix(float3(.82,.09,.005), float3(1,.46,.018), smoothstep(0.,.42,temp));
    hue = mix(hue, float3(1,.87,.25), smoothstep(.34,.79,temp));
    hue = mix(hue, float3(1,1,.89), smoothstep(.75,1.,temp));
    float opacity = smoothstep(-.115,.115, heat) * root;
    return tint(hue, front ? opacity * .91 : opacity);
}

static float4 embers(float2 p, float t, float pixel) {
    float4 result = 0;
    for (int i = 0; i < 23; ++i) {
        float2 seed = float2(float(i), 3.4);
        float age = fract(t * (.94 + .87 * hash(seed)) + hash(seed + 1));
        float x = (hash(seed + 2) - .5) * 1.23 + .064 * sin(7 * age + float(i));
        float2 d = p - float2(x, -.37 + 1.36 * age);
        float radius = (.01 + .016 * hash(seed + 3)) * (1 - .68 * age);
        float dist = length(float2(d.x - .2 * d.y, d.y * .54));
        float alpha = (1 - smoothstep(radius - pixel * .6, radius + pixel * .6, dist));
        alpha *= 1 - smoothstep(.53, .99, age);
        result = over(tint(float3(1, .94 - age * .44, .36), alpha), result);
    }
    return result;
}

static float surface(float x, float t) {
    float a = x * 5.32 - 5.61 * t;
    float swell = pow(.5 - .5 * cos(a), 4.0);
    float chop = turbulence(float2(x * 8 - t * 6, t * 2.5)) - .5;
    return -.21 + .08 * sin(a) + .278 * swell + .135 * chop + .03 * sin(2 * a + t);
}

static float4 spray(float2 p, float t, float pixel) {
    float4 result = 0;
    for (int i = 0; i < 28; ++i) {
        float2 seed = float2(float(i), 8.73);
        float duration = .42 + .35 * hash(seed);
        float age = fract(t / duration + hash(seed + 1));
        float birth = t - age * duration;
        float vx = .54 * (hash(seed + 2) - .36);
        float x = 1.12 * (fract(birth / 1.12 + .5) - .5) + age * vx + .15 * (hash(seed + 7) - .5);
        float h = .10 + .5 * hash(seed + 3);
        float y = .04 + 4 * h * age * (1 - age) - age * .28;
        float2 d = p - float2(x,y);
        d.x -= d.y * vx;
        d.y *= .95 - .42 * abs(2 * age - 1);
        float r = .008 + .023 * hash(seed + 4);
        float alpha = (1 - smoothstep(r - pixel * .6, r + pixel * .6, length(d)));
        alpha *= smoothstep(0., .13, age) * (1 - smoothstep(.72, 1., age));
        float2 uv = d / r;
        float glint = exp(-6 * length_squared(uv - float2(-.28,.42)));
        float rim = smoothstep(.38, .98, length(uv));
        float3 rgb = mix(float3(.025,.39,.69), float3(.44,.94,1), rim + .25 * (1 - uv.y));
        result = over(tint(saturate(rgb + glint), alpha * .97), result);
    }
    return result;
}

static float4 water(float2 p, float t, float pixel, thread float2 &refraction) {
    float crest = surface(p.x, t);
    float depth = crest - p.y;
    float slope = (surface(p.x + .01, t) - crest) * 100;
    float2 flow = float2(p.x * 5.0 - t * 3.2, p.y * 8.0 + t);
    float ripples = turbulence(flow + float2(depth * .8, sin(t + p.x * 7.0) * .5));
    float foam = turbulence(flow * 3.1 + ripples);
    float bottom = -.54 + pow(abs(p.x) * 1.52, 4.) * .34 + .07 * (ripples - .5);
    float top = depth + .08 * (ripples - .5) + .021 * (foam - .5);
    float edge = min(top, p.y - bottom);
    float mask = smoothstep(-pixel, pixel, edge);
    float rim = exp(-abs(edge) * 44);
    float highlight = pow(saturate(1 - abs(.45 - ripples) * 3.2), 5.);
    float light = .12 + .57 * ripples + .23 * cos(13 * depth + ripples * 4);
    float3 rgb = mix(float3(.012,.19,.52), float3(.13,.88,1), saturate(light));
    rgb += float3(.32,.68,.78) * highlight * .63;
    rgb += float3(.83,.99,1) * rim * (.74 + foam);
    rgb += float3(.75,.85,.96) * smoothstep(.43, .76, foam) * exp(-abs(top) * 9);
    refraction = float2(.015 * slope + .059 * (ripples - .5),
                        .039 * sin(22 * depth + ripples * 8)) * mask;
    return tint(saturate(rgb), mask * saturate(.55 + .22 * ripples + .55 * rim + .21 * highlight));
}

static float2 rotatePoint(float2 p, float angle) {
    float a = cos(angle), b = sin(angle);
    return float2(a*p.x - b*p.y, b*p.x + a*p.y);
}

static float iconEdge(float2 p) {
    float2 d = abs(p) - .285;
    return length(max(d, 0.)) + min(max(d.x, d.y), 0.) - .215;
}

static float4 electric(float2 p, float t, float pixel) {
    float d = iconEdge(p);
    if (abs(d) > .36) return 0;
    float2 dir = p / max(.01, length(p));
    float path = d - .056;
    float4 result = tint(float3(.17,.28,1.), exp(-abs(path)*10.)*.63);
    for (int i=0; i<3; ++i) {
        float phase = t * (5. + float(i)) + 9.17 * float(i);
        float2 flow = dir * (4.8 + i) + float2(phase, 1.7 * phase);
        float jitter = .42 * (turbulence(flow) - .5) + .038 * (noise(flow*8.) - .5);
        float dist = abs(path - jitter);
        float ribbon = exp(-dist * 34.);
        float arc = 1. - smoothstep(.003, .009 + pixel, dist);
        float strength = smoothstep(.06,.68,noise(dir * 2.4 + phase*.55));
        float3 rgb = mix(float3(.16,.27,1), float3(.22,.85,1), ribbon);
        rgb = mix(rgb, float3(1), arc);
        result = over(tint(rgb, saturate((.89*ribbon+arc)*strength)),result);
    }
    return result;
}

// Distances to two neighbouring ice crystals provide both facets and bright seams.
static float4 frost(float2 p, float t, float exitTime, float pixel) {
    float d = iconEdge(p);
    float4 ice = 0;
    if (abs(d)<.48) {
        float2 q = p*9.2;
        float a = 4., b = 4., seed = 0.;
        for (int x=-1; x<=1; ++x) for (int y=-1; y<=1; ++y) {
            float2 cell = floor(q)+float2(x,y);
            float2 pt = cell+.1+.8*float2(hash(cell),hash(cell+4.));
            float r = length(q-pt);
            if (r<a) { b=a; a=r; seed=hash(cell-2.); } else { b=min(b,r); }
        }
        float crystal = 1.-smoothstep(.012,.065+pixel*3.,b-a);
        float growth = smoothstep(0.,.58,t);
        float jagged = (seed-.5)*.11+.045*(noise(p*26.)-.5);
        float width = .025+.088*growth+.016*sin(3.*t+p.x*8.);
        float mask = 1.-smoothstep(width-.016,width+.019,abs(d)+jagged);
        float shine = exp(-pow(abs(p.x-.4*p.y-.62*sin(2.4*t))*13.,2.));
        float3 rgb = mix(float3(.14,.55,.91),float3(.83,.99,1),seed);
        ice = tint(saturate(rgb+.5*crystal+.31*shine),mask*(.72+.25*crystal)*(1.-exitTime));
    }
    // Shards separate on exit, inherit outward velocity and fall under gravity.
    for (int i=0;i<18;++i) {
        float n = hash(float2(i,3)), angle = i*2.39996;
        float2 dir=float2(cos(angle),sin(angle));
        float2 pos=dir*(.51/max(abs(dir.x),abs(dir.y))+.45*n*exitTime);
        pos.y += exitTime*(.27-.8*exitTime);
        float2 q=rotatePoint(p-pos,angle+exitTime*6.);
        float tri=abs(q.x)*.5+abs(q.y)*1.45;
        float m=1.-smoothstep(.026,.036+pixel,tri);
        ice=over(tint(float3(.78,.97,1), m*smoothstep(0.,.23,exitTime)),ice);
    }
    return ice;
}

static float4 smoke(float2 p, float t) {
    float h = (p.y+.55)/1.62;
    if (h<0. || h>1.) return 0;
    float x = p.x-.19*sin(4.4*h-t*2.)*h;
    float2 field = float2(x*3.4,h*4.8-t*1.25);
    float2 curl = float2(turbulence(field), turbulence(field+7.61))-.5;
    float n=turbulence(field+2.7*curl);
    float detail=turbulence(1.7*field+3.1*curl+1.9*n);
    float density=smoothstep(.15,.83,.66*n+.44*detail);
    float envelope=smoothstep(0.,.18,h)*(1.-smoothstep(.57,1.,h));
    envelope*=1.-smoothstep(.38,.93,abs(x+.19*curl.x));
    float3 grey=mix(float3(.16,.19,.27),float3(.9,.95,1.),detail);
    return tint(grey, envelope*density*.88);
}

static float4 vortex(float2 p, float t) {
    float r=length(p);
    float a=atan2(p.y,p.x)+t*3.9+10.*r;
    float2 st=float2(cos(a),sin(a));
    float plume=turbulence(st*2.4+float2(6.*r,t*.6));
    float arm=pow(.5+.5*cos(3.*a+plume*3.),3.);
    float ring=exp(-abs(r-.56+.07*st.y)*32.);
    float mask=(1.-smoothstep(.5,.91,r))*smoothstep(.07,.36,r);
    float3 rgb=mix(float3(.18,.04,.62),float3(.79,.42,1),plume);
    rgb+=float3(.52,.75,.91)*(ring+arm*plume);
    return tint(saturate(rgb), mask*saturate(.34+arm*.68+ring));
}

static float star(float2 p, float r, float pixel) {
    float2 q=abs(p)/max(pixel,r);
    float ray=exp(-2.2*(min(q.x,q.y)*4.+max(q.x,q.y)*.45));
    return saturate(exp(-dot(q,q)*3.)+ray*.95);
}

static float4 stardust(float2 p, float t, float pixel) {
    float4 dust=0;
    for (int i=0;i<32;++i) {
        float2 seed=float2(i,4.76);
        float age=fract(t*.96+hash(seed));
        float a=(t-age)*4.34+hash(seed+3.)*.8;
        float2 pos=float2(cos(a),sin(a))*(.58+.32*age*hash(seed+5.));
        pos.y+=.36*age-.43*age*age;
        float2 d=p-pos;
        float light=sin(M_PI_F*age);
        float r=.019+.046*hash(seed-2.);
        float core=star(d,r,pixel);
        float glow=exp(-length(d)*18.);
        float3 rgb=mix(float3(1,.52,.06),float3(1,.98,.79),sqrt(core));
        dust=over(tint(rgb,light*saturate(1.45*core+glow*.52)),dust);
    }
    return dust;
}

static float4 galaxy(float2 p, float t, float pixel, bool front) {
    float2 q=rotatePoint(p,-.47-.08*sin(1.8*t));
    if ((q.y<0.)!=front) return 0;
    q.y*=2.55;
    float r=length(q);
    float ring=exp(-abs(r-.73)*11.);
    float cloud=turbulence(rotatePoint(q, t*1.6+r*2.7)*6.);
    float3 rgb=mix(float3(.17,.18,1),float3(1.,.34,.93),cloud);
    float4 result=tint(saturate(rgb+cloud*ring*.53),ring*(.28+cloud*.79));
    for (int i=0; i<20;++i) {
        float angle=t*(1.9+.43*sin(float(i)))+i*2.39996;
        float2 d=q-float2(cos(angle),sin(angle))*(.71+.108*sin(float(i)*7.));
        d.y*=.44;
        float size=i==0 ? .086 : .016+.028*hash(float2(i,6.1));
        float core=star(d,size,pixel);
        float light=exp(-length(d)*22.);
        float3 tintColor=i%2==0 ? float3(.36,.86,1.) : float3(.94,.46,1.);
        result=over(tint(mix(tintColor,float3(1),core),saturate(core*1.38+light*.4)),result);
    }
    return result;
}

// Each fragment of the icon retraces its own flight and lands on its source tile.
static float4 butterflies(float2 local, float t, float strength, float pixel,
                          texture2d<float> icon, float2 aspect) {
    constexpr sampler imageSampler(coord::normalized, address::clamp_to_zero, filter::linear);
    float4 swarm=0;
    float cycle=sin(M_PI_F*fract(t*.54));
    float spread=cycle*cycle*min(1.,strength);
    if (spread<.002) return swarm;
    for (int i=0;i<64;++i) {
        float2 seed=float2(i%8,i/8);
        float2 tile=(seed+.5)/8.-.5;
        float n=hash(seed+19.);
        float angle=6.283*hash(seed);
        float side=tile.x<0 ? -1. : 1.;
        float2 dest=float2(side*(.15+.68*n),.19+.57*sin(angle));
        dest+=float2(.075*cos(7*t+angle),.085*sin(t*5+float(i)));
        float2 d=local-mix(tile,dest,spread);
        if (max(abs(d.x),abs(d.y))>.115) continue;
        d=rotatePoint(d,.59*sin(5*t+angle));
        float flap=.32+.68*abs(sin(t*13.+angle));
        float2 wing=float2(abs(d.x)/flap,d.y);
        float shape=min(length(wing-float2(.038,.023))-.036,
                        length(wing-float2(.026,-.026))-.027);
        float coverage=(1.-smoothstep(-pixel,pixel,shape))*smoothstep(.0,.32,spread);
        float4 source=icon.sample(imageSampler, tile*float2(1,-1)*aspect+.5, level(0));
        source.rgb=mix(source.rgb,float3(.72,.93,1.)*source.a,.16+.52*smoothstep(-.018,0.,shape));
        swarm=over(source*coverage,swarm);
    }
    return swarm;
}

// Tilt a plane in perspective. Invert the projected basis at each pixel so
// the far edge narrows when the pointer pulls the opposite corner forward.
static float2 tilted(float2 local, float2 tilt) {
    float2 s=sin(tilt), c=cos(tilt);
    float3 right=float3(c.x, 0., -s.x);
    float3 up=float3(-s.y*s.x, c.y, -s.y*c.x);
    float3 normal=cross(right,up);
    float3 ray=float3(local,-1.85);
    float3 hit=float3(0,0,1.85)-ray*(1.85*normal.z/min(-.1,dot(ray,normal)));
    return float2(dot(hit,right),dot(hit,up));
}

fragment float4 hoverFragment(float4 position [[position]],
                             constant HoverUniforms &u [[buffer(0)]],
                             texture2d<float> icon [[texture(0)]]) {
    constexpr sampler imageSampler(coord::normalized, address::clamp_to_zero, filter::linear);
    float pixel = 1.0 / u.canvas.z;
    float2 p = (position.xy - u.canvas.xy) * float2(pixel, -pixel);
    float t = u.canvas.w, strength = u.effect.x, amount = saturate(strength);
    int mode = int(u.effect.y);
    float2 pointer = u.interaction.xy;
    float2 local=rotatePoint((p-u.motion.xy)/u.motion.z,-u.motion.w);
    float2 original=local;
    float4 front=0, back=0;
    float shine=0, split=0, dissolve=0;
    float3 light=float3(1);
    // Keep the outside of the transparent panel cheap even on Retina displays.
    if (max(abs(p.x),abs(p.y))>1.18) return 0;
    switch (mode) {
        case 0: { // Splash
            float2 refraction, unused;
            front=over(spray(p,t,pixel),water(p,t,pixel,refraction));
            back=water(p*float2(-1,1)-float2(.01,.09),t+.17,pixel,unused);
            local+=refraction*strength;
            break;
        }
        case 1: { // Fire
            float halo=exp(-3.85*length_squared(p))*(.80+.095*sin(17*t));
            back=over(fire(p,t,false),tint(float3(1,.32,.01),halo));
            front=over(embers(p,t,pixel),fire(p,t,true));
            local.x+=.015*(noise(float2(p.x*14,p.y*17-t*5))-.5)*strength;
            break;
        }
        case 2: // Electric
            front=electric(local,t,pixel);
            break;
        case 3: // Freeze
            front=frost(local,t,u.interaction.z,pixel);
            light=float3(.66,.93,1);
            shine=.16+.18*smoothstep(.15,.55,length(local));
            break;
        case 4: { // Smoke
            back=smoke(p,t);
            float density=smoke(p*float2(-1,1)+float2(.05,.12),t+.66).a;
            front=tint(float3(.79,.87,.96), density*(.2+.67*smoothstep(.16,.58,length(p))));
            local.x+=.028*(density-.3)*strength;
            break;
        }
        case 5: { // Vortex
            back=vortex(p,t);
            float curl=saturate(1.+.065*strength-u.motion.z);
            local=rotatePoint(local,curl*3.1*exp(-length(local)*2.));
            front=back*curl*.36;
            break;
        }
        case 6: { // Liquid
            float2 wave=sin(local.yx*7.+t*float2(6.5,5.3))+.43*cos(local.yx*12.-t*4.);
            local+=strength*(wave*.046+float2(local.x,-local.y)*.063*cos(8.*t));
            float edge=abs(iconEdge(local));
            float glint=sin((local.x+local.y*.68)*10.+t*5.+wave.y*1.6);
            shine=.62*exp(-edge*26.)+.33*pow(saturate(glint),7.);
            light=float3(.73,.97,1.);
            back=tint(float3(.08,.72,.94),.46*exp(-edge*24.));
            break;
        }
        case 7: // Stardust
            front=stardust(p,t,pixel);
            back=tint(float3(1,.56,.05),.41*exp(-abs(iconEdge(local))*12.));
            break;
        case 8: // Magnetic
        case 11: { // Glass
            bool glass=mode==11;
            float2 tilt=glass ? .18*pointer+.11*float2(sin(2.*t),cos(2.4*t)) : .44*pointer;
            local=tilted(local,tilt*strength);
            float edge=abs(iconEdge(local));
            float2 ray=local-pointer*.4;
            if (glass) {
                float3 n=normalize(float3(local*.65+tilt,1));
                float3 reflected=reflect(float3(0,0,-1),n);
                float band=reflected.x+.51*reflected.y-.71*sin(t*2.7);
                shine=.11+.52*exp(-abs(band)*8.)+.25*exp(-abs(band-.22)*30.);
                shine+=.78*exp(-edge*47.);
                local*=1.-strength*.14*exp(-edge*16.);
                split=.024*exp(-edge*13.);
                light=mix(float3(.62,.85,1.),float3(1,.91,.94),saturate(.5+band));
                back=tint(light, exp(-edge*34.)*.81);
            } else {
                shine=.33*exp(-dot(ray,ray)*13.);
                back=tint(float3(.04,.07,.12),.44*exp(-max(0.,iconEdge(original+pointer*.13))*15.));
            }
            break;
        }
        case 9: { // Bounce
            float phase=fract(t/.88);
            float compress=sin(M_PI_F*saturate((phase-.8)*5.));
            float stretch=.15*compress-.043*sin(M_PI_F*saturate(phase/.8));
            float k=1.+strength*stretch;
            local*=float2(1./k,k);
            float2 shadow=float2(p.x,p.y+.515)*float2(2.1,19.);
            back=tint(float3(.01,.018,.06),exp(-dot(shadow,shadow))*saturate(.48-u.motion.y));
            break;
        }
        case 10: // Galaxy
            front=galaxy(p,t,pixel,true);
            back=galaxy(p,t,pixel,false);
            break;
        case 12: { // Glitch
            float tick=floor(t*10.);
            float stripe=hash(float2(floor(local.y*17.),tick));
            float skew=(stripe-.5)*.24*step(.68,stripe);
            local.x-=strength*skew;
            split=.018+.035*step(.8,stripe);
            shine=.12*step(.86,stripe)*(.5+.5*cos(local.y*153.));
            light=float3(0,1,1);
            break;
        }
        case 13: // Butterfly
            dissolve=pow(sin(M_PI_F*fract(t*.54)),2.)*amount;
            front=butterflies(local,t,strength,pixel,icon,u.effect.zw);
            break;
    }
    float2 uv=local*float2(1,-1)*u.effect.zw+.5;
    float4 art=icon.sample(imageSampler,uv);
    if (split>0.) {
        float4 left=icon.sample(imageSampler,uv-float2(split*strength,0));
        float4 right=icon.sample(imageSampler,uv+float2(split*strength,0));
        art=float4(left.r,art.g,right.b,max(art.a,max(left.a,right.a)));
    }
    art.rgb=mix(art.rgb,light*art.a,saturate(shine*strength));
    art*=1.-dissolve*.95;
    return over(front*amount,over(art,back*amount));
}
