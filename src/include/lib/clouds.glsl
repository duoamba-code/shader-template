#ifndef CLOUDS_INCLUDED
#define CLOUDS_INCLUDED

// Baked cumulus (CLOUD_BAKED 1): the finished cloud field is baked offline (tools/bake_clouds.py) into two
// layers of the caustics texture (textures/rand.png): density (CLOUD_BK_LAYER_D) and sun light
// (CLOUD_BK_LAYER_L), 16 bit each (R = high byte, G = low byte), 16 slices of 128 px per layer.
// At run time the ray march only reads the atlas (exact texels, bilinear + height lerp done by hand, so it
// never depends on the sampler state) and adds a little animated erosion on the edges.
// CLOUD_BAKED 0 = the old semi baked path: only the 3D Worley volume (layer 1) is baked, density and light
// are computed per sample.
// Needs common.glsl, atmosphere.glsl (setupAtmosphere already called).

#define CLOUD_ENABLED 1
#define CLOUD_LAYER 1.0          // 0 = first tile, 1 = second tile
#define CLOUD_BASE_Y 320.0       // cloud base (world height, blocks)
// Faster approach: the cloud layer sinks while the player climbs, so it comes to meet the player sooner.
//   at CLOUD_REF_Y (ground level) the layer is exactly where CLOUD_BASE_Y says, nothing changes;
//   at CLOUD_REACH_Y the cloud base is level with the player (the clouds sit around you).
// Set CLOUD_REACH_Y = CLOUD_BASE_Y to turn it off. The whole layer moves, so it stays consistent for every ray.
#define CLOUD_REF_Y 64.0
#define CLOUD_REACH_Y 200.0
#define CLOUD_SINK_MAX 500.0      // blocks the layer can sink at most
#define CLOUD_UNITS 2.0          // cloud units per block: lower = bigger clouds
#define CLOUD_THICK 1120.0       // thickness in cloud units (/ CLOUD_UNITS = blocks)
#define CLOUD_DETAIL 0.45        // fbm erosion of the edges
#define CLOUD_TEXTURE 0.55       // fbm light / dark variation on the cloud body (0 = flat)
#define CLOUD_SHAFT_STRENGTH 0.05 // light beams between clouds (0 = off)
#define CLOUD_STEPS 72           // safety limit only, the step count follows the ray length
#define CLOUD_LSTEPS 3
#define CLOUD_CLOCK_DEBUG 0        // 1 = two squares at the left of the screen: ViewPositionAndTime | Time (flashing = engine feeds it)
#define CLOUD_STEP_MIN 50.0      // finest step (cloud units); raise for more speed
#define CLOUD_STEP_GROW 0.022    // step growth with distance
#define CLOUD_SOFT 0.14          // edge softness (was 0.05)
#define CLOUD_REFL_STEPS 16      // cheaper march for reflections
#define CLOUD_REFL_LSTEPS 2
#define CLOUD_RAY_BLOCK 0.9      // how strongly clouds block the light shafts (0..1)
#define CLOUD_MAXDIST 8000.0
#define CLOUD_SUN_PEAK_LOW 2.0     // luminance of the background where the "sun peak" blocking starts ...
#define CLOUD_SUN_PEAK_HIGH 6.0    // ... and where it is complete (sky ~1 - 3, glare and disc above)
#define CLOUD_SUN_PEAK_FADE 0.25   // how much of the cloud distance fade the sun peak follows (0 = clouds always hide it)
#define CLOUD_COVERAGE 0.32
#define CLOUD_DENSITY 0.1
#define CLOUD_EXT 0.05
#define CLOUD_SUN 6.5              // sunlight on the clouds (scene units)
#define CLOUD_AMBIENT 1.0
#define CLOUD_AMBIENT_DAY vec3(0.48, 0.60, 0.84)
#define CLOUD_AMBIENT_NIGHT vec3(0.012, 0.016, 0.028)
#define CLOUD_SHADOW 2.2           // self shadow strength: higher = darker shaded side
#define CLOUD_AIR 0.000045         // fade into the sky with distance
#define CLOUD_WIND vec2(12.0, 4.5)  // satuan awan per detik (T4_CL_WINDX / Z)
#define CLOUD_EVO 30.5             // T4_WL_EVO
#define CLOUD_EVO_SCALE 0.15       // pengali kecepatan perubahan bentuk
#define CLOUD_BOUNCE 0.35
#define CLOUD_WARP 840.0           // domain warp strength (cloud units)

// ---- baked atlas (must match tools/bake_clouds.py, which reads these numbers from this file) ----
#define CLOUD_BAKED 1
#define CLOUD_BK_LAYER_D 4         // layer of s_CausticsTexture that holds the density
#define CLOUD_BK_LAYER_L 6         // layer that holds the baked sun light
#define CLOUD_BK_N 128             // px per slice (XZ)
#define CLOUD_BK_NY 16             // slices over the cloud thickness
#define CLOUD_BK_COLS 4            // slices per row: 512 / CLOUD_BK_N
#define CLOUD_BK_LIGHT 0           // 0 = march the light through the baked density (follows the real sun), 1 = baked light (fixed sun, faster, flat)
#define CLOUD_BK_EROSION 1         // 1 = animated fbm erosion on the cloud edges (2 Worley reads where there is cloud), 0 = pure bake
#define CLOUD_BK_TIME 0.0          // shape time (s) frozen into the bake
#define CLOUD_BK_SUN_EL 60.0       // sun elevation (deg) of the baked light (read by the bake tool only)
#define CLOUD_BK_SUN_AZ 45.0       // sun azimuth (deg) of the baked light (read by the bake tool only)

#define CL_W 16384.0
#define CL_S 3600.0

#include "water_common.glsl"   // declares s_CausticsTexture + WorldOrigin

vec3 clSlice(float k, vec2 uv) {
    vec2 px = vec2(mod(k, 8.0), floor(k / 8.0)) * 64.0 + 1.0 + uv * 62.0;
    // bilinear by hand: smooth even if the engine binds this texture with point sampling
    ivec2 size = textureSize(s_CausticsTexture, 0).xy;
    vec2 st = px * vec2(size) / 512.0 - 0.5;
    ivec2 i = ivec2(floor(st));
    vec2 f = st - vec2(i);
    int l = int(CLOUD_LAYER);
    vec3 a = texelFetch(s_CausticsTexture, ivec3(i, l), 0).rgb;
    vec3 b = texelFetch(s_CausticsTexture, ivec3(i + ivec2(1, 0), l), 0).rgb;
    vec3 c = texelFetch(s_CausticsTexture, ivec3(i + ivec2(0, 1), l), 0).rgb;
    vec3 d = texelFetch(s_CausticsTexture, ivec3(i + ivec2(1, 1), l), 0).rgb;
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vec3 clWorley(vec3 q, float sc) {
    float nb = max(1.0, floor(CL_W / sc + 0.5));
    vec3 f = fract(vec3(q.x * nb / CL_W, q.y / sc, q.z * nb / CL_W));
    float z = f.y * 64.0;
    float k = floor(z);
    return mix(clSlice(k, f.xz), clSlice(mod(k + 1.0, 64.0), f.xz), z - k);
}

uniform vec4 Time;

// real time in seconds. A clock that the engine does not feed to this pass reads 0, so the sum is the fed one.
float clTime() {
    return ViewPositionAndTime.w + Time.x;
}

// same clock as the water waves (ViewPositionAndTime.w), so caustics and waves run together
float waterTime() {
    return ViewPositionAndTime.w > 0.0 ? ViewPositionAndTime.w : Time.x;
}

// waktu perubahan bentuk
float clEvo() {
    return clTime() * CLOUD_EVO * CLOUD_EVO_SCALE;
}

// domain warp: varies slowly, so one value is shared by a view sample and its light samples
vec3 clWarp(vec3 p) {
    float t = clEvo();
    return (clWorley(p + vec3(t * 0.7, t * 0.3, -t * 0.5), CL_S * 1.7) - 0.45).xzy * CLOUD_WARP;
}

float gClFbm = 0.5;   // fbm value of the last detailed sample, used for shading

// q = warped position, hf = height in the layer (0..1), soft = edge width
float clBody(vec3 q, float hf, float soft, float detail) {
    if (hf <= 0.0 || hf >= 1.0) return 0.0;
    float t = clEvo();
    vec3 m = clWorley(vec3(q.x, t * 0.6, q.z), CL_S * 2.0);
    float cv = m.r * 0.75 + m.g * 0.25;
    float cov = CLOUD_COVERAGE + 0.25 * gWet;
    float cover = smoothstep(0.75 - cov, 1.1 - cov, cv);
    if (cover <= 0.0) return 0.0;
    float top = mix(0.2, 1.0, cover);
    float prof = smoothstep(0.0, 0.14, hf) * (1.0 - smoothstep(top * 0.4, top, hf));
    if (prof <= 0.0) return 0.0;
    vec3 n = clWorley(q + vec3(0.0, -t, 0.0), CL_S);
    float base = n.r * 0.6 + n.g * 0.28 + n.b * 0.12;
    float mid = 0.375;
    float d = smoothstep(mid - soft * 0.5, mid + soft * 0.5, sqrt(cover * prof) * (0.45 + base));
    // erosion only on the edges, where it is visible
    if (detail > 0.0 && d > 0.0) {
        vec3 e = clWorley(q + vec3(t * 0.5, -t * 1.1, t * 0.3), CL_S * 0.3);
        vec3 e2 = clWorley(q + vec3(-t, t * 0.7, t), CL_S * 0.11);
        float fbm = e.r * 0.4 + e.g * 0.25 + e.b * 0.1 + e2.r * 0.17 + e2.g * 0.08;
        gClFbm = mix(0.5, fbm, detail);
        float er = CLOUD_DETAIL * detail * (1.0 - fbm);
        d = clamp((d - er) / (1.0 - er), 0.0, 1.0);
    }
    return d * CLOUD_DENSITY;
}

float clShape(vec3 p, float hf, float detail) {
    if (hf <= 0.0 || hf >= 1.0) return 0.0;
    return clBody(p + clWarp(p), hf, CLOUD_SOFT, detail);
}


// ---- baked atlas reading ----
// 16 bit value of one texel: R = high byte, G = low byte (rounded to the nearest byte, safe for low precision fetches)
float clBkU(ivec3 c) {
    vec2 v = texelFetch(s_CausticsTexture, c, 0).rg;
    return (floor(v.x * 255.0 + 0.5) * 256.0 + floor(v.y * 255.0 + 0.5)) / 65535.0;
}

// bilinear inside one slice, wrapped (the field repeats every CL_W cloud units)
float clBkSlice(int layer, vec2 f, int l) {
    vec2 i0 = floor(f);
    vec2 w = f - i0;
    float fn = float(CLOUD_BK_N);
    ivec2 a = ivec2(mod(i0 + fn, fn));
    ivec2 b = ivec2(mod(i0 + 1.0 + fn, fn));
    ivec2 o = ivec2(l % CLOUD_BK_COLS, l / CLOUD_BK_COLS) * CLOUD_BK_N;
    float v00 = clBkU(ivec3(o + a, layer));
    float v10 = clBkU(ivec3(o + ivec2(b.x, a.y), layer));
    float v01 = clBkU(ivec3(o + ivec2(a.x, b.y), layer));
    float v11 = clBkU(ivec3(o + b, layer));
    return mix(mix(v00, v10, w.x), mix(v01, v11, w.x), w.y);
}

// xz = cloud space position (units), hf = height in the layer (0..1). 8 texel reads.
float clBk(int layer, vec2 xz, float hf) {
    vec2 f = fract(xz * (1.0 / CL_W)) * float(CLOUD_BK_N) - 0.5;
    float z = hf * float(CLOUD_BK_NY) - 0.5;
    float k = floor(z);
    int l0 = clamp(int(k), 0, CLOUD_BK_NY - 1);
    int l1 = clamp(int(k) + 1, 0, CLOUD_BK_NY - 1);
    return mix(clBkSlice(layer, f, l0), clBkSlice(layer, f, l1), z - k);
}

// Density from the bake (+ animated erosion on the edges). Same return value as clBody(): 0..CLOUD_DENSITY.
float clBakedDensity(vec3 p, float hf, float detail) {
    if (hf <= 0.0 || hf >= 1.0) return 0.0;
    float d = clBk(CLOUD_BK_LAYER_D, p.xz, hf);
#if CLOUD_BK_EROSION
    if (detail > 0.0 && d > 0.0) {
        float t = clEvo();
        vec3 o1 = vec3(t * 0.5, -t * 1.1, t * 0.3);
        vec3 o2 = vec3(-t, t * 0.7, t);
        vec3 e = clWorley(p + o1, CL_S * 0.3);
        vec3 e2 = clWorley(p + o2, CL_S * 0.11);
        float fbm = e.r * 0.4 + e.g * 0.25 + e.b * 0.1 + e2.r * 0.17 + e2.g * 0.08;
        gClFbm = mix(0.5, fbm, detail);
        float er = CLOUD_DETAIL * detail * (1.0 - fbm);
        d = clamp((d - er) / (1.0 - er), 0.0, 1.0);
    }
#endif
    return d * CLOUD_DENSITY;
}

// density used for shadows / light marching: baked or per sample, depending on CLOUD_BAKED
float clShapeAny(vec3 p, float hf, float detail) {
#if CLOUD_BAKED
    return clBakedDensity(p, hf, detail);
#else
    return clShape(p, hf, detail);
#endif
}

// How far the layer has sunk because of the player's height (one value per frame: the camera height).
float cloudSink() {
    float camY = -WorldOrigin.y;                                   // absolute camera height (same convention as clLocal)
    float k = (CLOUD_BASE_Y - CLOUD_REF_Y) / max(CLOUD_REACH_Y - CLOUD_REF_Y, 1.0);
    return clamp((camY - CLOUD_REF_Y) * (k - 1.0), 0.0, CLOUD_SINK_MAX);
}

// block position relative to the camera -> cloud space (y = 0 at the cloud base), wind drift applied
vec3 clLocal(vec3 relPos) {
    vec3 p = relPos - WorldOrigin.xyz;
    p = vec3(p.x, p.y - (CLOUD_BASE_Y - cloudSink()), p.z) * CLOUD_UNITS;
    p.xz -= CLOUD_WIND * clTime();
    return p;
}

// Fraction of the sun / moon light that gets through the clouds, seen from relPos.
float cloudSunTransmittance(vec3 relPos, vec3 ld) {
    if (ld.y < 0.02) return 1.0;
    vec3 p = clLocal(relPos);
    float t0 = max(-p.y / ld.y, 0.0);
    float t1 = min((CLOUD_THICK - p.y) / ld.y, t0 + 3000.0);
    if (t1 <= t0) return 1.0;
    float dt = (t1 - t0) / 8.0;
    float od = 0.0;
    for (int i = 0; i < 8; i++) {
        vec3 q = p + ld * (t0 + dt * (float(i) + 0.5));
        float hf = q.y / CLOUD_THICK;
        od += clShapeAny(q, hf, 0.0) * CLOUD_EXT * dt;
    }
    return mix(1.0, exp(-od), CLOUD_RAY_BLOCK);
}

// Beams in the haze: 6 points along the view ray look towards the light and check the cloud coverage there.
float cloudShafts(vec3 rd, vec3 ld, vec2 fragCoord, vec2 jitter, float maxDist) {
    float c = max(dot(rd, ld), 0.0);
    float glow = c * c * c * c;
    if (CLOUD_SHAFT_STRENGTH <= 0.0 || glow < 0.02 || ld.y < 0.01) return 0.0;
    float rnd = fract(sin(dot(fragCoord + jitter * 61.0, vec2(12.9898, 78.233))) * 43758.5453);
    float lit = 0.0;
    for (int i = 0; i < 6; i++) {
        float t = 40.0 + 110.0 * (float(i) + rnd);
        float open = clamp((maxDist - t) / 110.0, 0.0, 1.0);   // nothing is lit behind a surface
        if (open <= 0.0) break;
        vec3 p = clLocal(rd * t);
        // where the sun ray from this point crosses the cloud layer (the field wraps, so long distances are fine)
        vec2 q = p.xz + ld.xz * (max(CLOUD_THICK * 0.2 - p.y, 0.0) / max(ld.y, 0.05));
#if CLOUD_BAKED
        // the SAME baked field as the visible clouds, so the beams line up with them
        float cover = smoothstep(0.0, 0.5, clBk(CLOUD_BK_LAYER_D, q, 0.2));
#else
        vec3 w = vec3(q.x, CLOUD_THICK * 0.2, q.y);
        float cover = clamp(clShape(w, 0.2, 0.0) / CLOUD_DENSITY * 2.0, 0.0, 1.0);
#endif
        lit += open * (1.0 - cover);
    }
    return glow * lit / 6.0 * CLOUD_SHAFT_STRENGTH;
}

// How much of what lies behind stays visible through the clouds of the last applyClouds() ray (1 = no cloud).
float gCloudViewT = 1.0;

// Composites the clouds over `back`. origin = ray start in blocks relative to the camera. tScene = distance to the surface in blocks (huge for sky).
vec3 applyClouds(vec3 back, vec3 origin, vec3 rd, float tScene, vec2 fragCoord, vec2 jitter,
    int steps, int lsteps) {
    gCloudViewT = 1.0;
    vec3 ro = clLocal(origin);

    float ry = abs(rd.y) < 1e-4 ? 1e-4 : rd.y;
    float a = -ro.y / ry;
    float b = (CLOUD_THICK - ro.y) / ry;
    float t0 = max(min(a, b), 0.0);
    float t1 = min(min(max(a, b), CLOUD_MAXDIST), tScene * CLOUD_UNITS);
    if (t1 <= t0 + 1.0) return back;

    bool moon = gLig.y < 0.0;
    vec3 ld = moon ? -gLig : gLig;
    float day = smoothstep(-0.05, 0.4, gLig.y);
    vec3 amb = mix(CLOUD_AMBIENT_NIGHT, CLOUD_AMBIENT_DAY, day);
    amb = mix(amb, vec3(luminance(amb)), 0.7 * gWet) * CLOUD_AMBIENT;
    vec3 sunT = exp(-vec3(0.05, 0.115, 0.27) / max(ld.y + 0.06, 0.06));
    sunT /= sqrt(max(sunT.r, 0.05));                // keep the low sun warm but not dim
    vec3 sunCol = sunT * (CLOUD_SUN * smoothstep(0.0, 0.1, ld.y))
        * (moon ? ATM_MOON_TINT * 0.05 : vec3(1.0)) * (1.0 - 0.75 * gWet);
    vec3 bounced = min(mix(amb, back, 0.5), vec3(1.2));   // back can hold the sun disc

    float c = dot(rd, ld);
    float phase = mix(0.96 / (12.566 * pow(1.04 + 0.4 * c, 1.5)),
                      0.36 / (12.566 * pow(1.64 - 1.6 * c, 1.5)), 0.7);

    float rnd = fract(sin(dot(fragCoord + jitter * 61.0, vec2(12.9898, 78.233))) * 43758.5453);
    vec3 sum = vec3(0.0);
    float trans = 1.0;
    float dSum = 0.0;
    float minStep = CLOUD_STEP_MIN * float(CLOUD_STEPS) / float(steps);
    float t = t0;
    bool fine = false;
    int empty = 0;

    for (int i = 0; i < steps; i++) {
        if (t >= t1) break;
        // fine near the camera, coarser far away; never stops short of t1
        float dt = max(max(minStep, t * CLOUD_STEP_GROW), (t1 - t) / float(steps - i));
        float stride = min(fine ? dt : dt * 2.0, t1 - t);
        float ts = t + stride * rnd;
        vec3 p = ro + rd * ts;
        float hf = p.y / CLOUD_THICK;
        gClFbm = 0.5;
#if CLOUD_BAKED
        float dens = clBakedDensity(p, hf, 1.0 - smoothstep(4000.0, 7500.0, ts));
#else
        vec3 warp = (hf > 0.0 && hf < 1.0) ? clWarp(p) : vec3(0.0);
        float soft = CLOUD_SOFT + min(dt * 0.00025, 0.08);
        float dens = clBody(p + warp, hf, soft, 1.0 - smoothstep(4000.0, 7500.0, ts));
#endif
        float tex = clamp(1.0 + CLOUD_TEXTURE * (gClFbm - 0.5) * 3.0, 0.45, 1.5);
        if (dens <= 0.001) {
            t += stride;
            if (fine && ++empty > 3) fine = false;
            continue;
        }
        if (!fine) { fine = true; empty = 0; continue; }   // hit: redo this stretch with fine steps
        empty = 0;
        t += stride;

#if CLOUD_BAKED && CLOUD_BK_LIGHT
        // sun light baked together with the density (tools/bake_clouds.py): one read, no light march
        float lt = clamp(clBk(CLOUD_BK_LAYER_L, p.xz, hf) * 2.0, 0.0, 2.0);
#else
        float od = 0.0;
        float sl = 90.0;
        float dist = 0.0;
        for (int j = 0; j < lsteps; j++) {
            vec3 lp = p + ld * (dist + sl * 0.5);
            float h = lp.y / CLOUD_THICK;
            if (h > 1.0) break;
#if CLOUD_BAKED
            od += clBakedDensity(lp, h, 0.0) * CLOUD_EXT * sl;
#else
            od += clBody(lp + warp, h, soft + 0.1, 0.0) * CLOUD_EXT * sl;
#endif
            dist += sl;
            sl *= 2.6;
        }
        od *= CLOUD_SHADOW;
        // direct light + a weak, deeper reaching multiple scattering term
        float lt = 1.5 * exp(-od) + 0.4 * exp(-od * 0.2);
#endif

        vec3 rad = lt * sunCol * clamp(phase * 2.0, 0.3, 0.8) + mix(0.5, 1.0, smoothstep(0.0, 0.7, hf)) * amb
            + bounced * clamp01(1.0 - lt) * CLOUD_BOUNCE * dens * 1.5;
        rad *= vec3(0.95, 0.97, 1.0) * tex;
        float st = exp(-dens * CLOUD_EXT * stride);
        float w = (1.0 - st) * trans;
        sum += rad * w;
        dSum += ts * w;
        trans *= st;
        if (trans < 0.03) break;
    }

    float opacity = 1.0 - clamp01((trans - 0.03) / 0.97);
    trans = 1.0 - opacity;
    if (opacity <= 0.001) return back;
    float dC = dSum / opacity;
    float fade = max(1.0 - exp(-dC * CLOUD_AIR), smoothstep(0.65, 1.0, dC / CLOUD_MAXDIST));
    gCloudViewT = mix(trans, 1.0, fade);
    // The sun / moon disc and its glare are 10 - 30x brighter than the sky, so the thin cloud edges (trans 0.2 - 0.6) and the
    // distance fade still left a bright dot shining through the cloud. That bright part ("peak") is blocked much harder:
    // trans^3, and only a small share of the distance fade (clouds in front of the sun stay in front of it).
    float peakW = smoothstep(CLOUD_SUN_PEAK_LOW, CLOUD_SUN_PEAK_HIGH, luminance(back));
    vec3 peak = back * peakW;
    vec3 base = back - peak;
    float peakT = trans * trans * trans;
    vec3 outBase = mix(base * trans + sum, base, fade);
    vec3 outPeak = peak * mix(peakT, 1.0, fade * CLOUD_SUN_PEAK_FADE);
    return outBase + outPeak;
}

#endif
