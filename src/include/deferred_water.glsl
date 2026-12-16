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
uniform vec4 SunDir;
uniform vec4 SunColor;

SAMPLER2D(s_SceneDepth);
SAMPLER2D(s_PreviousFrameAverageLuminance);

#include "lib/common.glsl"
#include "lib/space_transf.glsl"
#include "lib/fog.glsl"

// Flat water tint. Replace with your own water shading.
#define WATER_TINT vec3(0.02, 0.07, 0.14)
#define WATER_ALPHA 0.5

layout(location = 0) flat in vec3 v_scatterColor;
layout(location = 1) flat in vec3 v_absorbColor;
layout(location = 2) in vec2 v_texcoord0;
layout(location = 3) in vec2 v_projPos;

out vec4 fragColor;

void main() {
    float depth = sampleDepth(s_SceneDepth, v_texcoord0);
    vec3 worldPos = projToWorld(vec3(v_projPos, depth), u_invViewProj);

    vec3 outColor = WATER_TINT * luminance(v_absorbColor * 0.2 + v_scatterColor);
    outColor = applyAerialFog(outColor, worldPos);

    outColor = preExposeLighting(outColor,
        texture(s_PreviousFrameAverageLuminance, vec2(0.5)).r);

    fragColor = vec4(outColor, WATER_ALPHA);
}
#endif
#endif //SHADER_STAGE__FRAGMENT
