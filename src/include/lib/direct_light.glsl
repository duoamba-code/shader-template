#ifndef DIRECT_LIGHT_INCLUDED
#define DIRECT_LIGHT_INCLUDED

#include "common.glsl"
#include "shadow.glsl"
#include "lighting.glsl"
#include "pbr.glsl"

// Geometric (flat face) normal rebuilt from the depth / world position derivatives.
// MUST be called from uniform control flow (derivatives). Falls back to the mapped normal where
// the derivative normal is unreliable (silhouettes, far away, foliage).
vec3 calcGeometricNormal(vec3 worldPos, vec3 normalMap, vec3 viewDir) {
    vec3 ng = cross(dFdx(worldPos), dFdy(worldPos));
    float len = length(ng);
    if (!(len > 1e-9)) return normalMap;
    ng /= len;
    if (dot(ng, viewDir) < 0.0) ng = -ng;
    // fix 166: muka sejajar sumbu dikunci, supaya bias bayangan tidak ikut goyang oleh jitter TAA / normal map
    vec3 an = abs(ng);
    float mx = max(max(an.x, an.y), an.z);
    if (mx > 0.96 && dot(ng, normalMap) > 0.2) return sign(ng) * step(vec3(mx), an);
    float valid = smoothstep(0.55, 0.8, dot(ng, normalMap));
    return normalize(mix(normalMap, ng, valid));
}

// Normal-map relief occlusion: bumps that face away from the light, on a face the light actually
// hits, block it. 1 = unblocked. This is what makes the height map read in direct light.
float calcReliefBlock(vec3 nMap, vec3 nGeo, vec3 lightDir) {
    float nlG = dot(nGeo, lightDir);
    float nlM = dot(nMap, lightDir);
    float r = clamp01(nlM / max(nlG, 0.15));
    return mix(1.0, smoothstep(0.0, 1.0, r), RELIEF_BLOCK_STRENGTH);
}

// Shadow term shared by diffuse and specular. `normal` should be the GEOMETRIC normal so that
// the normal map does not disturb the shadow map bias / offset.
float calcDirectionalShadow(vec3 worldPos, vec3 normal, vec3 lightDir, float skyLightmap, out float thinOut) {
    float shadowRange = ShadowFilterOffsetAndRangeFarAndMapSizeAndNormalOffsetStrength.y;
    float shadowDistFade = linearstep(
        shadowRange,
        max(0.0, shadowRange - min(shadowRange * 0.1, 8.0)),
        length(worldPos)
    );

    vec2 shadowTsm = calcShadowMap(worldPos, normal);
    // soft sky-light gate (was a steep 0.9..1.0 ramp on an 8-bit value, which shimmers)
    float skyGate = smoothstep(0.55, 0.95, skyLightmap);
    // bayangan mati: matahari hanya di tempat yang melihat langit (gua tidak ikut terang)
    float shadow = shadowsOff() ? skyGate : shadowTsm.r;
    shadow = mix(min(skyGate, shadow), shadow, shadowDistFade);

    // Faces turned away from the light: the shadow map is unreliable at grazing angles (bias
    // fights the surface and flickers), so the sky exposure is used as an extra CAP there.
    // FIX: it used to REPLACE the shadow map (mix(skyExposure, shadow, facing)), so any shadow
    // cast by a wall / roof / tree was overwritten and direct light leaked into shadowed areas.
    // The shadow map now stays authoritative and skyExposure can only darken it, never brighten.
    float skyExposure = smoothstep(0.30, 0.94, skyLightmap);
    float facing = smoothstep(0.0, 0.25, dot(normal, lightDir));
    shadow = mix(min(skyExposure, shadow), shadow, facing);
    // no sky exposure (Nether / End / deep caves far from the shadow map) -> no sun/moon light
    shadow *= smoothstep(0.02, 0.25, skyLightmap);
    // cahaya tembus: meredup halus menurut tebal penghalang, bukan 0 / 1 per texel shadow map
    thinOut = clamp01((pow(clamp01(shadowTsm.g), SSS_THICK_SOFT) - SSS_LEAK_CUT) / (1.0 - SSS_LEAK_CUT))
        * smoothstep(0.55, 0.95, skyLightmap);   // fix 165: hanya penghalang tipis, bukan tembok
    return shadow;
}

// Kirin's warm band where the light is neither fully lit nor fully in shadow (penumbra edges).
// Only while the sun is the light (the moon is cool, see calcPenumbraBand).
#define PENUMBRA_BAND_COLOR vec3(0.0)

vec3 calcPenumbraBand(float sunF, float shadow, vec3 absorbColor) {
    // FIX (hidden second ambient): the old term max(1 - shadow, sunF * (1 - sunF)) was non-zero on every
    // fully lit face with a mid Lambert value, which added a constant warm fill to all lit surfaces.
    // Now it only exists where the shadow is really partial (the penumbra edge).
    float band = 4.0 * shadow * (1.0 - shadow);
    // warm light only: the sun (white-yellow) and the dusk sun (orange) have red > blue, the moon does not
    float sunUp = smoothstep(0.05, 0.40, absorbColor.r - absorbColor.b);
    // FIX: no band where there is no direct light at all (faces turned away from the light),
    // otherwise it acts as a second, un-shadowed ambient term.
    float hasLight = smoothstep(0.0, 0.15, sunF);
    return PENUMBRA_BAND_COLOR * (band * sunUp * hasLight);
}

// Lambert diffuse (normal-mapped) + GGX specular, with normal-map self shadowing.
//   diffuseColor : albedo * (1 - metalness)
//   f0           : mix(0.04, albedo, metalness)
//   normal       : normal-mapped normal      nGeo : geometric normal (calcGeometricNormal)
//   viewDir      : normalize(-worldPos)  (positions are camera relative)
// shadowOut / lambertOut feed shadowLambertFactor() for the sky ambient inside shadow.
vec3 calcDirectionalLightPBR(
    vec3 diffuseColor,
    vec3 f0,
    float roughness,
    vec3 worldPos,
    vec3 normal,
    vec3 nGeo,
    vec3 viewDir,
    vec3 lightDir,
    vec3 absorbColor,
    float skyLightmap,
    float subsurface,
    out float shadowOut,
    out float lambertOut
) {
    // subsurface: daun selalu; sisi samping blok hanya saat matahari (bukan bulan) tinggi
    float noon = smoothstep(NOON_SUN_Y0, NOON_SUN_Y1, lightDir.y) * smoothstep(0.2, 1.0, luminance(absorbColor));
    float side = (1.0 - smoothstep(0.2, 0.6, abs(nGeo.y))) * (1.0 - subsurface);
    // fix 214: muka yang membelakangi matahari tidak diberi isian (di situ shadow map paling tidak bisa dipercaya)
    float noonSide = noon * side * smoothstep(-0.05, 0.05, dot(nGeo, lightDir));
    float sssAmount = max(subsurface, noonSide);

    // muka yang sejajar sinar: shadow map tidak stabil, jadi piksel SSS dibaca sedikit di luar muka dengan bias searah cahaya
    // fix 159: tanpa percabangan. Dulu offset 0.07 blok dan normal bayangan melompat di ambang 0.01 (pita / garis bertangga di tepi
    // daerah SSS); sekarang naik halus bersama sssAmount. Jumlah sampel shadow map tetap satu.
    float sssK = smoothstep(0.0, 0.25, subsurface);   // fix 192: offset hanya untuk daun / tanaman, bukan sisi blok (bocor di sudut)
    vec3 shadowPos = worldPos + nGeo * (SSS_SHADOW_OFFSET * sssK);
    vec3 shadowN = nGeo;
    float thin;
    float shadowMap = calcDirectionalShadow(shadowPos, shadowN, lightDir, skyLightmap, thin);
    // isian sisi blok saat siang ikut memakai ketebalan (thin) sebagian, jadi tepinya memudar mengikuti ketebalan, bukan tepi shadow map yang keras
    float sssSoft = max(subsurface, noonSide * SSS_FILL_THICK);
    float sssShadow = mix(shadowMap, max(shadowMap, thin), sssSoft);
    float shadow = mix(shadowMap, sssShadow, SSS_DIRECT_SOFT) * calcReliefBlock(normal, nGeo, lightDir);

    float nlG = clamp01(dot(nGeo, lightDir));
    float lambert = mix(nlG, diffuseDirect(normal, lightDir), NORMAL_DIRECT_MIX);
    lambert = min(lambert, nlG * NORMAL_DIRECT_BOOST + NORMAL_DIRECT_HEADROOM);

    vec3 diffuse = diffuseColor * lambert;
#if DIRECT_DIFFUSE_ORENNAYAR
    // fix 251: normal muka + kekasaran yang diratakan; per texel (normal map + roughness PBR) membuat dunia belang
    diffuse *= clamp(orenNayarFactor(nGeo, lightDir, viewDir, mix(0.7, roughness, 0.25), diffuseColor), vec3(0.8), vec3(1.2));
#endif
    // fix 234: batas kilau mengikuti kekasaran (logam tidak dibatasi): satu piksel normal map tidak lagi jadi titik putih
    float roughCap = smoothstep(0.45, 0.75, roughness) * (1.0 - smoothstep(0.1, 0.4, luminance(f0)));
    vec3 spec = hdrLimit(specularGGX(normal, viewDir, lightDir, pbrRoughness(roughness), f0), mix(DIRECT_SPEC_MAX, ROUGH_SPEC_MAX, roughCap))   // warna logam tidak berubah jadi putih
        * smoothstep(0.0, 0.25, nlG);

    // cahaya tembus
    float back = clamp01(dot(-viewDir, lightDir));
    back *= back;
    back *= back;
    float leaf = subsurface * (FOLIAGE_SSS_WRAP * (1.0 - 0.6 * lambert) + FOLIAGE_SSS_BACK * back);
    float fill = noonSide * NOON_SIDE_SSS * mix(0.6, 1.0, clamp01(dot(normal, nGeo)));
    vec3 sss = diffuseColor * ((leaf + fill) * sssShadow);

    shadowOut = shadowMap;
    lambertOut = max(lambert, sssAmount * 0.7 * sssShadow);   // ambient di dalam bayangan juga tidak jatuh gelap

    return absorbColor * ((diffuse + spec) * shadow + sss)
        + diffuseColor * calcPenumbraBand(lambert, shadow, absorbColor);
}

#endif
