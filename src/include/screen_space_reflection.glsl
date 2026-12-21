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

// previous frame uv of the point that a pass pixel sees (the original: invProj -> invView -> prevViewProj)
vec2 getPreviousUV(vec3 ndc) {
    vec3 viewPos = projToView(ndc, u_invProj);
    vec3 worldPos = (u_invView * vec4(viewPos, 1.0)).xyz;
    vec4 prevClipPos = u_prevViewProj * vec4(worldPos, 1.0);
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
    float roughnessFadeDist = SSRRoughnessCutoffParams.x - SSRRoughnessCutoffParams.y;
    float roughnessLerpAlpha = (max(roughness, SSRRoughnessCutoffParams.y)
        - SSRRoughnessCutoffParams.y) / roughnessFadeDist;
    return mix(1.0, 0.0, roughnessLerpAlpha);
}

// colour of the previous frame at the point hit by the ray stored in `hit` (alpha < 0 = no hit = black)
vec4 getReflectedColor(vec4 hit) {
    if (hit.w < 0.0) return vec4(0.0);
    float depth = sampleDepth(s_GbufferDepth, hit.xy);
    vec2 prevUV = getPreviousUV(vec3(hit.xy * 2.0 - 1.0, depth));
    return vec4(texture(s_RasterColor, prevUV).rgb, hit.w);
}

// Fix 88: NO noise in this pass. No temporal accumulation (no history, no neighbourhood statistics, no clamp: that was the grain and the shimmer), no jitter,
// no random offset. The result of a pixel is a pure function of this frame's depth / normal: the same picture every frame = stable.
// Anti banding: the linear search is fine and dense (small stride, many steps), then the hit is refined with a long binary search, so the hit position
// is exact to a small fraction of a pixel instead of snapping to the stride (that snapping was the bands / stair steps in the reflection).
#define SSR_STEPS_MIN 64         // at least this many coarse steps
#define SSR_STRIDE_MAX 1.5       // pixels per step, at most (the engine value is larger)
#define SSR_REFINE_MIN 10        // binary search steps
#define SSR_STEP_GROWTH 0.02     // step i is (1 + growth * i) strides long: fine near the surface (contact, thin objects), coarse far away

float ssrT(float i) {
    return i * (1.0 + SSR_STEP_GROWTH * i);   // distance (in strides) of step i
}

#if !SSR_RAY_MARCH_HZB_PASS
layout(location = 0) in vec2 v_texcoord0;
#endif
#if SSR_RAY_MARCH_PASS
layout(location = 1) in vec2 v_projPos;
#endif

out vec4 fragData0;

void main() {
#if SSR_RAY_MARCH_PASS
    fragData0 = vec4(0.0, 0.0, 0.0, -1.0);

    // centre of the pixel (the uv is already scaled by ViewportScale)
    vec2 uv = (floor(v_texcoord0 * ScreenSize.xy) + 0.5) * ScreenSize.zw;

    uvec4 data16 = texelFetch(s_GbufferRoughness, ivec2(vec2(textureSize(s_GbufferRoughness, 0)) * uv), 0) & 0xFFFFu;
    float roughness = float(data16.r >> 8) / 255.0;
    if (roughness > SSRRoughnessCutoffParams.x) return;

    int binarySteps = max(int(SSRRayMarchingParams.w), SSR_REFINE_MIN);

    float depth = sampleDepth(s_GbufferDepth, uv);
    vec3 viewPos = projToView(vec3(v_projPos, depth), u_invProj);
    vec3 normal = octToNdirSnorm(texture(s_GbufferNormal, uv).rg);
    vec3 viewNormal = normalize((u_view * vec4(normal, 0.0)).xyz);

    vec3 reflectedView = normalize(reflect(normalize(viewPos), viewNormal));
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
    vec3 rayStepSS = raySpanSS / majorPx * min(SSRRayMarchingParams.y, SSR_STRIDE_MAX);

    // steps until the ray leaves the screen (x, y, z), at most SSRRayMarchingParams.x
    vec3 tNeg = rayStartSS / rayStepSS;
    vec3 tPos = (vec3(1.0) - rayStartSS) / rayStepSS;
    float tx = rayStepSS.x < 0.0 ? abs(tNeg.x) : tPos.x;
    float ty = rayStepSS.y < 0.0 ? abs(tNeg.y) : tPos.y;
    float tz = rayStepSS.z < 0.0 ? abs(tNeg.z) : tPos.z;
    float tExit = clamp(min(min(tx, ty), tz), 0.0, 4096.0);
    int stepsCount = max(int(SSRRayMarchingParams.x), SSR_STEPS_MIN);
    float tEnd = max(min(tExit, ssrT(float(stepsCount))), 1.0);   // where the ray ends: leaves the screen or runs out of steps

    // linear search (steps grow with the distance, see ssrT)
    float thickness = SSRFadingParamsAndThickness.w;
    bool found = false;
    float foundT = 0.0;
    float beforeT = 0.0;
    vec3 foundCoord = vec3(0.0);
    float prevRayDepth = projToLinearDepth(rayStartSS.z);
    for (int i = 1; i <= stepsCount; i++) {
        float t = ssrT(float(i));
        if (t > tExit) break;
        vec3 posSS = rayStartSS + rayStepSS * t;
        float rayLinearDepth = projToLinearDepth(posSS.z);
        float sceneLinearDepth = projToLinearDepth(sampleDepth(s_GbufferDepth, posSS.xy));
        if (sceneLinearDepth <= rayLinearDepth
            && prevRayDepth <= (sceneLinearDepth + thickness * sceneLinearDepth)) {
            found = true;
            foundT = t;
            foundCoord = posSS;
            break;
        }
        beforeT = t;
        prevRayDepth = rayLinearDepth;
    }
    if (!found) return;

    // binary refinement between the last step before the hit and the hit
    float tBefore = beforeT;
    float tAfter = foundT;
    float hitT = tAfter;
    for (int i = 0; i < binarySteps; i++) {
        float tMid = (tBefore + tAfter) * 0.5;
        vec3 posMid = rayStartSS + rayStepSS * tMid;
        float rayLinearDepth = projToLinearDepth(posMid.z);
        float sceneLinearDepth = projToLinearDepth(sampleDepth(s_GbufferDepth, posMid.xy));
        if (rayLinearDepth > sceneLinearDepth) {
            tAfter = tMid;
            hitT = tMid;
            foundCoord = posMid;
        } else {
            tBefore = tMid;
        }
    }

    // confidence = min(screen edge fade, end of ray fade, facing of the hit, roughness fade)
    vec2 edge = foundCoord.xy * 2.0 - 1.0;
    edge.x = pow(abs(edge.x), SSRFadingParamsAndThickness.x * CameraData.z);
    edge.y = pow(abs(edge.y), SSRFadingParamsAndThickness.y);
    vec3 hitNormal = octToNdirSnorm(texture(s_GbufferNormal, foundCoord.xy).rg);
    vec3 reflectedWorld = normalize((u_invView * vec4(reflectedView, 0.0)).xyz);

    float conf = min(
        min(
            min((1.0 - edge.x) * (1.0 - edge.y),
                1.0 - smoothstep(SSRFadingParamsAndThickness.z, 1.0, hitT / tEnd)),
            clamp(1.0 - dot(normalize(hitNormal), reflectedWorld), 0.0, 1.0)),
        calcRoughnessFading(roughness));

    fragData0 = vec4(foundCoord, conf);
#endif

// currently unused
#if SSR_RAY_MARCH_HZB_PASS
    fragData0 = vec4(0.0);
#endif

// fill a pixel without hit from the hits above and below it
#if SSR_FILL_GAPS_PASS
    vec2 px = ScreenSize.zw;
    vec4 center = texture(s_InputTexture, v_texcoord0);
    if (!(center.w >= 0.0)) {
        vec4 up = texture(s_InputTexture, v_texcoord0 + vec2(0.0, px.y));
        vec4 down = texture(s_InputTexture, v_texcoord0 + vec2(0.0, -px.y));
#if EXTENDED_GAP_FILL__ON
        if (!(up.w >= 0.0)) up = texture(s_InputTexture, v_texcoord0 + vec2(0.0, px.y * 2.0));
        if (!(down.w >= 0.0)) down = texture(s_InputTexture, v_texcoord0 + vec2(0.0, -px.y * 2.0));
#endif
        if (up.w >= 0.0 && down.w >= 0.0) center = (up + down) * 0.5;
    }
    fragData0 = center;
#endif

#if SSR_GET_REFLECTED_COLOR_PASS
    vec4 hitData = texture(s_InputTexture, v_texcoord0);
    vec4 reflColor = getReflectedColor(hitData);

    // a pixel without a hit has no reflection: nothing to resolve (the old resolve blended it with its neighbours, ghosts and speckles)
    if (hitData.w < 0.0) {
        fragData0 = vec4(0.0);
        return;
    }

    // current frame only (fix 88): the colour of the previous frame at the reprojected hit, nothing blended with older reflection frames
    fragData0 = reflColor;
#endif
}
#endif
