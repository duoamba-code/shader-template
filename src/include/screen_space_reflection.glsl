#include "lib/bgfx_uniforms.glsl"

// ScreenSpaceReflections = the ORIGINAL (vanilla) algorithm, ported from the compiled shaders of the game (unpacked_26_70), not Mirai's.
// What Mirai changed and this does like the original:
//   * every engine parameter is used: SSRRayMarchingParams (x = max steps, y = stride in pixels, z = ray start offset along the normal,
//     w = binary refine steps), SSRFadingParamsAndThickness (xyz = fades, w = thickness), SSRTemporalAccumulationParams (x = on/off,
//     y = colour box size, z = kernel radius, w = weight of the new frame), SSRRoughnessCutoffParams.
//   * ViewportScale.xy scales the uv of every pass (vertex shader) and the ray in screen space. Mirai ignored it: with a render scale
//     other than 1 its rays and its buffer reads land on the wrong pixels (SSR on some faces / directions only).
//   * a ray start offset along the normal (no self hit), a binary refinement of the hit, a real thickness test.
//   * the confidence is min(screen edge fade, end of ray fade, facing of the hit, roughness fade); alpha >= 0 = valid, -1 = no hit.
//   * gap fill (vertical, 1 or 2 pixels) and a temporal filter that treats the pixels without hit as black (Mirai kept the last colour).

///////////////////////////////////////////////////////////
// VERTEX SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__VERTEX
uniform vec4 ViewportScale;

in vec3 a_position;
in vec2 a_texcoord0;

#if !SSR_RAY_MARCH_HZB_PASS
layout(location = 0) out vec2 v_texcoord0;
#endif
#if SSR_RAY_MARCH_PASS
layout(location = 1) out vec2 v_projPos;
#endif

void main() {
#if !SSR_RAY_MARCH_HZB_PASS
    v_texcoord0 = a_texcoord0 * ViewportScale.xy;
#endif
#if SSR_RAY_MARCH_PASS
    v_projPos = a_position.xy * 2.0 - 1.0;
#endif
    gl_Position = vec4(a_position.xy * 2.0 - 1.0, 0.0, 1.0);
}
#endif

///////////////////////////////////////////////////////////
// FRAGMENT SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__FRAGMENT
uniform vec4 SSRRoughnessCutoffParams;
uniform vec4 SSRRayMarchingParams;
uniform vec4 SSRFadingParamsAndThickness;
uniform vec4 SSRTemporalAccumulationParams;
uniform vec4 CameraData;
uniform vec4 ScreenSize;
uniform vec4 ViewportScale;

SAMPLER2D(s_GbufferDepth);
SAMPLER2D(s_GbufferNormal);
SAMPLER2D(s_InputTexture);
SAMPLER2D(s_RasterColor);
SAMPLER2D(s_PreviousReflectionBuffer);
USAMPLER2D(s_GbufferRoughness);

#include "lib/common.glsl"
#include "lib/materials.glsl"
#include "lib/space_transf.glsl"

// NaN / tak hingga tidak boleh masuk history (menempel selamanya)
vec4 ssrSan(vec4 v) { return vec4(san(v.xyz), san(v.w)); }

// previous frame uv of the point that a pass pixel sees (the original: invProj -> invView -> prevViewProj)
vec2 getPreviousUV(vec3 ndc) {
    vec3 viewPos = projToView(ndc, u_invProj);
    vec3 worldPos = (u_invView * vec4(viewPos, 1.0)).xyz;
    vec4 prevClipPos = u_prevViewProj * vec4(worldPos, 1.0);
    if (!(prevClipPos.w > 1e-5)) return vec2(-1.0);
    vec3 prevNdc = prevClipPos.xyz / prevClipPos.w;
    return prevNdc.xy * 0.5 + 0.5;
}

bool isDepthInCameraBounds(float depth) {
    if (CameraData.x < CameraData.y) return CameraData.x < depth && depth < CameraData.y;
    return CameraData.x > depth && depth > CameraData.y;
}

float projToLinearDepth(float z) {
#if TRANSPILE_TARGET__GLSL
    return CameraData.x * (z + 1.0)
        / (CameraData.y + CameraData.x - z * (CameraData.y - CameraData.x));
#else
    return -z / (CameraData.y - z * (CameraData.y - CameraData.x));
#endif
}

float calcRoughnessFading(float roughness) {
    float roughnessFadeDist = max(SSRRoughnessCutoffParams.x - SSRRoughnessCutoffParams.y, 1e-4);
    float roughnessLerpAlpha = (max(roughness, SSRRoughnessCutoffParams.y)
        - SSRRoughnessCutoffParams.y) / roughnessFadeDist;
    return mix(1.0, 0.0, roughnessLerpAlpha);
}

#if !SSR_RAY_MARCH_HZB_PASS
layout(location = 0) in vec2 v_texcoord0;
#endif

// ---- fix 219: emissive (obor, lampu) ----  GbufferRoughness: byte atas = roughness, byte bawah = emissive
#define SSR_EMISSIVE_BOOST 1.5     // tambahan terang benda menyala di pantulan (0 = fisik)
#define SSR_EMISSIVE_PX 2.0        // radius pencarian texel menyala di sekitar titik kena
#define SSR_EMISSIVE_THICK 0.08    // benda menyala tipis: diterima walau sinar lewat sedikit di belakangnya
float ssrEmissiveTexel(vec2 uv) {
    ivec2 size = textureSize(s_GbufferRoughness, 0);
    ivec2 p = clamp(ivec2(uv * vec2(size)), ivec2(0), size - 1);
    return float(texelFetch(s_GbufferRoughness, p, 0).r & 0xFFu) / 255.0;
}
float ssrEmissiveNear(vec2 uv) {
    vec2 o = SSR_EMISSIVE_PX / vec2(textureSize(s_GbufferRoughness, 0));
    float e = ssrEmissiveTexel(uv);
    e = max(e, max(ssrEmissiveTexel(uv + vec2(o.x, 0.0)), ssrEmissiveTexel(uv - vec2(o.x, 0.0))));
    e = max(e, max(ssrEmissiveTexel(uv + vec2(0.0, o.y)), ssrEmissiveTexel(uv - vec2(0.0, o.y))));
    return e;
}

// colour of the previous frame at the point hit by the ray stored in `hit` (alpha < 0 = no hit = black)
vec4 getReflectedColor(vec4 hit) {
    if (hit.w < 0.0) return vec4(0.0);
    float depth = sampleDepth(s_GbufferDepth, hit.xy);
    vec2 prevUV = getPreviousUV(vec3(hit.xy * 2.0 - 1.0, depth));
    vec3 c = texture(s_RasterColor, prevUV).rgb * (1.0 + SSR_EMISSIVE_BOOST * ssrEmissiveTexel(hit.xy));
    return ssrSan(vec4(c, hit.w));
}

// fix 198: satu titik yang jauh lebih terang dari 4 tetangganya (firefly) dibatasi ke tetangga paling terang
#define SSR_FIREFLY_MAX 1.25   // 1 = paling ketat
#define SSR_FIREFLY_PX 1.5     // jarak tetangga (piksel)
#if SSR_GET_REFLECTED_COLOR_PASS && SSPT_ENABLED
// satu texel GI: rgb = radiansi titik kena, a = 1 kalau sinarnya TIDAK kena apa pun (dipakai sky bounce)
vec4 ssptSample(vec4 hit) {
    if (!(hit.x > 0.0)) return vec4(0.0, 0.0, 0.0, 1.0);
    vec2 hp = getPreviousUV(vec3(hit.xy / ViewportScale.xy * 2.0 - 1.0, sampleDepth(s_GbufferDepth, hit.xy)));
    if (!(all(greaterThan(hp, vec2(0.0))) && all(lessThan(hp, vec2(1.0))))) return vec4(0.0, 0.0, 0.0, 0.0);
    vec3 rad = max(getReflectedColor(vec4(hit.xy, 0.0, 1.0)).rgb, vec3(0.0));
    rad *= min(1.0, 4.0 / max(luminance(rad), 1e-4));
    return vec4(rad * clamp(hit.z, 0.0, 1.0), 0.0);
}
#endif

#if SSR_GET_REFLECTED_COLOR_PASS
// fix 219: pantulan specular. Warna diambil sepanjang kerucut lobus GGX: radius = jarak sinar x roughness^2, diproyeksikan
// ke layar. Permukaan licin tetap tajam, permukaan kasar melebar, obor jauh jadi pendar lembut. Pola tap tetap (tanpa noise),
// jadi temporal tidak perlu diubah. Firefly hanya dibatasi untuk titik yang BUKAN emissive.
#define SSR_LOBE_TAPS 12
#define SSR_LOBE_SCALE 0.75      // lebar lobus (0 = cermin)
#define SSR_LOBE_MAX_PX 32.0
vec4 specularReflection(vec4 hit, vec4 c) {
    if (hit.w < 0.0) return c;
    float hitDepth = sampleDepth(s_GbufferDepth, hit.xy);
    vec2 uv = getPreviousUV(vec3(hit.xy * 2.0 - 1.0, hitDepth));
    vec2 size = vec2(textureSize(s_RasterColor, 0));
    bool emissive = ssrEmissiveNear(hit.xy) > 0.02;

    if (!emissive) {   // firefly: satu titik terang yang tidak menyala sendiri
        vec2 o = SSR_FIREFLY_PX / size;
        float m = 0.0;
        m = max(m, luminance(san(texture(s_RasterColor, uv + vec2(o.x, 0.0)).rgb)));
        m = max(m, luminance(san(texture(s_RasterColor, uv - vec2(o.x, 0.0)).rgb)));
        m = max(m, luminance(san(texture(s_RasterColor, uv + vec2(0.0, o.y)).rgb)));
        m = max(m, luminance(san(texture(s_RasterColor, uv - vec2(0.0, o.y)).rgb)));
        c.rgb *= min(1.0, m * SSR_FIREFLY_MAX / max(luminance(c.rgb), 1e-6));
    }

    ivec2 rs = textureSize(s_GbufferRoughness, 0);
    float rough = float((texelFetch(s_GbufferRoughness, ivec2(vec2(rs) * v_texcoord0), 0).r & 0xFFFFu) >> 8) / 255.0;
    float d0 = sampleDepth(s_GbufferDepth, v_texcoord0);
    vec3 P = projToView(vec3(v_texcoord0 / ViewportScale.xy * 2.0 - 1.0, d0), u_invProj);
    vec3 H = projToView(vec3(hit.xy / ViewportScale.xy * 2.0 - 1.0, hitDepth), u_invProj);
    float ray = length(H - P);
    float radius = ray * rough * rough * SSR_LOBE_SCALE / max(length(P) + ray, 0.1)
        * abs(u_proj[1][1]) * 0.5 * size.y;
    radius = min(radius, SSR_LOBE_MAX_PX);
    if (radius < 0.75) return ssrSan(c);

    vec3 sum = c.rgb;
    float wsum = 1.0;
    for (int i = 0; i < SSR_LOBE_TAPS; i++) {
        float k = (float(i) + 0.5) / float(SSR_LOBE_TAPS);
        float ang = float(i) * 2.39996323;
        vec2 off = vec2(cos(ang), sin(ang)) * (sqrt(k) * radius);
        vec2 tuv = uv + off / size;
        if (any(lessThan(tuv, vec2(0.0))) || any(greaterThan(tuv, vec2(1.0)))) continue;
        vec2 huv = hit.xy + off / size;
        float em = ssrEmissiveTexel(huv);
        vec3 s = max(san(texture(s_RasterColor, tuv).rgb), vec3(0.0)) * (1.0 + SSR_EMISSIVE_BOOST * em);
        float w = exp(-2.0 * k);
        if (em <= 0.02) w /= 1.0 + 0.5 * luminance(s);
        sum += s * w;
        wsum += w;
    }
    return ssrSan(vec4(sum / wsum, c.a));
}
#endif

// Quality floors: the engine values (SSRRayMarchingParams) are tuned for a cheap vanilla pass; below these the picture gets noisy / full of holes.
#define SSR_TEMPORAL_ENABLED 0  // fix 112 set 0 (raw result): the hit / no hit decision of every pixel changes with the sub pixel jitter of the camera every frame, so the reflection
                                // twitched (kedut). 1 = history + clamp, with the weight of the new frame adapting to the motion (below)
#define SSR_STATS_MOVE_PX 0.1   // the colour statistics (neighbours) for the clamp of the history are only made when the pixel moves more than this (a still picture needs no clamp)
#define SSR_STATS_RADIUS 1      // largest kernel radius of those statistics (the engine value can be larger)
#define SSR_TEMPORAL_NEW 0.35   // weight of the current frame when the picture is STILL (low = stable, the history is clamped to the neighbourhood: no ghost)
#define SSR_TEMPORAL_NEW_MOVING 1.0   // ... when the camera / the scene moves: almost raw, no smear (fix 152: 0.80 -> 0.90)
#define SSR_TEMPORAL_MOVE_PX 0.6       // reprojection shift (pixels) at which a pixel counts as moving (full at this, starts at 0.4 px; fix 152: 3.0 -> 1.5)
// Rejection by COLOUR (fix 152): the history is only trusted where it still looks like the current frame. Moving forward the reflected objects shift against the
// surface (parallax of the mirror image): the reprojection of the SURFACE cannot know it, so the old colour stayed = the ghost. Where history and current frame differ the new frame wins.
#define SSR_REJECT_LO 0.12             // relative colour difference at which the history starts to lose weight
#define SSR_REJECT_HI 0.45             // ... and is dropped completely
#define SSR_REJECT_ALPHA 0.30          // same with the confidence (hit / no hit)
#define SSR_NOHIT_KEEP 0.85     // a pixel that lost its hit keeps this share of its last reflection (confidence) for a few frames instead of switching off at once
#define SSR_TEMPORAL_SIGMA 1.0  // the history is clamped to mean +- this many sigma (smaller = less ghosting)
#define SSR_STEPS_MAX 48         // fix 153: fixed step budget, the stride follows the ray length (as Mirai does)
#define SSR_REFINE_MIN 5         // binary search steps (fix 117: 8 -> 5; only the last SSR_REFINE_SURFACE of them read the 4 texel surface depth, the first ones one texel)
#define SSR_REFINE_SURFACE 2
#define SSR_STRIDE_MAX_PX 1.5    // first stride, in pixels
#define SSR_FAR_HIT_MIN 24.0     // fix 153: on a miss, one sample along the ray at infinity; geometry farther than this (blocks) counts as a hit
#define SSR_MAX_VIEW_DIST 128.0  // blocks: farther pixels get no SSR (a few pixels on the screen, the cost of a whole ray each)
#define SSR_REACH_MAX 480.0      // strides: longest ray (was 800)
// STRETCH: instead of a hole where the ray passes behind an object (thin tree, post, edge: the crossing is rejected), the object's colour is STRETCHED over the gap.
// The first rejected crossing is kept; if no real hit is found it is used when the ray is behind the surface by less than SSR_STRETCH_RATIO of its depth, with less confidence.
#define SSR_STRETCH 1
#define SSR_STRETCH_RATIO 0.25
#define SSR_STRETCH_CONF 0.7     // confidence share kept at the largest stretch (1 at the surface)
#define SSR_SURFACE_TOL 0.06     // the 4 texels around a point count as ONE surface when their depths differ by less than this share (bilinear); more = silhouette = nearest texel
#define SSR_BEHIND_SKIN 0.02     // a ray that is already behind something gets a second chance at a surface it passes within this share of the depth (thin skin)
#define SSR_SKIN_TRIES 1         // at most this many second chances per ray (cost)
#define SSR_FACING_START 0.35    // hit normals pointing along the ray (back faces) lose confidence from this dot product ...
#define SSR_FACING_LOSS 0.6      // ... down to 1 - this share (the engine formula went to 0: leaves with an up normal under a ray that goes up became holes)
#define SSR_MIRAI 1
#define SSR_MIRAI_STEPS 72
#define SSR_MIRAI_REFINE 4
#define SSR_MIRAI_THICKNESS 1.0  // kecil = lebih sedikit tarikan / garis, tetapi lebih banyak lubang
#define SSR_JITTER 1             // fixed per pixel offset of the steps: what is left of the bands becomes fine grain (no flicker)
#define SSR_THICKNESS_MIN 0.08   // floor of the thickness (share of the depth)
#define SSR_WATER_WAVE 1.0       // share of the wave slope the SSR ray sees (< 1 = calmer reflection)
#define SSR_FILL_RADIUS 3        // largest hole (pixels, each side) that is filled
#define SSR_FILL_SAME 0.02       // jarak uv hit yang masih dianggap permukaan yang sama
#define SSR_REJECT_STILL 0.7    // porsi penolakan history saat gambar diam (1 = seperti dulu)


// Linear depth of the scene as a SURFACE. The plain sample is a staircase (one value per texel): on a slanted surface the crossing of the ray with it
// jumps from texel to texel, so the binary search had nothing to refine below one pixel (the hit and its colour stepped in blocks) and the
// crossing test flickered on and off along the steps (holes). Inside one surface the 4 texels around the point are interpolated (the hit slides smoothly,
// every binary step counts); at a silhouette (depths too different) the nearest texel is used, a near and a far object are never blended into a floating one.
float ssrTexelLinear(ivec2 p) {
    float d = texelFetch(s_GbufferDepth, p, 0).r;
#if TRANSPILE_TARGET__GLSL
    d = d * 2.0 - 1.0;
#endif
    return projToLinearDepth(d);
}

float ssrSurfaceDepth(vec2 uv) {
    ivec2 size = textureSize(s_GbufferDepth, 0);
    ivec2 mx = size - 1;
    vec2 p = uv * vec2(size) - 0.5;
    ivec2 i0 = ivec2(floor(p));
    vec2 f = p - vec2(i0);
    float a = ssrTexelLinear(clamp(i0, ivec2(0), mx));
    float b = ssrTexelLinear(clamp(i0 + ivec2(1, 0), ivec2(0), mx));
    float c = ssrTexelLinear(clamp(i0 + ivec2(0, 1), ivec2(0), mx));
    float d = ssrTexelLinear(clamp(i0 + ivec2(1, 1), ivec2(0), mx));
    float dMin = min(min(a, b), min(c, d));
    float dMax = max(max(a, b), max(c, d));
    if (dMax - dMin > abs(dMin) * SSR_SURFACE_TOL) {
        return f.y < 0.5 ? (f.x < 0.5 ? a : b) : (f.x < 0.5 ? c : d);
    }
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

#if SSR_RAY_MARCH_PASS
layout(location = 1) in vec2 v_projPos;
#endif

#if SSR_RAY_MARCH_PASS && SSPT_ENABLED
// hasil: xy = uv titik kena, z = bobot GI (jarak), w = -2 - oklusi (selalu negatif, jadi jalur SSR menganggapnya "tanpa hit")
// fix 225: sinar BERLAPIS (interleaved): blok 3x3 texel memakai 9 arah hemisfer berbobot cosinus yang tersebar rata (Fibonacci), satu per texel, diputar per blok.
// Penyaring 3x3 geser di DeferredIndirectSpecular selalu melihat kesembilan arah itu: 9 sinar per piksel tanpa noise putih dan tanpa bergantung pada
// jitter antar frame (dulu: 1 arah acak per texel, seed dari jitter proyeksi: kalau jitter diam polanya beku = bercak yang tidak pernah merata).
vec4 ssptTrace(vec2 uv) {
    vec4 miss = vec4(0.0, 0.0, 0.0, -2.0);
    float depth = sampleDepth(s_GbufferDepth, uv);
    vec3 P = projToView(vec3(uv / ViewportScale.xy * 2.0 - 1.0, depth), u_invProj);
    if (length(P) > SSPT_MAX_VIEW) return miss;
    vec3 n = octToNdirSnorm(texture(s_GbufferNormal, uv).rg);

    ivec2 ip = ivec2(floor(gl_FragCoord.xy));
    ivec2 cell = ip / 3;
    ivec2 sub = ip - cell * 3;
    float idx = float(sub.x + 3 * sub.y);
    // putaran per blok (acak, tetap) + putaran per frame (dari jitter proyeksi kalau ada: menambah sampel dari waktu ke waktu)
    float frame = fract(u_proj[2][0] * 4096.0 + u_proj[2][1] * 2731.0);
    float rot = (fract(52.9829189 * fract(dot(vec2(cell), vec2(0.06711056, 0.00583715)))) + frame) * 6.2831853;
    float rr = sqrt((idx + 0.5) / 9.0);                 // cakram berbobot cosinus
    float ph = idx * 2.3999632 + rot;                   // sudut emas
    vec3 local = vec3(rr * cos(ph), rr * sin(ph), sqrt(max(1.0 - rr * rr, 0.0)));
    vec3 up = abs(n.y) < 0.99 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
    vec3 T = normalize(cross(up, n));
    vec3 B = cross(n, T);
    vec3 dirW = normalize(T * local.x + B * local.y + n * local.z);
    vec3 dir = normalize((u_view * vec4(dirW, 0.0)).xyz);
    vec3 nV = normalize((u_view * vec4(n, 0.0)).xyz);
    vec3 O = P + nV * (0.03 + 0.002 * length(P));
    float jit = fract(52.9829189 * fract(dot(gl_FragCoord.xy + 17.0, vec2(0.06711056, 0.00583715))));   // geser awal langkah per texel (tanpa pita)

    for (int i = 0; i < SSPT_STEPS; i++) {
        float k = (float(i) + jit) / float(SSPT_STEPS);
        float t = SSPT_DIST * k * k + 0.05;
        vec3 q = O + dir * t;
        vec3 s = viewToProj(q, u_proj) * vec3(ViewportScale.xy, 1.0);
        if (any(lessThan(s.xy, vec2(0.0))) || any(greaterThan(s.xy, ViewportScale.xy))) break;
        float d = sampleDepth(s_GbufferDepth, s.xy);
        if (d >= 1.0) continue;
        vec3 S = projToView(vec3(s.xy / ViewportScale.xy * 2.0 - 1.0, d), u_invProj);
        // fix 229: tangan / benda yang dipegang bukan sumber cahaya dunia (panjang di ruang view = blok)
        if (length(S) < SSPT_HAND_DIST && length(P) > SSPT_HAND_DIST) continue;
        float behind = length(q) - length(S);
        if (behind > 0.02 && behind < SSPT_THICK + SSPT_THICK_GROW * t) {
            // oklusi hanya dari hit dekat (SSPT_AO_RADIUS); GI (z) hampir penuh sampai sepertiga jangkauan lalu memudar
            float occ = 1.0 - smoothstep(0.25 * SSPT_AO_RADIUS, SSPT_AO_RADIUS, t);
            float giW = 1.0 - smoothstep(0.35 * SSPT_DIST, SSPT_DIST, t);
            // fix 229: muka yang membelakangi sinar (sisi balik dinding) tidak memberi cahaya = bocor
            giW *= 1.0 - smoothstep(-0.1, 0.15, dot(octToNdirSnorm(texture(s_GbufferNormal, s.xy).rg), dirW));
            return vec4(s.xy, giW, -2.0 - occ);
        }
    }
    return miss;
}
#endif

out vec4 fragData0;

void main() {
#if SSR_RAY_MARCH_PASS
    fragData0 = vec4(0.0, 0.0, 0.0, -1.0);

    // centre of the pixel (the uv is already scaled by ViewportScale)
    vec2 uv = (floor(v_texcoord0 * ScreenSize.xy) + 0.5) * ScreenSize.zw;

    uvec4 data16 = texelFetch(s_GbufferRoughness, ivec2(vec2(textureSize(s_GbufferRoughness, 0)) * uv), 0) & 0xFFFFu;
    float roughness = float(data16.r >> 8) / 255.0;
#if SSPT_ENABLED
    if (roughness >= SSPT_ROUGH_MIN) {
        fragData0 = ssptTrace(uv);
        return;
    }
#endif
    if (roughness > SSRRoughnessCutoffParams.x) return;

    int binarySteps = max(int(SSRRayMarchingParams.w), SSR_REFINE_MIN);

    float depth = sampleDepth(s_GbufferDepth, uv);
    vec3 viewPos = projToView(vec3(v_projPos, depth), u_invProj);
    if (length(viewPos) > SSR_MAX_VIEW_DIST) return;
    vec3 normal = octToNdirSnorm(texture(s_GbufferNormal, uv).rg);
    // water (roughness 0, roughly horizontal): calm the waves for the ray
    if ((data16.r >> 8) == 0u && abs(normal.y) > 0.8)
        normal = normalize(vec3(normal.x * SSR_WATER_WAVE, normal.y, normal.z * SSR_WATER_WAVE));
    vec3 viewNormal = normalize((u_view * vec4(normal, 0.0)).xyz);
    if (dot(viewNormal, viewPos) > 0.0) viewNormal = -viewNormal;    // under water: start the ray on the camera side

    // fix 219: arah dominan lobus GGX (permukaan kasar condong ke normal)
    float alpha = roughness * roughness;
    vec3 mirrorView = reflect(normalize(viewPos), viewNormal);
    vec3 reflectedView = normalize(mix(viewNormal, mirrorView, (1.0 - alpha) * (sqrt(1.0 - alpha) + alpha)));
    vec3 rayStartView = viewPos + viewNormal * SSRRayMarchingParams.z;
    vec3 rayEndView = rayStartView + reflectedView;

    if (!isDepthInCameraBounds(rayEndView.z) || !isDepthInCameraBounds(rayStartView.z)) return;

    vec3 vpScale = vec3(ViewportScale.xy, 1.0);
    vec3 rayStartSS = viewToProj(rayStartView, u_proj) * vpScale;
    vec3 raySpanSS = viewToProj(rayEndView, u_proj) * vpScale - rayStartSS;
    vec2 raySpanPx = raySpanSS.xy * ScreenSize.xy;
    float majorPx = max(abs(raySpanPx.x), abs(raySpanPx.y));
    if (majorPx < EPS_4) return;

    // one step = SSRRayMarchingParams.y pixels along the major axis
    vec3 rayStepSS = raySpanSS / majorPx * clamp(SSRRayMarchingParams.y, 1.0, SSR_STRIDE_MAX_PX);

    // steps until the ray leaves the screen (x, y, z), at most SSRRayMarchingParams.x
    vec3 tNeg = rayStartSS / rayStepSS;
    vec3 tPos = (vec3(1.0) - rayStartSS) / rayStepSS;
    float tx = rayStepSS.x < 0.0 ? abs(tNeg.x) : tPos.x;
    float ty = rayStepSS.y < 0.0 ? abs(tNeg.y) : tPos.y;
    float tz = rayStepSS.z < 0.0 ? abs(tNeg.z) : tPos.z;
    float tExit = clamp(min(min(tx, ty), tz), 0.0, 4096.0);
    float tEnd = max(min(tExit, SSR_REACH_MAX), 1.0);   // end fade stays inside the march
    float stride = max(1.0, tEnd / float(SSR_STEPS_MAX));
    bool found = false;
    float hitT = 0.0;
    vec3 foundCoord = vec3(0.0);
    float stretchK = 1.0;
#if SSR_MIRAI
    // fix 208: pencarian sinar cara Mirai (bambosan, MIT: LICENSE_MIRAI). Tumbukan pertama dalam ketebalan diterima, tanpa penolakan
    // "di belakang benda" yang dulu membuat pantulan putus-putus. Ketebalan relatif terhadap kedalaman (0..1).
    const mat4 bayer = mat4(
        vec4(0.0, 12.0, 3.0, 15.0), vec4(8.0, 4.0, 11.0, 7.0),
        vec4(2.0, 14.0, 1.0, 13.0), vec4(10.0, 6.0, 9.0, 5.0));
    float dither = bayer[int(gl_FragCoord.x) % 4][int(gl_FragCoord.y) % 4] / 16.0;
    float mStride = max(1.0, tEnd / float(SSR_MIRAI_STEPS));
    float prevRay = projToLinearDepth(rayStartSS.z);
    float prevT = 0.0;
    for (int i = 1; i <= SSR_MIRAI_STEPS; i++) {
        float t = mStride * (float(i) + dither);
        if (t > tEnd) break;
        vec3 p = rayStartSS + rayStepSS * t;
        float ray = projToLinearDepth(p.z);
        float scene = projToLinearDepth(sampleDepth(s_GbufferDepth, p.xy));
        float thick = (smoothstep(0.0, 0.005, scene) * 0.9 + 0.1) * SSR_MIRAI_THICKNESS;
        if (scene <= ray && prevRay <= scene * (1.0 + thick)) {
            float lo = prevT;
            float hi = t;
            for (int k = 0; k < SSR_MIRAI_REFINE; k++) {   // di Mirai dikomentari; di sini beberapa langkah supaya tidak bergerigi
                float mid = (lo + hi) * 0.5;
                vec3 m = rayStartSS + rayStepSS * mid;
                if (projToLinearDepth(sampleDepth(s_GbufferDepth, m.xy)) <= projToLinearDepth(m.z)) hi = mid;
                else lo = mid;
            }
            found = true;
            hitT = hi;
            foundCoord = rayStartSS + rayStepSS * hi;
            foundCoord.z = sampleDepth(s_GbufferDepth, foundCoord.xy);
            break;
        }
        // fix 219: obor / lampu tipis sering terlewat karena sinar lewat di belakangnya
        if (scene <= ray && ray - scene <= abs(scene) * SSR_EMISSIVE_THICK && ssrEmissiveTexel(p.xy) > 0.02) {
            found = true;
            hitT = t;
            foundCoord = vec3(p.xy, sampleDepth(s_GbufferDepth, p.xy));
            break;
        }
        prevRay = ray;
        prevT = t;
    }
#endif
    // fix 153: distant mountains. The march missed: look ONCE where the ray ends up at infinity; far geometry there is the reflection.
    if (!found && reflectedView.z * viewPos.z > 0.0 && (u_invView * vec4(reflectedView, 0.0)).y > 0.0) {
        vec2 farUv = (viewToProj(reflectedView * 10000.0, u_proj) * vpScale).xy;
        if (all(greaterThan(farUv, vec2(0.0))) && all(lessThan(farUv, vpScale.xy))) {
            float farDepth = sampleDepth(s_GbufferDepth, farUv);
            if (farDepth < 1.0 && length(projToView(vec3(farUv / vpScale.xy * 2.0 - 1.0, farDepth), u_invProj)) > SSR_FAR_HIT_MIN) {
                found = true;
                hitT = 0.0;
                foundCoord = vec3(farUv, farDepth);
            }
        }
    }
    if (!found) return;

    // confidence = min(screen edge fade, end of ray fade, facing of the hit, roughness fade)
    vec2 edge = foundCoord.xy * 2.0 - 1.0;
    edge.x = pow(max(abs(edge.x), 1e-4), SSRFadingParamsAndThickness.x * CameraData.z);
    edge.y = pow(max(abs(edge.y), 1e-4), SSRFadingParamsAndThickness.y);
    vec3 hitNormal = octToNdirSnorm(texture(s_GbufferNormal, foundCoord.xy).rg);
    vec3 reflectedWorld = normalize((u_invView * vec4(reflectedView, 0.0)).xyz);

    // facing: the engine used 1 - dot(hit normal, ray), which is 0 for a hit whose normal points along the ray. Leaves / grass keep an UP normal in the
    // G-buffer: seen from a water surface (ray goes up) every one of them counted as a back face = a hole in the reflection of a forest. Only the
    // clear back faces (normal nearly along the ray) lose confidence now, and never all of it.
    float facing = 1.0 - SSR_FACING_LOSS * smoothstep(SSR_FACING_START, 0.95, dot(normalize(hitNormal), reflectedWorld));
    float conf = min(
        min(
            min((1.0 - edge.x) * (1.0 - edge.y),
                1.0 - smoothstep(SSRFadingParamsAndThickness.z, 1.0, hitT / tEnd)),
            facing),
        calcRoughnessFading(roughness));

    fragData0 = vec4(foundCoord, conf * stretchK);
#endif

// currently unused
#if SSR_RAY_MARCH_HZB_PASS
    fragData0 = vec4(0.0);
#endif

// fill a pixel without hit: nearest hit on both sides, vertically and horizontally
#if SSR_FILL_GAPS_PASS
    vec4 center = texture(s_InputTexture, v_texcoord0);
    if (center.w < -1.5) {   // fix 222: texel SSPT
        fragData0 = center;
        return;
    }
    if (!(center.w >= 0.0)) {
        // fix 166: isi data = KOORDINAT hit, jadi tidak boleh dirata-rata antar benda (dulu dua sumbu / dua sisi dicampur:
        // titik tengahnya menunjuk tempat acak dan berganti tiap frame). Vertikal didahulukan, horizontal hanya kalau gagal.
        for (int axis = 0; axis < 2; axis++) {
            vec2 dir = (axis == 0 ? vec2(0.0, 1.0) : vec2(1.0, 0.0)) * ScreenSize.zw;
            vec4 a = vec4(-1.0);
            vec4 b = vec4(-1.0);
            float da = 0.0;
            float db = 0.0;
            for (int i = 1; i <= SSR_FILL_RADIUS; i++) {
                if (!(a.w >= 0.0)) { a = texture(s_InputTexture, v_texcoord0 + dir * float(i)); da = float(i); }
                if (!(b.w >= 0.0)) { b = texture(s_InputTexture, v_texcoord0 - dir * float(i)); db = float(i); }
            }
            // only holes (hits on BOTH sides) are filled, edges of a reflection do not grow
            if (a.w >= 0.0 && b.w >= 0.0) {
                if (distance(a.xy, b.xy) < SSR_FILL_SAME) center = mix(a, b, da / (da + db));   // permukaan yang sama
                else center = vec4((da <= db ? a : b).xyz, min(a.w, b.w));                    // beda benda: pilih satu
                break;
            }
        }
    }
    fragData0 = center;
#endif

#if SSR_GET_REFLECTED_COLOR_PASS
    vec4 hitData = texture(s_InputTexture, v_texcoord0);
#if SSPT_ENABLED
    if (hitData.w < -1.5) {
        // fix 230: blur tahap 1 (3x3, sadar bidang + normal). Tahap 2 ada di DeferredIndirectSpecular.
        float gd = sampleDepth(s_GbufferDepth, v_texcoord0);
        vec3 Pc = projToView(vec3(v_texcoord0 / ViewportScale.xy * 2.0 - 1.0, gd), u_invProj);
        vec3 nW = octToNdirSnorm(texture(s_GbufferNormal, v_texcoord0).rg);
        vec3 nV = normalize((u_view * vec4(nW, 0.0)).xyz);
        vec4 tap[9];
        float tw[9];
        vec4 mean = vec4(0.0);
        float wsum = 0.0;
        for (int k = 0; k < 9; k++) {
            vec2 tuv = v_texcoord0 + vec2(float(k % 3 - 1), float(k / 3 - 1)) * ScreenSize.zw;
            vec4 h = texture(s_InputTexture, tuv);
            float w = 0.0;
            tap[k] = vec4(0.0);
            if (h.w < -1.5) {
                vec3 Pt = projToView(vec3(tuv / ViewportScale.xy * 2.0 - 1.0, sampleDepth(s_GbufferDepth, tuv)), u_invProj);
                w = exp(-abs(dot(Pt - Pc, nV)) / (0.04 + 0.004 * length(Pc)))
                    * pow(max(dot(nW, octToNdirSnorm(texture(s_GbufferNormal, tuv).rg)), 0.0), 8.0);
                tap[k] = ssptSample(h);
            }
            tw[k] = w;
            mean += tap[k] * w;
            wsum += w;
        }
        mean = wsum > 1e-4 ? mean / wsum : ssptSample(hitData);
        // titik yang jauh lebih terang dari sekitarnya dibatasi (bercak terang)
        float limit = 2.5 * luminance(mean.rgb) + 0.02;
        vec4 cur = vec4(0.0);
        vec4 m2 = vec4(0.0);
        for (int k = 0; k < 9; k++) {
            vec4 v = tap[k];
            v.rgb *= min(1.0, limit / max(luminance(v.rgb), 1e-4));
            cur += v * tw[k];
            m2 += v * v * tw[k];
        }
        if (wsum > 1e-4) { cur /= wsum; m2 /= wsum; } else { cur = mean; m2 = mean * mean; }
        vec4 sigma = sqrt(max(m2 - cur * cur, vec4(0.0)));
        vec2 gPrev = getPreviousUV(vec3(v_texcoord0 / ViewportScale.xy * 2.0 - 1.0, gd));
        if (SSRTemporalAccumulationParams.x > 0.0 && all(greaterThan(gPrev, vec2(0.0))) && all(lessThan(gPrev, vec2(1.0)))) {
            vec4 h = ssrSan(texture(s_PreviousReflectionBuffer, gPrev * ViewportScale.zw));
            // history dijepit ke rentang sekitar frame ini: cahaya lama / milik permukaan lain tidak bisa tertinggal
            h = clamp(h, cur - sigma - vec4(0.01), cur + sigma + vec4(0.01));
            float move = length((gPrev - v_texcoord0 / ViewportScale.xy) * ScreenSize.xy);
            cur = mix(h, cur, mix(0.10, 0.60, smoothstep(0.2, 2.0, move)));
        }
        fragData0 = ssrSan(max(cur, vec4(0.0)));
        return;
    }
#endif
    vec4 reflColor = specularReflection(hitData, getReflectedColor(hitData));
    vec4 history = reflColor;

    // a pixel without a hit has no reflection: nothing to resolve (the old resolve blended it with its neighbours, ghosts and speckles)
    if (hitData.w < 0.0) {
        fragData0 = vec4(0.0);
#if SSR_TEMPORAL_ENABLED
        // hysteresis: the previous reflection of this point fades out over a few frames (ray hits at thin edges come and go from frame to frame = twitching)
        if (SSRTemporalAccumulationParams.x > 0.0) {
            float d0 = sampleDepth(s_GbufferDepth, v_texcoord0);
            vec2 pUV = getPreviousUV(vec3(v_texcoord0 * 2.0 - 1.0, d0));
            vec4 pv = ssrSan(texture(s_PreviousReflectionBuffer, pUV * ViewportScale.zw));
            // only when the picture is STILL: while moving the old reflection is a ghost, not a hysteresis
            float mv = length((pUV - v_texcoord0) * ScreenSize.xy);
            if (mv < 0.1 && pv.a > 0.02 && all(greaterThan(pUV, vec2(0.0))) && all(lessThan(pUV, vec2(1.0)))) fragData0 = vec4(pv.rgb, pv.a * SSR_NOHIT_KEEP);
        }
#endif
        return;
    }

#if SSR_TEMPORAL_ENABLED
    // reprojection shift of this pixel (pixels): decides about the weight of the new frame AND whether the neighbour statistics are needed at all
    // The history lives at the SURFACE point of this pixel (the reflection buffer is one value per surface pixel). It was reprojected with the depth of the HIT
    // (hitData.z) before: a different point, different shift = the smear when the camera moved. Same convention as getReflectedColor.
    float d0 = sampleDepth(s_GbufferDepth, v_texcoord0);
    vec2 prevUV = getPreviousUV(vec3(v_texcoord0 * 2.0 - 1.0, d0));
    float movePx = length((prevUV - v_texcoord0) * ScreenSize.xy);
    bool prevInside = all(greaterThan(prevUV, vec2(0.002))) && all(lessThan(prevUV, vec2(0.998)));
    float reject = 0.0;
    if (SSRTemporalAccumulationParams.x > 0.0) {
        vec4 prev = ssrSan(texture(s_PreviousReflectionBuffer, prevUV * ViewportScale.zw));
        history = (prev.a > 0.0 && prevInside) ? prev : reflColor;
        float dCol = length(history.rgb - reflColor.rgb) / (max(length(reflColor.rgb), length(history.rgb)) + 0.08);
        reject = max(smoothstep(SSR_REJECT_LO, SSR_REJECT_HI, dCol), smoothstep(0.5 * SSR_REJECT_ALPHA, SSR_REJECT_ALPHA * 2.0, abs(history.a - reflColor.a)));
        if (movePx > SSR_STATS_MOVE_PX && movePx < SSR_TEMPORAL_MOVE_PX) {
            // statistics of the reflected colour around this pixel (Welford). ONLY neighbours that have a hit count (black for the others made sigma huge at every edge).
            // A still picture has no ghost to clamp: this loop (9 taps, each a depth fetch and a reprojection) only runs where the pixel moves.
            int radius = min(int(SSRTemporalAccumulationParams.z), SSR_STATS_RADIUS);
            vec4 mean = vec4(0.0);
            vec4 m2 = vec4(0.0);
            float count = 0.0;
            for (int x = -radius; x <= radius; ++x) {
                for (int y = -radius; y <= radius; ++y) {
                    vec4 nHit = texture(s_InputTexture, v_texcoord0 + vec2(float(x), float(y)) * ScreenSize.zw);
                    if (nHit.w < 0.0) continue;
                    vec4 nColor = getReflectedColor(nHit);
                    count += 1.0;
                    vec4 delta = nColor - mean;
                    mean += delta / count;
                    m2 += delta * (nColor - mean);
                }
            }
            vec4 sigma = sqrt(max(vec4(0.0), m2 / vec4(max(count - 1.0, 1.0))));
            // too few neighbours to know the spread: no clamp, only the new frame (no ghost)
            history = count >= 3.0 ? clamp(history, mean - sigma * min(SSRTemporalAccumulationParams.y, SSR_TEMPORAL_SIGMA),
                mean + sigma * min(SSRTemporalAccumulationParams.y, SSR_TEMPORAL_SIGMA)) : reflColor;
        }
    }
    // diam: perbedaan antar frame = noise jitter, bukan ghost, jadi history jangan langsung dibuang
    float moveK = smoothstep(0.1, SSR_TEMPORAL_MOVE_PX, movePx);
    reject *= mix(SSR_REJECT_STILL, 1.0, moveK);
    // still picture: mostly history (stable); moving: mostly the new frame (no smear). The shift of the reprojection says which.
    float newW = mix(SSR_TEMPORAL_NEW, SSR_TEMPORAL_NEW_MOVING, smoothstep(0.1, SSR_TEMPORAL_MOVE_PX, movePx));
    newW = mix(max(newW, SSRTemporalAccumulationParams.w * moveK), 1.0, reject);
    fragData0 = ssrSan(mix(history, reflColor, newW));
#else
    // fix 112: no history at all. The picture is the raw result of this frame (hit colour of the previous frame colour buffer at the hit, nothing blended
    // with the previous reflection buffer): what you see is what the march finds, with no smear and no ghost while moving.
    fragData0 = reflColor;
#endif
#endif
}
#endif
