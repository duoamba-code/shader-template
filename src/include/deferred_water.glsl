#include "lib/bgfx_uniforms.glsl"

///////////////////////////////////////////////////////////
// VERTEX SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__VERTEX
#if FALLBACK_PASS
void main() {
    gl_Position = vec4(0.0);
}
#else
in vec3 a_position;
in vec2 a_texcoord0;

layout(location = 0) out vec2 v_texcoord0;
layout(location = 1) out vec2 v_projPos;

void main() {
    v_texcoord0 = a_texcoord0;
    v_projPos = a_position.xy * 2.0 - 1.0;
    gl_Position = vec4(a_position.xy * 2.0 - 1.0, a_position.z, 1.0);
}
#endif
#endif //SHADER_STAGE__VERTEX

///////////////////////////////////////////////////////////
// FRAGMENT SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__FRAGMENT
#if FALLBACK_PASS
out vec4 fragColor;
void main() {
    fragColor = vec4(0.0);
}
#else
uniform vec4 FogColor;
uniform vec4 FogAndDistanceControl;
uniform vec4 RenderChunkFogAlpha;
uniform vec4 CameraIsUnderwater;
#define UW_CAMERA_UNIFORM 1
#define WATER_EYE_UNIFORM 1
uniform vec4 SunDir;
uniform vec4 MoonDir;
uniform vec4 SunColor;
uniform vec4 FogSkyBlend;
uniform vec4 DirectionalLightSourceWorldSpaceDirection;

SAMPLER2D(s_SceneDepth);
SAMPLER2D(s_WaterDepth);
SAMPLER2D(s_PreviousFrameAverageLuminance);
SAMPLER2D(s_Normal);

#include "lib/common.glsl"
#include "lib/space_transf.glsl"
#include "lib/fog.glsl"
#include "lib/materials.glsl"
#include "lib/clouds.glsl"
#include "lib/volumetric_rays.glsl"
#include "lib/water_light.glsl"

layout(location = 0) in vec2 v_texcoord0;
layout(location = 1) in vec2 v_projPos;

out vec4 fragColor;

#define WATER_SURFACE_ALPHA 0.5   // Mirai: opacity air dilihat dari luar
#define WATER_ALPHA_MAX 0.65      // fix 89: alpha dari atas tidak pernah lebih dari ini. Refleksi air (SSR + probe, DeferredIndirectSpecular) sudah ada di scene
                                  // saat pass ini menimpa dengan (1 - alpha); alpha mendekati 1 di air dalam menghapusnya sepenuhnya. 1.0 = perilaku lama.
#define WATER_DEBUG 0             // 1 = warnai semua piksel yang digambar pass ini (ungu)
#define WATER_WAVE_DEBUG 0        // 1 = tampilkan normal gelombang (rgb = n * 0.5 + 0.5): gelombang terlihat tanpa refleksi

void main() {
    float depth = sampleDepth(s_SceneDepth, v_texcoord0);
    float wdepth = sampleDepth(s_WaterDepth, v_texcoord0);
    // permukaan = depth terdekat (SceneDepth di pass ini bisa permukaan atau dasar)
    bool hasBed = wdepth > 0.01 && wdepth < depth;
    vec3 pos = projToWorld(vec3(v_projPos, hasBed ? wdepth : depth), u_invViewProj);
    float dist = length(pos);
    vec3 dir = pos / max(dist, EPS_4);
    initAtmosphere();

    float alpha;
    vec3 color = waterFogColor();
    float rayLen = dist;

    if (isUnderwaterFog()) {
        vec3 n = octToNdirSnorm(texture(s_Normal, v_texcoord0).rg);
        alpha = clamp01(waterSurfaceAlpha(n, dir, dist));
        color *= alpha;
    } else {
        alpha = WATER_SURFACE_ALPHA;
        rayLen = 4.0;
        if (hasBed) {
            rayLen = distance(projToWorld(vec3(v_projPos, depth), u_invViewProj), pos);
            alpha = min(mix(WATER_SURFACE_ALPHA, 1.0, 1.0 - luminance(waterTransmittance(rayLen))), WATER_ALPHA_MAX);
        }
        color = applyAerial(color, dir, dist) * alpha;
    }

    color += waterRays(isUnderwaterFog() ? vec3(0.0) : pos, dir, rayLen, gl_FragCoord.xy, vec4(0.0));
    color = preExposeLighting(color, texture(s_PreviousFrameAverageLuminance, vec2(0.5)).r);
    fragColor = vec4(san(color), alpha);
#if WATER_WAVE_DEBUG
    fragColor = vec4(octToNdirSnorm(texture(s_Normal, v_texcoord0).rg) * 0.5 + 0.5, 1.0);
#endif
#if WATER_DEBUG == 1
    fragColor = vec4(0.5, 0.0, 0.5, 0.5);
#endif
}
#endif
#endif //SHADER_STAGE__FRAGMENT
