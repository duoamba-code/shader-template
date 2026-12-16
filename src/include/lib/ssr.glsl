#ifndef SSR_INCLUDED
#define SSR_INCLUDED

// Screen space reflections: exponential ray march + binary search. No noise, no blur.
// Camera is at the origin (camera relative world space).
// Needs u_viewProj, u_invViewProj and lib/space_transf.glsl.

#define SSR_STEPS 80            // coarse steps
#define SSR_REFINE_STEPS 8      // binary search steps
#define SSR_FIRST_STEP 0.15     // blocks
#define SSR_STEP_GROWTH 1.06    // 80 steps reach about 260 blocks
#define SSR_THICKNESS 0.6       // blocks, assumed depth of an object behind its surface
#define SSR_ROUGH_START 0.30    // full mirror below this roughness
#define SSR_ROUGH_END 0.60      // no reflection above this roughness

// Ray distance minus scene distance at point p (> 0: the ray is behind the surface).
// Returns false when p leaves the screen or there is only sky there.
bool ssrSample(sampler2D depthTex, vec3 p, out vec2 uv, out float diff) {
    diff = -1.0;
    uv = vec2(-1.0);
    vec4 clip = u_viewProj * vec4(p, 1.0);
    if (clip.w <= 0.0) return false;
    uv = viewToProj(p, u_viewProj).xy;
    if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) return false;
    float depth = sampleDepth(depthTex, uv);
    if (depth >= 1.0) return false;
    vec3 scene = projToWorld(vec3(clip.xy / clip.w, depth), u_invViewProj);
    diff = length(p) - length(scene);
    return true;
}

// Returns the confidence (0 = nothing hit). The caller reads the colour at hitUv.
float traceSSR(sampler2D depthTex, vec3 origin, vec3 dir, out vec2 hitUv, out float hitDist) {
    hitUv = vec2(0.0);
    hitDist = 0.0;
    float stepLen = SSR_FIRST_STEP;
    float t = 0.0;
    float prevT = 0.0;
    float prevDiff = -1.0;

    for (int i = 0; i < SSR_STEPS; i++) {
        t += stepLen;
        stepLen *= SSR_STEP_GROWTH;

        vec2 uv;
        float diff;
        bool valid = ssrSample(depthTex, origin + dir * t, uv, diff);
        if (!valid && (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0))))) break;

        if (diff > 0.0 && prevDiff <= 0.0) {
            float lo = prevT;
            float hi = t;
            for (int j = 0; j < SSR_REFINE_STEPS; j++) {
                float mid = 0.5 * (lo + hi);
                vec2 midUv;
                float midDiff;
                ssrSample(depthTex, origin + dir * mid, midUv, midDiff);
                if (midDiff > 0.0) hi = mid;
                else lo = mid;
            }
            float hitDiff;
            if (ssrSample(depthTex, origin + dir * hi, hitUv, hitDiff)
                && hitDiff < max(SSR_THICKNESS, 0.01 * hi)) {
                vec2 edge = smoothstep(vec2(0.0), vec2(0.05), hitUv)
                    * smoothstep(vec2(0.0), vec2(0.05), 1.0 - hitUv);
                hitDist = hi;
                return edge.x * edge.y;
            }
            // passed behind a foreground object: keep marching
        }
        prevT = t;
        prevDiff = diff;
    }
    return 0.0;
}

#endif
