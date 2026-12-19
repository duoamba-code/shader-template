#include "lib/bgfx_uniforms.glsl"

// ScreenSpaceReflections: the ONLY place where reflections are traced (fix 48).
//
//   SSRRayMarch          screen space march (lib/ssr.glsl traceSSR) from the G-buffer surface (the water surface is in the G-buffer too, with
//                        the wave normal, exactly like Mirai). Only the 7 vanilla buffers of this material are read (fix 49: WaterDepth is not
//                        a buffer of this material, the engine does not bind it here). Writes the hit: rg = hit uv, b = distance, a = confidence.
//   SSRFillGaps          pass through (not needed, the march has no noise).
//   SSRGetReflectedColor takes the previous frame colour (RasterColor) at the reprojected hit point, then resolves it over time:
//                        reflection aware reprojection of the history, 3x3 neighbourhood colour clipping (variance box, tonemapped),
//                        confidence clamped to the neighbourhood, faster blend on motion and where the history had to be clipped a lot.
//                        This is the anti ghosting. Output rgb = reflected colour (HDR, pre-exposed, not premultiplied), a = confidence (what DeferredIndirectSpecular expects, as in Mirai).
//
// Engine uniforms that adjust it (every one has a fallback, so an unbound / zero uniform never turns the SSR off):
//   SSRRoughnessCutoffParams  x = roughness above which nothing reflects, y = roughness where the fade out starts
//   SSRRayMarchingParams      w = binary refinement steps
//   SSRTemporalAccumulationParams  a = weight of the new frame in the temporal blend
//   CameraData                near / far plane (in either order): the ray is not longer than the far plane
//   ScreenSize                xy = size of the SSR target in pixels (the stride is measured in these pixels)
// Anti holes: the ray steps grow (thin objects are not skipped), a pixel without a hit takes the colour of its neighbours that look at the same surface (3x3, then a ring
// of 2 pixels) with a lower confidence. Anti banding: the first step is jittered per pixel and the steps are not of constant size.
// Only buffers that the pass really uses are read: the colour pass reads InputTexture, GbufferDepth, RasterColor, PreviousReflectionBuffer (nothing else).
// Reader: DeferredIndirectSpecular (like Mirai). DeferredWater still reads it through sampleSSR() (lib/ssr_sample.glsl).

///////////////////////////////////////////////////////////
// VERTEX SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__VERTEX
in vec3 a_position;
in vec2 a_texcoord0;

#if !SSR_RAY_MARCH_HZB_PASS
layout(location = 0) out vec2 v_texcoord0;
#endif
#if SSR_RAY_MARCH_PASS || SSR_GET_REFLECTED_COLOR_PASS
layout(location = 1) out vec2 v_projPos;
#endif

void main() {
#if !SSR_RAY_MARCH_HZB_PASS
    v_texcoord0 = a_texcoord0;
#endif
#if SSR_RAY_MARCH_PASS || SSR_GET_REFLECTED_COLOR_PASS
    v_projPos = a_position.xy * 2.0 - 1.0;
#endif
    gl_Position = vec4(a_position.xy * 2.0 - 1.0, 0.0, 1.0);
}
#endif

///////////////////////////////////////////////////////////
// FRAGMENT SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__FRAGMENT
uniform vec4 ViewportScale;
uniform vec4 SSRRoughnessCutoffParams;
uniform vec4 SSRRayMarchingParams;
uniform vec4 SSRTemporalAccumulationParams;
uniform vec4 CameraData;
uniform vec4 ScreenSize;

SAMPLER2D(s_GbufferDepth);
SAMPLER2D(s_GbufferNormal);
SAMPLER2D(s_InputTexture);
SAMPLER2D(s_RasterColor);
SAMPLER2D(s_PreviousReflectionBuffer);
USAMPLER2D(s_GbufferRoughness);

#include "lib/common.glsl"
#include "lib/materials.glsl"
#include "lib/space_transf.glsl"
#include "lib/ssr.glsl"

// ---- engine parameters, each with a fallback ----------------------------------------------------------------------------
float ssrRoughCutoff() {
    float c = SSRRoughnessCutoffParams.x;
    return c > 0.05 ? min(c, 1.0) : SSR_ROUGH_END;
}
float ssrRoughFadeStart() {
    float c = ssrRoughCutoff();
    float y = SSRRoughnessCutoffParams.y;
    bool engine = SSRRoughnessCutoffParams.x > 0.05 && y >= 0.0 && y < c - 0.02;   // y is the start of the fade: below the cutoff
    return engine ? y : min(SSR_ROUGH_START, c * 0.5);
}
float ssrBlendRest() {
    float a = SSRTemporalAccumulationParams.a;
    return (a > 0.005 && a <= 1.0) ? a : SSR_TEMPORAL_BLEND;
}
vec2 ssrScreenSize(sampler2D t) {
    vec2 s = ScreenSize.xy;
    return (s.x > 16.0 && s.y > 16.0) ? s : vec2(textureSize(t, 0));
}
float ssrMaxDist() {
    float far = max(CameraData.x, CameraData.y);
    return far > SSR_FAR_MIN ? min(SSR_MAX_DIST, far) : SSR_MAX_DIST;
}
int ssrRefineSteps() {
    float w = SSRRayMarchingParams.w;
    return (w >= 1.0 && w <= 10.0) ? int(w) : SSR_REFINE_STEPS;
}
// interleaved gradient noise: a fixed per pixel pattern in 0..1
float ssrNoise(vec2 p) {
    return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

// ---- temporal resolve ----------------------------------------------------------------------------------------------
#define SSR_TEMPORAL 1                // 0 = no accumulation (the raw reprojected colour of this frame)
#define SSR_TEMPORAL_BLEND 0.12       // weight of the new frame at rest (lower = smoother, slower to follow)
#define SSR_TEMPORAL_BLEND_FAST 0.60  // weight of the new frame when the pixel moves fast on the screen
#define SSR_MOTION_START_PX 1.5       // screen motion (pixels per frame) where the blend starts to speed up
#define SSR_MOTION_END_PX 24.0        // ... and where it is at SSR_TEMPORAL_BLEND_FAST
#define SSR_TEMPORAL_GAMMA 1.25       // half size of the colour box, in standard deviations of the 3x3 neighbourhood
#define SSR_TEMPORAL_MIRROR 1.0       // 1 = smooth surfaces reproject the history by the mirror image (virtual point behind the surface), 0 = by the surface
#define SSR_CLIP_REJECT_START 0.04    // history clipped by more than this (tonemapped colour distance) = the image changed: ...
#define SSR_CLIP_REJECT_END 0.35      // ... the new frame takes over completely at this distance

// The water prepass writes roughness = 0 AND emissive = 0 (data0.r == 0) into the G-buffer: that is how a water surface pixel is recognised here
// (Mirai uses albedo == 0, which is not a buffer of this material).
bool ssrIsWaterTexel(uint dataR) {
    return dataR == 0u;
}

vec3 ssrPos(vec3 c) { return max(san(c), vec3(0.0)); }

// Previous frame uv of a camera relative world position (same convention as the motion vectors of the prepass:
// the point is moved back by u_prevWorldPosOffset). false = behind the camera or outside the previous frame.
bool ssrPrevUv(vec3 worldPos, out vec2 prevUv) {
    vec4 c = u_prevViewProj * vec4(worldPos - u_prevWorldPosOffset.xyz, 1.0);
    prevUv = ssrNdcToUv(c.xy / max(c.w, 1e-4));
    return c.w > 0.05 && all(greaterThan(prevUv, vec2(0.0))) && all(lessThan(prevUv, vec2(1.0)));
}

// Tonemapped space for the temporal filter: one very bright texel (sun glint) cannot dominate the statistics.
vec3 ssrTonemap(vec3 c) {
    c = ssrPos(c);
    return c / (1.0 + max(c.r, max(c.g, c.b)));
}
vec3 ssrInvTonemap(vec3 t) {
    t = clamp(san(t), vec3(0.0), vec3(0.998));      // never negative, never past the pole of the inverse
    return t / max(1.0 - max(t.r, max(t.g, t.b)), 0.002);
}

// Pull p towards the box centre until it is inside the box (clip, not clamp: keeps the hue of the history)
vec3 ssrClipAabb(vec3 center, vec3 ext, vec3 p) {
    vec3 v = p - center;
    vec3 a = abs(v) / max(ext, vec3(1e-4));
    float m = max(a.x, max(a.y, a.z));
    return m > 1.0 ? center + v / m : p;
}

// Colour of the reflection stored at pixel p: the previous frame at the hit point (found by reprojecting the hit).
bool ssrHitColor(ivec2 p, out vec3 color, out float conf, out float hitDist) {
    color = vec3(0.0);
    conf = 0.0;
    hitDist = 0.0;
    ivec2 sz = textureSize(s_InputTexture, 0);
    vec4 h = texelFetch(s_InputTexture, clamp(p, ivec2(0), sz - 1), 0);
    if (!(h.a > 0.0)) return false;

    float d = ssrFetchDepth(s_GbufferDepth, h.xy);          // point sampled, the same way the march found the hit
    vec3 hp = projToWorld(vec3(ssrUvToNdc(h.xy), d), u_invViewProj);
    vec2 puv;
    if (!ssrPrevUv(hp, puv)) return false;

    color = ssrPos(textureLod(s_RasterColor, puv, 0.0).rgb);
    conf = clamp(h.a, 0.0, 1.0);
    hitDist = h.b;
    return true;
}

#define SSR_FILL_CONF 0.9   // confidence of a pixel without a hit of its own, relative to the average of the neighbours that look at the same surface

// Adds the reflection of pixel q to the statistics, but only when q sees the same surface as the centre (view depth within 2 % + 0.15 blocks):
// the reflection of another surface must not leak in. nSim counts those pixels, nHit those of them that have a hit.
void ssrGather(ivec2 q, vec2 isz, float wC, inout vec3 m1, inout vec3 m2, inout float wSum, inout float dSum,
    inout float nSim, inout float nHit, inout float aMax) {
    bool sky;
    float wQ = ssrSceneW(s_GbufferDepth, (vec2(q) + 0.5) / isz, sky);
    if (sky || abs(wQ - wC) > 0.02 * wC + 0.15) return;
    nSim += 1.0;
    vec3 c;
    float a;
    float hd;
    if (!ssrHitColor(q, c, a, hd)) return;
    vec3 t = ssrTonemap(c);
    m1 += t * a;
    m2 += t * t * a;
    wSum += a;
    dSum += hd * a;
    nHit += 1.0;
    aMax = max(aMax, a);
}

#if !SSR_RAY_MARCH_HZB_PASS
layout(location = 0) in vec2 v_texcoord0;
#endif
#if SSR_RAY_MARCH_PASS || SSR_GET_REFLECTED_COLOR_PASS
layout(location = 1) in vec2 v_projPos;
#endif

out vec4 fragData0;

void main() {
    fragData0 = vec4(0.0);

#if SSR_RAY_MARCH_PASS
    // ---- surface of this pixel: the opaque G-buffer surface, or the real water surface -------------------------------
    float sceneDepth = sampleDepth(s_GbufferDepth, v_texcoord0);
    vec3 worldPos = projToWorld(vec3(v_projPos, sceneDepth), u_invViewProj);
    // geometric normal from the screen derivatives: must be taken in uniform control flow, before any return
    vec3 ngRaw = cross(dFdx(worldPos), dFdy(worldPos));

    if (sceneDepth >= 0.99999) return;                      // sky

    ivec2 nsz = textureSize(s_GbufferNormal, 0);
    vec3 normal = octToNdirSnorm(texelFetch(s_GbufferNormal,
        clamp(ivec2(v_texcoord0 * vec2(nsz)), ivec2(0), nsz - 1), 0).rg);
    ivec2 rsz = textureSize(s_GbufferRoughness, 0);
    uvec4 data16 = texelFetch(s_GbufferRoughness,
        clamp(ivec2(v_texcoord0 * vec2(rsz)), ivec2(0), rsz - 1), 0) & 0xFFFFu;
    float roughness = float(data16.r >> 8) / 255.0;
    bool isWater = ssrIsWaterTexel(data16.r);
    float smoothness = pow(1.0 - smoothstep(ssrRoughFadeStart(), ssrRoughCutoff(), roughness), SSR_SMOOTH_POWER);
    if (!isWater && smoothness < 0.002) return;             // too rough for a mirror

    float dist = length(worldPos);
    vec3 viewDir = worldPos / max(dist, EPS_4);

    vec3 nRefl;
    if (isWater) {
        // wave normal of the water prepass, facing the camera
        if (dot(normal, viewDir) > 0.0) normal = -normal;
        nRefl = normal;
    } else {
        nRefl = ssrReflectionNormal(ngRaw, normal, viewDir);
    }
    vec3 R = reflect(viewDir, nRefl);

    vec2 hitUv;
    float hitDist;
    float conf = clamp(san(ssrMarch(s_GbufferDepth, s_GbufferNormal,
        worldPos + normal * (0.02 + dist * 0.002), R,
        ssrScreenSize(s_GbufferDepth), ssrMaxDist(), ssrRefineSteps(), ssrNoise(gl_FragCoord.xy),
        hitUv, hitDist)), 0.0, 1.0);
    // Mirai fades the confidence with the roughness (calcRoughnessFading): a rough surface keeps the sky probe, only a smooth one shows the
    // traced image. Without this the consumer mixes the full SSR image into rough surfaces (indirectSpecular: mix(probe, ssr, ssr.a)).
    if (!isWater) conf *= smoothness;
    if (conf > 0.0) fragData0 = vec4(hitUv, clamp(san(hitDist), 0.0, 1000.0), conf);
#endif

#if SSR_RAY_MARCH_HZB_PASS
    fragData0 = vec4(0.0);
#endif

#if SSR_FILL_GAPS_PASS
    // point fetch of the hit data (filtering would mix hit uvs); v_texcoord0 must be read here or the varying is dropped and the stages do not link
    ivec2 fsz = textureSize(s_InputTexture, 0);
    fragData0 = texelFetch(s_InputTexture, clamp(ivec2(v_texcoord0 * vec2(fsz)), ivec2(0), fsz - 1), 0);
#endif

#if SSR_GET_REFLECTED_COLOR_PASS
    ivec2 ip = ivec2(gl_FragCoord.xy);
    vec2 isz = vec2(textureSize(s_InputTexture, 0));

    bool skyC;
    float wC = ssrSceneW(s_GbufferDepth, v_texcoord0, skyC);
    if (skyC) return;                                        // sky: fragData0 = 0

    // ---- this frame: colour at the hit of this pixel and of the neighbours that look at the same surface (tonemapped) -----
    vec3 curT = vec3(0.0);
    float curA = 0.0;
    float curDist = 0.0;
    vec3 m1 = vec3(0.0);
    vec3 m2 = vec3(0.0);
    float wSum = 0.0;
    float dSum = 0.0;
    float nSim = 1.0;
    float nHit = 0.0;
    float aMax = 0.0;
    {
        vec3 c;
        float a;
        float hd;
        if (ssrHitColor(ip, c, a, hd)) {
            curT = ssrTonemap(c);
            curA = a;
            curDist = hd;
            m1 = curT * a;
            m2 = curT * curT * a;
            wSum = a;
            dSum = hd * a;
            nHit = 1.0;
            aMax = a;
        }
    }
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            if (x == 0 && y == 0) continue;
            ssrGather(ip + ivec2(x, y), isz, wC, m1, m2, wSum, dSum, nSim, nHit, aMax);
        }
    }
    if (curA <= 0.0 && nHit < 2.0) {
        // a hole with (almost) no neighbour in reach: look 2 pixels away
        for (int y = -1; y <= 1; y++) {
            for (int x = -1; x <= 1; x++) {
                if (x == 0 && y == 0) continue;
                ssrGather(ip + ivec2(x, y) * 2, isz, wC, m1, m2, wSum, dSum, nSim, nHit, aMax);
            }
        }
    }
    if (wSum < 1e-4) return;                                 // nothing reflects here, nor next to it (fragData0 = 0)

    vec3 mean = m1 / wSum;
    vec3 sigma = sqrt(max(m2 / wSum - mean * mean, vec3(0.0)));

    if (curA <= 0.0) {
        // no hit of its own (ray skipped a thin object, hit the back side, ...): fill it from the neighbours. Inside a reflection
        // (most similar pixels have a hit) the confidence stays high, at the border of one (few of them have) it falls off.
        if (nHit < 2.0) return;
        curT = mean;
        curDist = dSum / wSum;
        curA = clamp(wSum / nSim, 0.0, 1.0) * SSR_FILL_CONF;
    }

#if SSR_TEMPORAL
    // ---- history -----------------------------------------------------------------------------------------------------
    float sceneDepth = sampleDepth(s_GbufferDepth, v_texcoord0);
    vec3 surf = projToWorld(vec3(v_projPos, sceneDepth), u_invViewProj);

    vec2 uvSurf;
    bool histOk = ssrPrevUv(surf, uvSurf);
    vec2 uvHist = uvSurf;
    if (histOk) {
        // Reflection aware reprojection: on a smooth surface the image moves like a point BEHIND the surface (the virtual
        // point on the view ray, at surface distance + reflected distance), not like the surface itself.
        // (smooth surface = high confidence of the march, which carries the roughness fade: no G-buffer read in this pass)
        float smooth01 = clamp(curA * 1.5, 0.0, 1.0);
        float ds = length(surf);
        vec3 virt = surf * ((ds + curDist) / max(ds, 1e-3));
        vec2 uvVirt;
        if (ssrPrevUv(virt, uvVirt)) uvHist = mix(uvSurf, uvVirt, SSR_TEMPORAL_MIRROR * smooth01);
    }
    vec2 vs = ViewportScale.zw;
    if (vs.x <= 0.0 || vs.y <= 0.0) vs = vec2(1.0);
    vec4 hist = textureLod(s_PreviousReflectionBuffer, uvHist * vs, 0.0);
    histOk = histOk && all(greaterThan(uvHist, vec2(0.0))) && all(lessThan(uvHist, vec2(1.0)))
        && hist.a > 0.002 && hist.a < 1.5;

    vec3 outT = curT;
    float outA = curA;
    if (histOk) {
        float histA = clamp(san(hist.a), 0.0, 1.0);
        vec3 histT = ssrTonemap(san(hist.rgb));

        // colour: clip into the variance box of the current neighbourhood (anything outside it is a ghost)
        vec3 clipped = max(ssrClipAabb(mean, sigma * SSR_TEMPORAL_GAMMA + vec3(0.004), histT), vec3(0.0));
        float clipAmt = length(clipped - histT);
        // confidence: never more than the neighbourhood has this frame
        float aHist = min(histA, max(aMax, curA));

        float speedPx = length((uvSurf - v_texcoord0) * isz);
        float rest = ssrBlendRest();
        float w = mix(rest, max(rest, SSR_TEMPORAL_BLEND_FAST), smoothstep(SSR_MOTION_START_PX, SSR_MOTION_END_PX, speedPx));
        w = mix(w, 1.0, smoothstep(SSR_CLIP_REJECT_START, SSR_CLIP_REJECT_END, clipAmt));

        outT = mix(clipped, curT, w);
        outA = mix(aHist, curA, w);
    }
#else
    vec3 outT = curT;
    float outA = curA;
#endif

    outA = clamp(san(outA), 0.0, 1.0);
    if (outA < 0.002) return;                                  // fragData0 = 0
    // Mirai's contract for s_SSRTexture (read by DeferredIndirectSpecular): rgb = reflected colour (the pre-exposed frame colour, HDR),
    // a = confidence, not premultiplied.
    fragData0 = vec4(ssrInvTonemap(outT), outA);
#endif
}
#endif //SHADER_STAGE__FRAGMENT
