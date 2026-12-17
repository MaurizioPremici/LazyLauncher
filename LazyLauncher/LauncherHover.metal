#include <metal_stdlib>
using namespace metal;

// All distances are fractions of the original icon width, with y pointing up.
struct HoverUniforms {
    float4 canvas;   // centre in pixels, pixels per icon, elapsed seconds
    float4 motion;   // displacement, scale, angle
    float4 effect;   // opacity, fire flag, icon aspect correction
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

fragment float4 hoverFragment(float4 position [[position]],
                             constant HoverUniforms &u [[buffer(0)]],
                             texture2d<float> icon [[texture(0)]]) {
    constexpr sampler imageSampler(coord::normalized, address::clamp_to_zero, filter::linear);
    float pixel = 1.0 / u.canvas.z;
    float2 p = (position.xy - u.canvas.xy) * float2(pixel, -pixel);
    float t = u.canvas.w, amount = u.effect.x;
    float4 front, back;
    float2 refraction = 0;
    if (u.effect.y > .5) {
        float halo = exp(-3.85 * length_squared(p)) * (.80 + .095 * sin(17 * t));
        back = over(fire(p, t, false), tint(float3(1,.32,.01), halo));
        front = over(embers(p, t, pixel), fire(p, t, true));
        refraction.x = .015 * (noise(float2(p.x * 14, p.y * 17 - t * 5)) - .5);
    } else {
        front = over(spray(p, t, pixel), water(p, t, pixel, refraction));
        float2 unused;
        back = water(p * float2(-1, 1) - float2(.01, .09), t + .17, pixel, unused);
    }
    float2 v = (p - u.motion.xy + refraction * amount) / u.motion.z;
    float cs = cos(u.motion.w), sn = sin(u.motion.w);
    float2 uv = float2(cs * v.x + sn * v.y, sn * v.x - cs * v.y) * u.effect.zw + .5;
    float4 artwork = icon.sample(imageSampler, uv);
    return over(front * amount, over(artwork, back * amount));
}
