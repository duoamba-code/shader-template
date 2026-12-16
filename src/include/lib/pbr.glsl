#ifndef PBR_INCLUDED
#define PBR_INCLUDED

#include "common.glsl"

// Metallic/roughness PBR helpers (Cook-Torrance GGX).
// Light colors in this template are "irradiance / PI" (Lambert is albedo * light * NdL, no 1/PI),
// so the specular lobe is multiplied by PI to stay energy consistent with the diffuse term.

float pbrRoughness(float roughness) {
    return clamp(roughness, MIN_ROUGHNESS, 1.0);
}

vec3 fresnelSchlick(float vDotH, vec3 f0) {
    float f = pow(1.0 - clamp(vDotH, 0.0, 1.0), 5.0);
    return f0 + (1.0 - f0) * f;
}

// GGX / Trowbridge-Reitz normal distribution. a = roughness^2
float distributionGGX(float nDotH, float a) {
    float a2 = a * a;
    float d = nDotH * nDotH * (a2 - 1.0) + 1.0;
    return a2 / (PI * d * d + EPS_6);
}

// Height-correlated Smith-GGX visibility, already divided by (4 * NdL * NdV).
float visibilitySmithGGX(float nDotL, float nDotV, float a) {
    float a2 = a * a;
    float gv = nDotL * sqrt(nDotV * nDotV * (1.0 - a2) + a2);
    float gl = nDotV * sqrt(nDotL * nDotL * (1.0 - a2) + a2);
    return 0.5 / (gv + gl + EPS_5);
}

// Direct specular of one directional light. Returns radiance per unit light color
// (already multiplied by NdL). Multiply by the light color outside.
vec3 specularGGX(vec3 n, vec3 v, vec3 l, float roughness, vec3 f0) {
    float nDotL = clamp(dot(n, l), 0.0, 1.0);
    float nDotV = max(dot(n, v), 1e-3);
    vec3 hv = v + l;
    vec3 h = hv / max(length(hv), 1e-4);   // v == -l would give 0/0
    float nDotH = clamp(dot(n, h), 0.0, 1.0);
    float vDotH = clamp(dot(v, h), 0.0, 1.0);

    float a = roughness * roughness;
    float D = distributionGGX(nDotH, a);
    float Vis = visibilitySmithGGX(nDotL, nDotV, a);
    vec3 F = fresnelSchlick(vDotH, f0);

    return min(D * Vis * F * nDotL * PI, vec3(SPECULAR_MAX)) * SPECULAR_INTENSITY;
}

// Analytic split-sum environment BRDF (Karis, mobile approximation). Replaces the BrdfLUT
// texture lookup, so no extra binding is needed. Returns the scale/bias applied to f0.
vec3 envBRDFApprox(vec3 f0, float roughness, float nDotV) {
    const vec4 c0 = vec4(-1.0, -0.0275, -0.572, 0.022);
    const vec4 c1 = vec4(1.0, 0.0425, 1.04, -0.04);
    vec4 r = roughness * c0 + c1;
    float a004 = min(r.x * r.x, exp2(-9.28 * nDotV)) * r.x + r.y;
    vec2 ab = vec2(-1.04, 1.04) * a004 + r.zw;
    return f0 * ab.x + ab.y;
}

// Lagarde specular occlusion: darkens reflections in creases / caves.
float specularOcclusion(float nDotV, float ao, float roughness) {
    return clamp(pow(nDotV + ao, exp2(-16.0 * roughness - 1.0)) - 1.0 + ao, 0.0, 1.0);
}

// Ambient (indirect) specular from a flat sky color + block light.
// skyColor: hemisphere sky radiance (0 in Nether / End). blockLight: already clamped block color.
vec3 calcAmbientSpecular(
    vec3 f0,
    float roughness,
    vec3 n,
    vec3 v,
    vec3 skyColor,
    vec3 blockLight,
    float skyLightmap,
    float ao
) {
    float nDotV = max(dot(n, v), 1e-3);
    vec3 r = reflect(-v, n);

    // cheap sky "probe": horizon-to-zenith gradient, darker below the horizon
    float up = smoothstep(-0.25, 0.35, r.y);
    vec3 sky = skyColor * mix(0.35, 1.0, up) * skyLightmap * skyLightmap;

    // rough surfaces reflect a blurred, flatter environment
    vec3 env = sky + blockLight * 0.35;

    vec3 brdf = envBRDFApprox(f0, roughness, nDotV);
    float occ = specularOcclusion(nDotV, vanillaAOTerm(ao), roughness);

    // fade very rough surfaces out so they do not shimmer
    float fade = 1.0 - smoothstep(0.6, 1.0, roughness);
    return env * brdf * occ * fade * SPECULAR_INTENSITY;
}

#endif
