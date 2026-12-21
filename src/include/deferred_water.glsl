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
uniform vec4 SunDir;
uniform vec4 MoonDir;
uniform vec4 SunColor;

#include "lib/lighting.glsl"

in vec3 a_position;
in vec2 a_texcoord0;

layout(location = 0) flat out vec3 v_scatterColor;
layout(location = 1) flat out vec3 v_absorbColor;
layout(location = 2) out vec2 v_texcoord0;
layout(location = 3) out vec2 v_projPos;

void main() {
    v_texcoord0 = a_texcoord0;
    v_projPos = a_position.xy * 2.0 - 1.0;
    vec3 absorbColor, scatterColor;
    calcBaseLighting(SunDir.xyz, MoonDir.xyz, SunColor.r, absorbColor, scatterColor);
    v_absorbColor = absorbColor;
    v_scatterColor = scatterColor;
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
#include "lib/gbuffer_utils.glsl"
#include "lib/fog.glsl"
#include "lib/clouds.glsl"
#include "lib/volumetric_rays.glsl"
#include "lib/water_light.glsl"

layout(location = 0) flat in vec3 v_scatterColor;
layout(location = 1) flat in vec3 v_absorbColor;
layout(location = 2) in vec2 v_texcoord0;
layout(location = 3) in vec2 v_projPos;

out vec4 fragColor;

// Dari luar: semua sudah digambar pass akhir. Dari dalam: lembaran permukaan dengan jendela Snell.
void main() {
    fragColor = vec4(0.0);
    if (!isUnderwaterFog()) return;

    float depth = sampleDepth(s_SceneDepth, v_texcoord0);
    float wdepth = sampleDepth(s_WaterDepth, v_texcoord0);
    bool wdOk = waterDepthValid(wdepth, depth);
    if (!wdOk && wdepth > 0.01 && wdepth < 0.9999) return;   // permukaan di belakang geometri

    vec3 pos = projToWorld(vec3(v_projPos, wdOk ? wdepth : depth), u_invViewProj);
    float dist = length(pos);
    vec3 dir = pos / max(dist, EPS_4);
    initAtmosphere();

    vec3 n = octToNdirSnorm(texture(s_Normal, v_texcoord0).rg);
    float alpha = clamp01(waterSurfaceAlpha(n, dir, dist));

    // blend engine = premultiplied; shafts ditambahkan penuh (juga di dalam jendela)
    vec3 color = waterFogColor() * alpha
        + waterRays(vec3(0.0), dir, dist, gl_FragCoord.xy, vec4(0.0));
    color = preExposeLighting(color, texture(s_PreviousFrameAverageLuminance, vec2(0.5)).r);
    fragColor = vec4(san(color), alpha);
}
#endif
#endif //SHADER_STAGE__FRAGMENT
