#ifndef IBL_INCLUDED
#define IBL_INCLUDED

#include "common.glsl"

#define INDIRECT_SKY_POWER 1.0   // peredupan langit menurut roughness: 2.0 = cara lama (lebih redup)
#define IBL_SCALE 1.0    // Mirai uses 0.25. Here the reflection is F * the reflected colour (F from the BRDF LUT), so 1.0 is the physical value; 0.25 made the
                         // reflection of water / non metals (F 0.04 - 0.14) a few percent of the picture = invisible

SAMPLER2D(s_BrdfLUT);
SAMPLERCUBEARRAY(s_SpecularIBLRecords);

float calcIBLMipLevel(float a, float b, float convType) {
    float x = 1.0 - a;
    if (int(convType) != 1) x = pow(x, 4.0);
    return (1.0 - x * x) * (b - 1.0);
}

vec3 calcProbeLighting(
    vec4 iblParams,
    vec3 rv,
    float a,
    float convType,
    float lastSpecIdx
) {
    float iblMipLevel = calcIBLMipLevel(a, iblParams.g, convType);
    int curr = int(lastSpecIdx);
    int prev = (curr + 2) % 3;
    vec3 preFilteredCol = mix(
        textureLod(s_SpecularIBLRecords, vec4(rv, prev), iblMipLevel).rgb,
        textureLod(s_SpecularIBLRecords, vec4(rv, curr), iblMipLevel).rgb,
        iblParams.a
    );
    return preFilteredCol;
}

vec3 indirectSpecular(
    vec4 iblParams,
    vec4 ssr,
    vec3 f0,
    vec3 worldDir,
    vec3 normal,
    float convType,
    float lastSpecIdx,
    float roughness,
    float occluder,
    vec3 analyticSky,       // fix 102: sky computed from the pack's own atmosphere in the reflected direction
    bool useAnalyticSky     // true = use it instead of the engine's probe (the probe of this pack is ONE flat colour)
) {
    vec3 ilight = vec3(0.0);

    if (iblParams.r > 0.0 || useAnalyticSky) {
        vec3 reflectedDir = reflect(worldDir, normal);
        vec3 skyProbe = useAnalyticSky ? analyticSky : calcProbeLighting(
            iblParams,
            reflectedDir,
            roughness,
            convType,
            lastSpecIdx
        );

        // fix 219: hanya langit yang diredupkan oleh roughness; SSR sudah difilter menurut lobusnya sendiri
        ilight = skyProbe * occluder * clamp(1.0 - roughness * roughness, 0.0, 1.0);
    }
    ilight = mix(ilight, ssr.rgb, ssr.a);

    // split-sum GGX + kompensasi hamburan ganda (logam kasar tidak kehilangan energi)
    float cost = clamp(dot(-worldDir, normal), 0.0, 1.0);
    vec2 envDFG = texture(s_BrdfLUT, vec2(cost, 1.0 - roughness)).rg;
    float Ess = clamp(envDFG.r + envDFG.g, 0.05, 1.0);
    vec3 multi = vec3(1.0) + f0 * (1.0 / Ess - 1.0);
    return ilight * IBL_SCALE * (f0 * envDFG.r + envDFG.g) * multi;
}

#endif
