#ifndef SSR_INCLUDED
#define SSR_INCLUDED

// (fix 48: this file is now only included by the ScreenSpaceReflections material; the shading passes read s_SSRTexture, see lib/ssr_sample.glsl)
// Screen space reflections v2: the ray is marched in SCREEN space (even pixel stride, perspective
// correct depth), then refined with a binary search. No noise, no blur.
// v1 marched exponentially growing world steps: far steps skipped thin objects and the ray started
// inside the depth of its own surface at grazing angles, which left gaps and holes.
//
// Camera is at the origin (camera relative world space).
// Needs u_viewProj, u_invViewProj, lib/common.glsl (sampleDepth) and the G-buffer normal helpers.

#define SSR_STEPS 64            // max coarse steps
#define SSR_STRIDE_MIN 1.5      // pixels per step for short rays (long rays use a larger stride)
#define SSR_REFINE_STEPS 6      // binary search steps (engine: SSRRayMarchingParams.w when it is set)
#define SSR_STEP_GROWTH 0.035   // each step is this much longer than the one before: fine steps at the surface (contact, thin objects), coarse far away.
                                // A constant stride skips thin objects (holes) and leaves stair steps (banding); a growing one keeps both under control
#define SSR_FAR_MIN 8.0         // blocks: a far plane below this is not a real value (unbound uniform): the define is used
#define SSR_MAX_DIST 240.0      // blocks
#define SSR_BIAS_ABS 0.02       // blocks: ray must be this far behind a surface to count as a hit
#define SSR_BIAS_REL 0.004      // ... plus this fraction of the view depth (kills self intersection)
#define SSR_THICK_ABS 0.45      // blocks: assumed depth of an object behind its surface
#define SSR_THICK_REL 0.03      // ... plus this fraction of the view depth
// Water mirror (final pass): the mirror ray starts on a flat plane, so the surfaces it can hit are real objects and not "something behind a
// silhouette". The generic thickness (0.45 + 3 % of the depth = 3.5 blocks at 100 blocks) let a ray pass BEHIND a far thin object by 3 blocks
// and still count as a hit: ghost columns / smear under islands and trees. Thin here.
#define SSR_WATER_THICK_ABS 0.30
#define SSR_WATER_THICK_REL 0.010
#define SSR_EDGE_FADE 0.05      // fade of the hit near the screen border
#define SSR_ROUGH_START 0.16    // full mirror below this roughness
#define SSR_ROUGH_END 0.58      // no reflection above this roughness
#define SSR_SMOOTH_POWER 2.0    // fade curve: >1 = the reflection fades out faster as the roughness grows (adaptive, not on / off)
#define SSR_SKY_HORIZON 0.30    // a missed ray only shows sky when it points up: fades in from R.y = -0.02 to this value

#define SSR_NORMAL_SMOOTH 0.65  // 0 = reflect the mapped normal, 1 = reflect the flat face (no sparkles)

// Normal used for the reflection ray. Hi-res normal maps have texel-level noise; reflecting that
// makes sky/ground sparkles (blue flecks on metal). Blend towards the geometric normal.
// `ngRaw` = cross(dFdx(worldPos), dFdy(worldPos)), computed by the caller in uniform control flow.
vec3 ssrReflectionNormal(vec3 ngRaw, vec3 normal, vec3 viewDir) {
    float len = length(ngRaw);
    if (!(len > 1e-9)) return normal;
    vec3 ng = ngRaw / len;
    if (dot(ng, viewDir) > 0.0) ng = -ng;
    float valid = smoothstep(0.55, 0.8, dot(ng, normal));
    return normalize(mix(normal, ng, valid * SSR_NORMAL_SMOOTH));
}

vec2 ssrNdcToUv(vec2 ndc) {
    vec2 uv = ndc * 0.5 + 0.5;
#if !TRANSPILE_TARGET__GLSL
    uv.y = 1.0 - uv.y;
#endif
    return uv;
}

vec2 ssrUvToNdc(vec2 uv) {
    vec2 n = uv * 2.0 - 1.0;
#if !TRANSPILE_TARGET__GLSL
    n.y = -n.y;
#endif
    return n;
}

// World position (camera relative) -> screen uv. false = behind the camera or off screen.
bool ssrProject(vec3 p, out vec2 uv) {
    vec4 c = u_viewProj * vec4(p, 1.0);
    uv = ssrNdcToUv(c.xy / max(c.w, 1e-4));
    return c.w > 0.05 && all(greaterThan(uv, vec2(0.002))) && all(lessThan(uv, vec2(0.998)));
}

// Exact (point sampled) depth: bilinear depth blends a near and a far surface into a floating
// one, which is a source of ghost hits and holes along silhouettes.
float ssrFetchDepth(sampler2D depthTex, vec2 uv) {
    ivec2 size = textureSize(depthTex, 0);
    ivec2 p = clamp(ivec2(uv * vec2(size)), ivec2(0), size - 1);
    float d = texelFetch(depthTex, p, 0).r;
#if TRANSPILE_TARGET__GLSL
    d = d * 2.0 - 1.0;
#endif
    return d;
}

// View depth (clip w) of the scene at uv. Sky returns a huge value.
float ssrSceneW(sampler2D depthTex, vec2 uv, out bool sky) {
    float d = ssrFetchDepth(depthTex, uv);
    sky = d >= 0.99999;
    if (sky) return 1e6;
    vec2 ndc = uv * 2.0 - 1.0;
#if !TRANSPILE_TARGET__GLSL
    ndc.y = -ndc.y;
#endif
    // invViewProj * (ndc, 1) = (world, 1) / clipW
    float h = (u_invViewProj * vec4(ndc, d, 1.0)).w;
    return 1.0 / max(h, 1e-6);
}

// Returns the confidence (0 = nothing hit). The caller reads the colour at hitUv.
// res = pixel size of the screen the ray is measured in (engine: ScreenSize.xy), maxDist = blocks (engine: far plane), jitter 0..1 = per pixel
// offset of the first step (breaks the stair step pattern of a fixed stride), refineSteps = binary search steps.
float ssrMarchT(sampler2D depthTex, sampler2D normalTex, vec3 origin, vec3 dir,
    vec2 res, float maxDist, int refineSteps, float jitter,
    float thickAbs, float thickRel,
    out vec2 hitUv, out float hitDist) {
    hitUv = vec2(0.0);
    hitDist = 0.0;

    vec4 c0 = u_viewProj * vec4(origin, 1.0);
    if (c0.w <= 0.05) return 0.0;

    // end point, clipped against the near plane
    float rayLen = maxDist;
    vec4 c1 = u_viewProj * vec4(origin + dir * rayLen, 1.0);
    if (c1.w < 0.05) {
        rayLen *= (c0.w - 0.05) / (c0.w - c1.w);
        c1 = u_viewProj * vec4(origin + dir * rayLen, 1.0);
    }

    float k0 = 1.0 / c0.w;
    float k1 = 1.0 / max(c1.w, 0.05);
    vec2 s0 = ssrNdcToUv(c0.xy * k0);
    vec2 s1 = ssrNdcToUv(c1.xy * k1);
    vec2 dS = s1 - s0;

    // clip the screen space segment to the screen
    float tx = dS.x > 1e-7 ? (1.0 - s0.x) / dS.x : (dS.x < -1e-7 ? -s0.x / dS.x : 1e9);
    float ty = dS.y > 1e-7 ? (1.0 - s0.y) / dS.y : (dS.y < -1e-7 ? -s0.y / dS.y : 1e9);
    float tEnd = min(1.0, min(tx, ty));

    float pixLen = length(dS * res) * tEnd;
    if (pixLen < 2.0) return 0.0;

    float nSteps = clamp(floor(pixLen / SSR_STRIDE_MIN), 1.0, float(SSR_STEPS));
    // step i is (1 + growth * i) times the first one; the first one is chosen so that all steps together span the segment
    float ds0 = tEnd / (nSteps + SSR_STEP_GROWTH * nSteps * (nSteps - 1.0) * 0.5);

    float t = ds0 * jitter;
    float prevT = 0.0;
    float prevF = -1.0;

    for (int i = 0; i < SSR_STEPS; i++) {
        if (float(i) >= nSteps) break;
        t = min(t + ds0 * (1.0 + SSR_STEP_GROWTH * float(i)), tEnd);

        vec2 uv = s0 + dS * t;
        float rayW = 1.0 / mix(k0, k1, t);
        bool sky;
        float sceneW = ssrSceneW(depthTex, uv, sky);
        float bias = SSR_BIAS_ABS + SSR_BIAS_REL * rayW;
        float f = sky ? -1.0 : (rayW - sceneW - bias);

        if (f > 0.0 && prevF <= 0.0) {
            // the ray went behind a surface between prevT and t: binary search the crossing
            float lo = prevT;
            float hi = t;
            for (int j = 0; j < 12; j++) {
                if (j >= refineSteps) break;
                float mid = 0.5 * (lo + hi);
                bool midSky;
                float midScene = ssrSceneW(depthTex, s0 + dS * mid, midSky);
                float midRay = 1.0 / mix(k0, k1, mid);
                float midF = midSky ? -1.0
                    : (midRay - midScene - (SSR_BIAS_ABS + SSR_BIAS_REL * midRay));
                if (midF > 0.0) hi = mid;
                else lo = mid;
            }

            vec2 huv = s0 + dS * hi;
            float hitRayW = 1.0 / mix(k0, k1, hi);
            bool hsky;
            float hitSceneW = ssrSceneW(depthTex, huv, hsky);
            float thick = thickAbs + thickRel * hitRayW;

            // behind a thin foreground object (silhouette) -> not a real hit, keep marching
            if (!hsky && (hitRayW - hitSceneW) < thick + SSR_BIAS_ABS + SSR_BIAS_REL * hitRayW) {
                // reject the back side of surfaces: the stored normal must face the ray
                ivec2 nsz = textureSize(normalTex, 0);
                vec2 nrm = texelFetch(normalTex,
                    clamp(ivec2(huv * vec2(nsz)), ivec2(0), nsz - 1), 0).rg;
                vec3 hn = octToNdirSnorm(nrm);
                float facing = smoothstep(-0.30, 0.10, dot(hn, -dir));

                vec2 edge = smoothstep(vec2(0.0), vec2(SSR_EDGE_FADE), huv)
                    * smoothstep(vec2(0.0), vec2(SSR_EDGE_FADE), 1.0 - huv);

                float conf = edge.x * edge.y * facing;
                if (conf > 0.0) {
                    hitUv = huv;
                    // clip w is linear along the ray: recover the distance travelled
                    float dw = c1.w - c0.w;
                    hitDist = abs(dw) > 1e-3 ? rayLen * (hitRayW - c0.w) / dw : rayLen * hi;
                    hitDist = clamp(hitDist, 0.0, rayLen);
                    return conf;
                }
            }
        }
        prevT = t;
        prevF = f;
    }
    return 0.0;
}


// Original signature (the ScreenSpaceReflections pass uses it): the generic thickness.
float ssrMarch(sampler2D depthTex, sampler2D normalTex, vec3 origin, vec3 dir,
    vec2 res, float maxDist, int refineSteps, float jitter,
    out vec2 hitUv, out float hitDist) {
    return ssrMarchT(depthTex, normalTex, origin, dir, res, maxDist, refineSteps, jitter,
        SSR_THICK_ABS, SSR_THICK_REL, hitUv, hitDist);
}

// The same march with the constants of this file (the final pass uses it).
float traceSSR(sampler2D depthTex, sampler2D normalTex, vec3 origin, vec3 dir,
    out vec2 hitUv, out float hitDist) {
    return ssrMarch(depthTex, normalTex, origin, dir, vec2(textureSize(depthTex, 0)), SSR_MAX_DIST, SSR_REFINE_STEPS, 0.5, hitUv, hitDist);
}

// Mirror of the water surface: thin objects only (see SSR_WATER_THICK_*).
float traceSSRWater(sampler2D depthTex, sampler2D normalTex, vec3 origin, vec3 dir,
    out vec2 hitUv, out float hitDist) {
    return ssrMarchT(depthTex, normalTex, origin, dir, vec2(textureSize(depthTex, 0)), SSR_MAX_DIST, SSR_REFINE_STEPS, 0.5,
        SSR_WATER_THICK_ABS, SSR_WATER_THICK_REL, hitUv, hitDist);
}

#endif
