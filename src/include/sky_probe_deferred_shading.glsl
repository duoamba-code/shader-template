#include "lib/bgfx_uniforms.glsl"

// Sky probe (the cubemap every surface reflects through DeferredIndirectSpecular: sky probe + SSR, like Mirai).
// It used to be ONE flat colour ("flat color in the template"): every reflection, the water surface above all (Fresnel 1 at the horizon),
// reflected a pale grey instead of the sky, which is why the water looked milky and showed no sunset, no horizon, no sky gradient at all.
// Now every texel of every face is the real sky of this pack (lib/atmosphere.glsl, the same function that draws the sky on screen), in the
// direction of the texel. Like Mirai: sky only (no terrain), the lower half is the horizon colour, the faces fade out towards the ground.
// Not in the probe on purpose: the sun disc (the specular glint already is the sun) and the clouds (DeferredWater adds the cloud layer on top
// of the sky reflection, so a cloud here would show twice).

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
uniform vec4 SunDir;
uniform vec4 SunColor;
uniform vec4 CurrentFace;
uniform vec4 SkyProbeUVFadeParameters;

SAMPLER2D(s_SceneDepth);

#include "lib/common.glsl"
#include "lib/atmosphere.glsl"
#include "lib/space_transf.glsl"

layout(location = 0) in vec2 v_texcoord0;
layout(location = 1) in vec2 v_projPos;

out vec4 fragColor;

#define PROBE_SKY_MAX HDR_REFL_MAX   // same ceiling as the sky seen in a reflection (fewer fireflies)

void main() {
    float depth = sampleDepth(s_SceneDepth, v_texcoord0);
    vec3 projPos = vec3(v_projPos, depth);
    vec3 worldPos = projToWorld(projPos, u_invViewProj);
    vec3 dir = normalize(worldPos);

    // below the horizon there is no sky: the horizon colour (the probe is also read by surfaces that face down)
    dir.y = max(dir.y, 0.0);
    dir = normalize(dir + vec3(0.0, 1e-4, 0.0));

    // the sky is always the air sky (never the under water look), rain makes it grey: same setup as initAtmosphere() of the final pass
    setupAtmosphere(SunDir.xyz, 1.0 - clamp01(SunColor.r), 0.0);
    vec3 outColor = hdrLimit(max(san(calcSkyColor(dir)), vec3(0.0)), PROBE_SKY_MAX);

    // Mirai: the side faces fade towards the ground, the bottom face is scaled by the last parameter
    if (int(CurrentFace.x) == 3) {
        outColor *= SkyProbeUVFadeParameters.z;
    } else if (int(CurrentFace.x) != 2) {
        float fadeRange = (SkyProbeUVFadeParameters.x - SkyProbeUVFadeParameters.y) + EPS_5;
        float fade = (clamp(projPos.y * 0.5 + 0.5, SkyProbeUVFadeParameters.y, SkyProbeUVFadeParameters.x)
            - SkyProbeUVFadeParameters.y) / fadeRange;
        outColor *= max(fade, SkyProbeUVFadeParameters.z);
    }

    fragColor = vec4(outColor, 1.0);
}
#endif
#endif //SHADER_STAGE__FRAGMENT
