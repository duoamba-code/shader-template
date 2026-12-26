#ifndef SHADOW_INCLUDED
#define SHADOW_INCLUDED

uniform mat4 CascadesShadowInvProj[8];
uniform mat4 CascadesShadowProj[8];
uniform mat4 PlayerShadowProj;
uniform vec4 CascadesParameters[8];
uniform vec4 CascadesPerSet;
uniform vec4 DirectionalLightSourceShadowDirection;
uniform vec4 FirstPersonPlayerShadowsEnabledAndResolutionAndFilterWidthAndTextureDimensions;
uniform vec4 NdLFloor;
uniform vec4 DirectionalShadowModeAndCloudShadowToggleAndPointLightToggle;
// x = mode bayangan engine; 0 = dimatikan di setelan (peta bayangan tidak digambar ulang -> jangan dibaca)
bool shadowsOff() { return DirectionalShadowModeAndCloudShadowToggleAndPointLightToggle.x < 0.5; }
uniform vec4 ShadowFilterOffsetAndRangeFarAndMapSizeAndNormalOffsetStrength;
uniform vec4 SubsurfaceScatteringContributionAndDiffuseWrapValueAndFalloffScale;

SAMPLER2DARRAY(s_ShadowCascades);

const vec2 PCF_OFFSETS[4] = vec2[](
    vec2(-0.5, -0.5),
    vec2(0.5, -0.5),
    vec2(-0.5, 0.5),
    vec2(0.5, 0.5)
);

float bilinearPCF(vec4 samples, vec2 weights, float compValue) {
    vec4 comp = step(compValue, samples);
    return mix(mix(comp.w, comp.z, weights.x), mix(comp.x, comp.y, weights.x), weights.y);
}

float bilinearTsm(vec4 samples, vec2 weights, float compValue, float falloff) {
    vec4 comp = clamp(exp(-(compValue - samples) * falloff * 6.0), 0.0, 1.0);
    return mix(mix(comp.w, comp.z, weights.x), mix(comp.x, comp.y, weights.x), weights.y);
}

float calcFPShadow(vec3 worldPos, float nDotSd) {
    float slopeMask = clamp(nDotSd, max(NdLFloor.r, 1e-3), 1.0);
    float zbias = CascadesParameters[0].g
        + CascadesParameters[0].b * (sqrt(1.0 - (slopeMask * slopeMask)) / slopeMask);

    vec3 projPos = (PlayerShadowProj * vec4(worldPos, 1.0)).xyz;
    projPos.z = min(projPos.z, 1.0);

#if TRANSPILE_TARGET__GLSL
    vec2 uvShadow = projPos.xy * 0.5 + 0.5;
    float occluder = projPos.z * 0.5 + 0.5 - zbias;
#else
    vec2 uvShadow = vec2(projPos.x, -projPos.y) * 0.5 + 0.5;
    float occluder = projPos.z - zbias;
#endif

    float shadowScale =
        FirstPersonPlayerShadowsEnabledAndResolutionAndFilterWidthAndTextureDimensions.g;
    uvShadow *= shadowScale;

    bool isShadowFrustum = all(greaterThanEqual(uvShadow, vec2(0.0)))
        && all(lessThan(uvShadow, vec2(shadowScale)));
    if (!isShadowFrustum) return 1.0;

#if TRANSPILE_TARGET__GLSL
    uvShadow.y += 1.0 - shadowScale;
#endif

    float cascade = dot(CascadesPerSet, vec4(1.0)) + 1.0;
    float result = 0.0;

    float offsetScale =
        FirstPersonPlayerShadowsEnabledAndResolutionAndFilterWidthAndTextureDimensions.b
        * shadowScale;

    for (int i = 0; i < 4; i++) {
        vec2 uvOffset = uvShadow + PCF_OFFSETS[i] * offsetScale;
        vec4 shadowSamples = textureGather(s_ShadowCascades, vec3(uvOffset, cascade), 0);
        vec2 weights = fract(
            uvOffset * ShadowFilterOffsetAndRangeFarAndMapSizeAndNormalOffsetStrength.b + 0.5
        );
        result += bilinearPCF(shadowSamples, weights, occluder);
    }

    return result * 0.25;
}

#define SHADOW_MIN_FILTER_TEXELS 1.0   // lebar filter minimum (texel): menahan kedip tepi bayangan
#define SHADOW_CASCADE_MARGIN 0.99     // pindah cascade sebelum tap filter keluar tepi peta
#define SHADOW_BIAS_MAX_BLOCKS 0.06    // fix 192: batas bias kedalaman (blok). Lebih besar = cahaya bocor di sudut; terlalu kecil = shadow acne

// -- Penumbra: tajam di dekat benda, makin lembut saat benda peneduh makin jauh dari permukaan --
#define SHADOW_SOFTNESS 0.08           // lebar penumbra per blok jarak peneduh (0 = selalu tajam)
#define SHADOW_SEARCH_BLOCKS 0.5       // radius pencarian peneduh (blok) = batas lebar blur
#define SHADOW_MAX_BLUR_TEXELS 10.0    // batas radius blur (texel): naik = lebih lembut, tetapi lebih berbintik

// PCSS hemat: 3 gather mencari peneduh, 4 gather memfilter (hanya di piksel penumbra).
vec2 calcCascadeShadow(int cascadeIdx, vec3 worldPos, float nDotSd) {
    vec3 projPos = (CascadesShadowProj[cascadeIdx] * vec4(worldPos, 1.0)).xyz;

    float falloff = length(CascadesShadowInvProj[cascadeIdx][2].xyz);
    // falloff = blok per satuan z proyeksi; di GLSL kedalaman peta = z * 0.5 + 0.5, jadi 1 satuan = 2 * falloff blok
#if TRANSPILE_TARGET__GLSL
    float blocksPerDepth = max(2.0 * falloff, 1e-4);
#else
    float blocksPerDepth = max(falloff, 1e-4);
#endif

    float slopeMask = clamp(nDotSd, max(NdLFloor[cascadeIdx], 1e-3), 1.0);
    float zbias = CascadesParameters[cascadeIdx].g
        + CascadesParameters[cascadeIdx].b * (sqrt(1.0 - (slopeMask * slopeMask)) / slopeMask);
    zbias = min(zbias, SHADOW_BIAS_MAX_BLOCKS / blocksPerDepth);

#if TRANSPILE_TARGET__GLSL
    vec2 uvShadow = projPos.xy * 0.5 + 0.5;
    float occluder = projPos.z * 0.5 + 0.5 - zbias;
#else
    vec2 uvShadow = vec2(projPos.x, -projPos.y) * 0.5 + 0.5;
    float occluder = projPos.z - zbias;
#endif

    float shadowScale = CascadesParameters[cascadeIdx].r;
    uvShadow = uvShadow * shadowScale;

#if TRANSPILE_TARGET__GLSL
    uvShadow.y += 1.0 - shadowScale;
#endif

    float mapSize = max(ShadowFilterOffsetAndRangeFarAndMapSizeAndNormalOffsetStrength.b, 1.0);
    float minRadius =
        max(ShadowFilterOffsetAndRangeFarAndMapSizeAndNormalOffsetStrength.r * shadowScale,
        SHADOW_MIN_FILTER_TEXELS / mapSize);
    float maxRadius = max(SHADOW_MAX_BLUR_TEXELS / mapSize, minRadius);
    // blok -> uv peta cascade ini
    mat4 m = CascadesShadowProj[cascadeIdx];
    float uvPerBlock = 0.5 * shadowScale * length(vec3(m[0][0], m[1][0], m[2][0]));

    // putaran tetap per piksel layar (tanpa komponen waktu = tidak kedut saat diam)
    float ang = 6.2831853 * fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    vec2 dir = vec2(cos(ang), sin(ang));

    // bias tambahan untuk tap yang jauh dari pusat di permukaan miring (cegah acne saat blur lebar)
    float nd = max(slopeMask, 0.3);
    float slopePerUv = min(sqrt(1.0 - nd * nd) / nd, 3.0) / max(uvPerBlock * blocksPerDepth, 1e-6);

    // 1) cari peneduh: tengah (bayangan kontak tidak pernah terlewat) + dua sisi berlawanan
    float searchRadius = clamp(SHADOW_SEARCH_BLOCKS * uvPerBlock, minRadius, maxRadius);
    float blockerSum = 0.0;
    float blockerCount = 0.0;
    float searchTsm = 0.0;
    for (int i = 0; i < 3; i++) {
        float side = i == 0 ? 0.0 : (i == 1 ? 1.0 : -1.0);
        vec2 uvTap = uvShadow + dir * (side * searchRadius);
        vec4 d = textureGather(s_ShadowCascades, vec3(uvTap, cascadeIdx), 0);
        float ref = occluder - abs(side) * searchRadius * slopePerUv * 0.5;
        vec4 isBlocker = vec4(1.0) - step(ref, d);
        blockerSum += dot(d, isBlocker);
        blockerCount += dot(isBlocker, vec4(1.0));
        searchTsm += bilinearTsm(d, fract(uvTap * mapSize + 0.5), ref, falloff);
    }
    if (blockerCount < 0.5) return vec2(1.0);                        // terang penuh
    if (blockerCount > 11.5) return vec2(0.0, searchTsm / 3.0);      // bayangan penuh

    // 2) lebar penumbra dari jarak peneduh ke permukaan
    float dist = max(occluder - blockerSum / blockerCount, 0.0) * blocksPerDepth;
    float radius = clamp(dist * SHADOW_SOFTNESS * 0.5 * uvPerBlock, minRadius, maxRadius);
    float soft = smoothstep(minRadius, 2.0 * minRadius, radius);     // dekat kontak: pola kotak tanpa putaran
    vec2 axis = normalize(mix(vec2(1.0, 0.0), dir, soft));
    mat2 rot = mat2(axis.x, axis.y, -axis.y, axis.x);
    float ref = occluder - (radius - minRadius) * slopePerUv * 0.5;

    vec2 result = vec2(0.0);
    for (int i = 0; i < 4; i++) {
        vec2 uvOffset = uvShadow + rot * (PCF_OFFSETS[i] * (2.0 * radius - minRadius));
        vec4 shadowSamples = textureGather(s_ShadowCascades, vec3(uvOffset, cascadeIdx), 0);
        vec2 weights = fract(uvOffset * mapSize + 0.5);
        result.x += bilinearPCF(shadowSamples, weights, ref);
        result.y += bilinearTsm(shadowSamples, weights, ref, falloff);
    }

    return result * 0.25;
}

// The far cascades are drawn by the engine without the alpha cut-out of the near ones: kelp, leaves, plants cast whole
// solid quads there while the same plant close by casts its real shape. There is no way to read the alpha of the caster,
// so the shadow strength fades with distance instead: from SHADOW_FAR_START to SHADOW_FAR_END blocks it goes down to
// SHADOW_FAR_STRENGTH (1 = off). Distance based, not cascade based, so no seam appears where a cascade ends.
#define SHADOW_FAR_START 64.0
#define SHADOW_FAR_END 144.0
#define SHADOW_FAR_STRENGTH 0.45
float shadowFarStrength(vec3 worldPos) {
    return mix(1.0, SHADOW_FAR_STRENGTH, smoothstep(SHADOW_FAR_START, SHADOW_FAR_END, length(worldPos)));
}

vec2 calcTShadow(vec3 worldPos, float nDotSd) {
    vec2 result = vec2(1.0);
    int setBase = 0;
    int numSets = int(dot(clamp(CascadesPerSet, 0.0, 1.0), vec4(1.0)));

    for (int s = 0; s < numSets; s++) {
        int setEnd = min(setBase + int(CascadesPerSet[s]), 8);

        for (int c = setBase; c < setEnd; c++) {
            vec3 projPos = (CascadesShadowProj[c] * vec4(worldPos, 1.0)).xyz;
            if (all(lessThanEqual(abs(projPos), vec3(SHADOW_CASCADE_MARGIN, SHADOW_CASCADE_MARGIN, 1.0)))) {
                vec2 shadow = calcCascadeShadow(c, worldPos, nDotSd);
                result = min(result, shadow);
                break;
            }
        }
        setBase = setEnd;
    }
    return mix(vec2(1.0), result, shadowFarStrength(worldPos));
}

// fix 214: geser normal dari engine bisa terlalu jauh (titik baca keluar dari bawah atap = cahaya bocor di sudut blok)
#define SHADOW_NORMAL_OFFSET_MAX 0.04   // blok. Ada bintik / garis bayangan (acne): naikkan ke 0.07
vec2 calcShadowMap(vec3 worldPos, vec3 normal) {
    if (shadowsOff()) return vec2(1.0);
    float nDotSd = clamp(dot(DirectionalLightSourceShadowDirection.xyz, normal), 0.0, 1.0);
    float offsetStrength =
        min(ShadowFilterOffsetAndRangeFarAndMapSizeAndNormalOffsetStrength.a * (1.0 - nDotSd), SHADOW_NORMAL_OFFSET_MAX);
    vec3 biasedWPos = worldPos + normal * offsetStrength;

    vec2 shadowMap = calcTShadow(biasedWPos, nDotSd);
    float fpShadow = calcFPShadow(worldPos, nDotSd);
    // bayangan player memotong cahaya langsung (r) DAN cahaya tembus daun / rumput (g)
    shadowMap = min(shadowMap, vec2(fpShadow));
    return shadowMap;
}

#endif
