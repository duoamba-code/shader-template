#include "lib/bgfx_uniforms.glsl"

///////////////////////////////////////////////////////////
// VERTEX SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__VERTEX
#if FALLBACK_PASS
void main() {
    gl_Position = vec4(0.0);
}
#elif CAUSTICS_MULTIPLIER_PASS
in vec3 a_position;
void main() {
    gl_Position = vec4(a_position.xy * 2.0 - 1.0, a_position.z, 1.0);
}
#else
uniform vec4 SunDir;
uniform vec4 MoonDir;
uniform vec4 SunColor;

#include "lib/lighting.glsl"

in vec3 a_position;
in vec2 a_texcoord0;

layout(location = 0) out vec2 v_texcoord0;
#if DISCRETE_INDIRECT_COMBINED_LIGHTING_PASS || DIRECTIONAL_LIGHTING_PASS
layout(location = 1) flat out vec3 v_scatterColor;
#endif
#if DIRECTIONAL_LIGHTING_PASS
layout(location = 2) flat out vec3 v_absorbColor;
#endif
#if DIRECTIONAL_LIGHTING_PASS || SURFACE_RADIANCE_UPSCALE_PASS || DISCRETE_INDIRECT_COMBINED_LIGHTING_PASS
layout(location = 3) out vec2 v_projPos;
#endif

void main() {
    v_texcoord0 = a_texcoord0;
#if DIRECTIONAL_LIGHTING_PASS || DISCRETE_INDIRECT_COMBINED_LIGHTING_PASS
    vec3 absorbColor, scatterColor;
    calcBaseLighting(SunDir.xyz, MoonDir.xyz, SunColor.r, absorbColor, scatterColor);
#endif
#if DIRECTIONAL_LIGHTING_PASS
    v_absorbColor = absorbColor;
#endif
#if DIRECTIONAL_LIGHTING_PASS || SURFACE_RADIANCE_UPSCALE_PASS || DISCRETE_INDIRECT_COMBINED_LIGHTING_PASS
    v_projPos = a_position.xy * 2.0 - 1.0;
#endif
#if DISCRETE_INDIRECT_COMBINED_LIGHTING_PASS || DIRECTIONAL_LIGHTING_PASS
    v_scatterColor = scatterColor;
#endif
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
#endif //FALLBACK_PASS

#if CAUSTICS_MULTIPLIER_PASS
out vec4 fragData0;
void main() {
    // The engine only runs this pass over the pixels inside a water body (the buffer is cleared to 1 elsewhere), so
    // R = 0 here is the water body mask. The lighting prepass forwards it to SpecularLighting.r, the final pass reads it.
    fragData0 = vec4(0.0, 1.0, 1.0, 1.0);
}
#endif //CAUSTICS_MULTIPLIER_PASS

// Direct light (sun / moon + shadow map) and emissive.
#if DIRECTIONAL_LIGHTING_PASS
uniform vec4 DirectionalLightSourceWorldSpaceDirection;
uniform vec4 FogSkyBlend;
uniform vec4 AmbientLightParams;

SAMPLER2D(s_ColorMetalnessSubsurface);
SAMPLER2D(s_Normal);
SAMPLER2D(s_SceneDepth);
SAMPLER2D(s_CausticsMultiplier);
USAMPLER2D(s_EmissiveAmbientLinearRoughness);

#include "lib/materials.glsl"
#include "lib/space_transf.glsl"
#include "lib/direct_light.glsl"
#include "lib/ambient.glsl"

layout(location = 1) flat in vec3 v_scatterColor;
layout(location = 2) flat in vec3 v_absorbColor;
layout(location = 3) in vec2 v_projPos;
layout(location = 0) in vec2 v_texcoord0;

layout(location = 0) out vec4 fragData0;
layout(location = 1) out vec4 fragData1;

void main() {
    float depth = sampleDepth(s_SceneDepth, v_texcoord0);
    vec3 worldPos = projToWorld(vec3(v_projPos, depth), u_invViewProj);

    uvec4 data16 = texelFetch(s_EmissiveAmbientLinearRoughness,
        ivec2(gl_FragCoord.xy), 0) & 0xFFFFu;
    float emissive = float(data16.r & 0xFFu) / 255.0;
    float skyLightmap = float(data16.a & 0xFFu) / 255.0;

    vec4 data = texture(s_ColorMetalnessSubsurface, v_texcoord0);
    vec3 albedo = toLinear(data.rgb);
    float metalness = unpackMetalness(data.a);

    vec3 normal = octToNdirSnorm(texture(s_Normal, v_texcoord0).rg);

    // derivatives: computed before any branch
    vec3 viewDir = normalize(-worldPos);
    vec3 nGeo = calcGeometricNormal(worldPos, normal, viewDir);

    vec3 alwaysLit = albedo * emissive * EMISSIVE_MATERIAL_INTENSITY;

    fragData0 = vec4(0.0);
    // water body mask (0 = inside water, 1 = not), the same trick Mirai uses; read by the final pass as s_SpecularLighting.r
    fragData1 = vec4(texture(s_CausticsMultiplier, v_texcoord0).r, 0.0, 0.0, 1.0);

    if (depth < 1.0) {
        fragData0 = vec4(alwaysLit, 1.0);

        if (isOverworld(FogSkyBlend.g)) {
            float roughness = float(data16.r >> 8) / 255.0;
            vec3 f0 = mix(DEFAULT_F0, albedo, metalness);
            vec3 diffuseColor = albedo * (1.0 - metalness);
            vec3 lightDir = DirectionalLightSourceWorldSpaceDirection.xyz;

            float shadow, lambert;
            fragData0.rgb += calcDirectionalLightPBR(
                diffuseColor,
                f0,
                roughness,
                worldPos,
                normal,
                nGeo,
                viewDir,
                lightDir,
                v_absorbColor,
                skyLightmap,
                shadow,
                lambert
            );

            // shadow x Lambert on the sky ambient: the ambient pass adds the full sky ambient,
            // this removes the part that a surface turned away from the light does not get.
            // Never larger than the sky ambient itself, so the total cannot go negative.
            fragData0.rgb += diffuseColor
                * calcSkyAmbientOverworld(v_scatterColor, skyLightmap, normal)
                * (shadowLambertFactor(shadow, lambert, skyLightmap) - 1.0)
                * AMBIENT_LIGHT_MULTIPLIER;
        }
    }
}
#endif //DIRECTIONAL_LIGHTING_PASS

// Sky ambient + block light.
#if DISCRETE_INDIRECT_COMBINED_LIGHTING_PASS
uniform vec4 AmbientLightParams;
uniform vec4 FogSkyBlend;

SAMPLER2D(s_ColorMetalnessSubsurface);
SAMPLER2D(s_Normal);
SAMPLER2D(s_SceneDepth);
USAMPLER2D(s_EmissiveAmbientLinearRoughness);

#include "lib/materials.glsl"
#include "lib/space_transf.glsl"
#include "lib/ambient.glsl"
#include "lib/pbr.glsl"

layout(location = 1) flat in vec3 v_scatterColor;
layout(location = 3) in vec2 v_projPos;
layout(location = 0) in vec2 v_texcoord0;

layout(location = 0) out vec4 fragData0;
layout(location = 1) out vec4 fragData1;
layout(location = 2) out vec4 fragData2;

void main() {
    uvec4 data16 = texelFetch(s_EmissiveAmbientLinearRoughness,
        ivec2(gl_FragCoord.xy), 0) & 0xFFFFu;
    float skyLightmap = float(data16.a & 0xFFu) / 255.0;
    float vanillaAO = float(data16.a >> 8) / 255.0;
    vec4 rawBLightCol = vec4(data16.g >> 8, data16.g & 0xFFu,
        data16.b >> 8, data16.b & 0xFFu) / 255.0;

    vec3 blockAmbient = adaptBlockLight(
        rawBLightCol.rgb * rawBLightCol.a * BLOCK_AMBIENT_MULTIPLIER,
        v_scatterColor, skyLightmap);   // adaptive: lifts weak block light only where it is dark

    vec4 data = texture(s_ColorMetalnessSubsurface, v_texcoord0);
    float metalness = unpackMetalness(data.a);
    vec4 albedo = vec4(toLinear(data.rgb) * (1.0 - metalness), vanillaAO);

    vec3 normal = octToNdirSnorm(texture(s_Normal, v_texcoord0).rg);
    vec3 ambientLight = vec3(0.0);

    if (isOverworld(FogSkyBlend.g)) {
        ambientLight = calcAmbientLightOverworld(albedo, blockAmbient, v_scatterColor,
            skyLightmap, normal);
    } else if (isNetherworld(FogSkyBlend.g)) {
        ambientLight = calcAmbientLightNether(albedo, blockAmbient);
    } else if (isEndworld(FogSkyBlend.g)) {
        ambientLight = calcAmbientLightEnd(albedo, blockAmbient);
    }

    // ambient (indirect) specular
    float depth = sampleDepth(s_SceneDepth, v_texcoord0);
    if (depth < 1.0) {
        vec3 worldPos = projToWorld(vec3(v_projPos, depth), u_invViewProj);
        vec3 viewDir = normalize(-worldPos);
        float roughness = pbrRoughness(float(data16.r >> 8) / 255.0);
        vec3 f0 = mix(DEFAULT_F0, toLinear(data.rgb), metalness);

        vec3 skyColor = vec3(0.0);
        float skyForSpec = 0.0;
        if (isOverworld(FogSkyBlend.g)) {
            skyColor = v_scatterColor;
            skyForSpec = skyLightmap;
        }
        ambientLight += calcAmbientSpecular(
            f0, roughness, normal, viewDir,
            skyColor, clamp(blockAmbient, 0.0, 1.0), skyForSpec, vanillaAO
        );
    }

#if DEBUG_DIMENSION_TINT
    if (isNetherworld(FogSkyBlend.g)) ambientLight += vec3(0.4, 0.0, 0.0);
    else if (isEndworld(FogSkyBlend.g)) ambientLight += vec3(0.4, 0.0, 0.4);
#endif

    fragData0 = vec4(0.0);
    fragData1 = vec4(ambientLight, 1.0);
    fragData2 = vec4(0.0);
}
#endif //DISCRETE_INDIRECT_COMBINED_LIGHTING_PASS

// Final scene color: lit surfaces + sky, with distance fog.
#if SURFACE_RADIANCE_UPSCALE_PASS
uniform vec4 FogColor;
uniform vec4 FogAndDistanceControl;
uniform vec4 RenderChunkFogAlpha;
uniform vec4 SunDir;
uniform vec4 MoonDir;
uniform vec4 SunColor;
uniform vec4 DirectionalLightSourceWorldSpaceDirection;
uniform vec4 SubPixelOffset;

SAMPLER2D(s_SceneDepth);
SAMPLER2D(s_DiffuseLighting);
SAMPLER2D(s_SpecularLighting);
SAMPLER2D(s_PreviousFrameAverageLuminance);
SAMPLER2D(s_ColorMetalnessSubsurface);
SAMPLER2D(s_Normal);
USAMPLER2D(s_EmissiveAmbientLinearRoughness);
uniform vec4 FogSkyBlend;

#include "lib/common.glsl"
#include "lib/space_transf.glsl"
#include "lib/lighting.glsl"
#include "lib/fog.glsl"
#include "lib/materials.glsl"
#include "lib/ssr.glsl"
#include "lib/volumetric_rays.glsl"
#include "lib/clouds.glsl"
#include "lib/water_common.glsl"
#include "lib/water_waves.glsl"

#define WATERMASK_ENABLED 1   // 1 = water body mask from the caustics pass (SpecularLighting.r < 1), 0 = fallback: below sea level + open sky
#define UW_OUTSIDE_FOG 1
#define REFRACT_STRENGTH 1.1       // kekuatan bengkok gelombang (1 = fisik)
#define REFRACT_MIN_THICK 0.8      // blok: air dangkal tetap terlihat bergoyang
#define REFRACT_DEBUG 0            // 1 = area yang dibiaskan diwarnai merah
#define REFRACT_MAX_THICK 6.0      // blok
#define REFRACT_TIME 0.45          // kecepatan gelombang untuk refraksi (1 = sama dengan permukaan); kecil = bergoyang pelan
#define REFRACT_SOFT 0.6           // 0 = semua lapisan gelombang, 1 = hanya gelombang besar (lebih halus)
#define WATER_MIN_DEPTH 1.0        // blok: kedalaman minimum di dalam badan air (air dangkal sky light-nya hampir tidak turun)
#define WATER_FOG_MIN_DEPTH 2.5    // blok: kedalaman minimum KHUSUS fog air (air dangkal tetap berkabut, tidak hanya di bagian dalam)
#define WATER_FOG_SMOOTH_PX 4.0    // piksel: jarak tap untuk meratakan kedalaman (sky light hanya 15 level -> tanpa ini fog berbercak / berundak)
#define WATER_FOG_DENSITY 1.0      // pengali panjang jalur fog air (>1 = lebih pekat)

bool waterBodyAt(vec2 uv) {
#if WATERMASK_ENABLED
    return texture(s_SpecularLighting, uv).r < 1.0;
#else
    return float(texelFetch(s_EmissiveAmbientLinearRoughness, ivec2(
        uv * vec2(textureSize(s_EmissiveAmbientLinearRoughness, 0))), 0).a & 0xFFu) / 255.0 > 0.55;
#endif
}

// Blocks of water above a pixel, from its sky light (water takes about one light level per block).
// Works at any world height, no sea level needed.
float waterDepthAt(vec2 uv) {
    ivec2 p = ivec2(uv * vec2(textureSize(s_EmissiveAmbientLinearRoughness, 0)));
    float sky = float(texelFetch(s_EmissiveAmbientLinearRoughness, p, 0).a & 0xFFu) / 255.0;
    return (1.0 - sky) * WATER_SKY_BLOCKS;
}

// Water depth used to decide whether a pixel is a water bed: only pixels inside the water body mask count, and shallow
// water (where the sky light barely drops) still gets at least WATER_MIN_DEPTH, so ponds / shores are detected too.
float waterBedDepthAt(vec2 uv) {
    return waterBodyAt(uv) ? max(waterDepthAt(uv), WATER_MIN_DEPTH) : 0.0;
}

// Kedalaman air untuk fog, versi halus. Sky light cuma 15 level, jadi waterDepthAt() berundak per blok dan kedalaman
// air dangkal sama (WATER_MIN_DEPTH) -> fog hanya terlihat di bercak kecil yang lebih dalam. Di sini kedalaman dirata-rata
// dari beberapa tap, hanya dari piksel yang benar-benar badan air (tap di darat / tepi tidak merusak nilainya),
// lalu diberi lantai WATER_FOG_MIN_DEPTH supaya seluruh permukaan air terdeteksi berkabut, bukan hanya yang dalam.
float waterFogDepthAt(vec2 uv) {
    vec2 sz = vec2(textureSize(s_EmissiveAmbientLinearRoughness, 0));
    vec2 px = WATER_FOG_SMOOTH_PX / sz;
    vec2 offs[5] = vec2[5](vec2(0.0), vec2(px.x, 0.0), vec2(-px.x, 0.0), vec2(0.0, px.y), vec2(0.0, -px.y));
    float sum = 0.0;
    float wsum = 0.0;
    for (int i = 0; i < 5; i++) {
        vec2 tuv = clamp(uv + offs[i], vec2(0.002), vec2(0.998));
        float w = waterBodyAt(tuv) ? ((i == 0) ? 2.0 : 1.0) : 0.0;
        sum += waterDepthAt(tuv) * w;
        wsum += w;
    }
    float d = wsum > 0.0 ? sum / wsum : 0.0;
    return waterBodyAt(uv) ? max(d, WATER_FOG_MIN_DEPTH) : 0.0;
}

vec2 projFromUv(vec2 uv) {
    vec2 n = uv * 2.0 - 1.0;
#if !TRANSPILE_TARGET__GLSL
    n.y = -n.y;
#endif
    return n;
}

layout(location = 3) in vec2 v_projPos;
layout(location = 0) in vec2 v_texcoord0;

out vec4 fragData0;

// ---- caustics seen from under water (terrain / entities lit by the sun through the surface) ----
#define UW_CAUSTICS 1
#define UW_CAUSTIC_STRENGTH 1.0

// caustic relief: all offsets are in BLOCKS, so the effect scales with perspective and never leaves the pattern size
#define CAUSTIC_RELIEF 0.22          // light / shadow side of the caustic lines (0 = off)
#define CAUSTIC_RELIEF_OFFSET 0.14   // blocks
#define CAUSTIC_BEND 0.05            // blocks: the bed texture is bent by the caustic slope (0 = off)

// water body seen from above: darker looking straight down, clear towards grazing angles
#define WATER_CENTER_TINT vec3(0.42, 0.62, 0.72)   // vec3(1) = off
#define WATER_CENTER_POWER 2.5

// Snell window: what lies above the surface, seen along the refracted ray
#define SNELL_HDR_MAX 24.0

// Final scene colour: lit surfaces with aerial fog, atmosphere sky + Mie sun/moon, volumetric light shafts.
void main() {
    vec2 uv = v_texcoord0;
    float depth = sampleDepth(s_SceneDepth, uv);
    vec3 worldPos = projToWorld(vec3(v_projPos, depth), u_invViewProj);

    // dasar air dilihat dari luar: panjang jalur di dalam air = kedalaman / kemiringan pandangan
    float bedDist = length(worldPos);
    float bedDown = -worldPos.y / max(bedDist, EPS_4);
    float bedDepth = isUnderwaterFog() ? waterDepthAt(uv) : waterBedDepthAt(uv);
    bool seeThrough = !isUnderwaterFog() && depth < 1.0 && bedDown > 0.0 && bedDepth > 0.05;
    float waterPath = 0.0;
    if (seeThrough) {
        // refraksi: geser sampel dasar air mengikuti normal gelombang yang sama dengan permukaan (versi halus + pelan)
        vec3 vd = worldPos / max(bedDist, EPS_4);
        float thick = min(bedDepth / max(bedDown, 0.08), bedDist);
        vec3 surf = vd * (bedDist - thick);
        vec3 wn = waveNormalSoft(surf.xz + WAVE_WORLD_SIGN * WorldOrigin.xz, waterTime() * REFRACT_TIME, REFRACT_SOFT);
        wn = normalize(mix(wn, vec3(0.0, 1.0, 0.0), smoothstep(WAVE_FADE_START, WAVE_FADE_END, length(surf))));
        vec3 bend = refract(vd, wn, 1.0 / WATER_IOR) - refract(vd, vec3(0.0, 1.0, 0.0), 1.0 / WATER_IOR);
        float tk = clamp(thick, REFRACT_MIN_THICK, REFRACT_MAX_THICK);
        bool found = false;
        // kalau titik bias jatuh di luar air (tepi kolam / pemain / daratan) coba offset yang lebih kecil, bukan langsung batal:
        // pergeseran mengecil halus ke tepi air, tidak ada potongan keras
        for (int i = 0; i < 3; i++) {
            if (found) break;
            float sc = (i == 0) ? 1.0 : ((i == 1) ? 0.5 : 0.25);
            vec4 c = u_viewProj * vec4(worldPos + bend * tk * REFRACT_STRENGTH * sc, 1.0);
            vec2 ruv = ssrNdcToUv(c.xy / c.w);
            if (c.w > 0.05 && all(greaterThan(ruv, vec2(0.002))) && all(lessThan(ruv, vec2(0.998)))) {
                float rDepth = sampleDepth(s_SceneDepth, ruv);
                vec3 rPos = projToWorld(vec3(projFromUv(ruv), rDepth), u_invViewProj);
                float rBed = waterBedDepthAt(ruv);
                // hanya terima piksel yang juga dasar air (bukan pemain / daratan / langit) dan tidak jauh beda jaraknya
                if (rDepth < 1.0 && rBed > 0.05 && abs(length(rPos) - bedDist) < 3.0 + 0.1 * bedDist) {
                    uv = ruv;
                    depth = rDepth;
                    worldPos = rPos;
                    bedDepth = rBed;
                    bedDist = length(rPos);
                    bedDown = -rPos.y / max(bedDist, EPS_4);
                    found = true;
                }
            }
        }
        // fog: pakai kedalaman halus + lantai sendiri (bukan bedDepth mentah yang berundak dan dangkal)
        float fogDepth = max(bedDepth, waterFogDepthAt(uv));
        waterPath = min(fogDepth * WATER_FOG_DENSITY / max(bedDown, 0.08), bedDist);
    }
    float dist = length(worldPos);
    vec3 viewDir = worldPos / max(dist, EPS_4);
    vec3 ngRaw = cross(dFdx(worldPos), dFdy(worldPos));   // derivatives: uniform control flow

    // depth of this pixel below the water level (used for the light that reaches it)
    float uwD = isUnderwaterFog() ? waterDepthAt(uv) : waterBedDepthAt(uv);
    // caustic coordinates only: projected to a fixed plane (just shifts the pattern, needs no real water level)
    float cauPlane = WATER_SURFACE_Y - (worldPos.y + WAVE_WORLD_SIGN * WorldOrigin.y);

#if UW_CAUSTICS
    // caustic coordinates + pixel footprint, in uniform control flow (derivatives)
    vec3 uwLight = DirectionalLightSourceWorldSpaceDirection.xyz;
    float uwLightLen = length(uwLight);
    vec3 uwRs = sunRayInWater(uwLight / max(uwLightLen, 1e-4));
    vec2 uwCu = worldPos.xz + WAVE_WORLD_SIGN * WorldOrigin.xz - uwRs.xz / (-uwRs.y) * cauPlane;
    float uwFw = min(max(length(dFdx(uwCu)), length(dFdy(uwCu))), 2.0);
#endif

    initAtmosphere();

    // under water: does this pixel look THROUGH the surface?
    float surfH = WATER_SURFACE_Y - WAVE_WORLD_SIGN * WorldOrigin.y;   // surface height above the camera
    if (surfH < 0.05 || surfH > 40.0) surfH = 3.0;                     // water that is not at sea level: guess
    float tSurf = surfH / max(viewDir.y, 1e-3);
    bool window = isUnderwaterFog() && viewDir.y > 0.03
        && (depth >= 1.0 || (worldPos.y > surfH - 0.1 && dist > tSurf));

    vec3 outColor;
    if (window) {
        vec3 surf = viewDir * tSurf;
        vec3 wn = waveNormal(surf.xz + WAVE_WORLD_SIGN * WorldOrigin.xz, ViewPositionAndTime.w);
        wn = normalize(mix(wn, vec3(0.0, 1.0, 0.0), smoothstep(WAVE_FADE_START, WAVE_FADE_END, tSurf)));
        wn = normalize(vec3(wn.x * UW_WAVE_GAIN, wn.y, wn.z * UW_WAVE_GAIN));
        vec3 tdir = refract(viewDir, -wn, WATER_IOR);
        outColor = waterFogColor(viewDir);                 // total reflection: the water pass covers it
        if (dot(tdir, tdir) > 0.5) {
            tdir = normalize(tdir);
            // screen space march of the refracted ray through the scene above the water
            bool hit = false;
            float L = 0.75;
            for (int i = 0; i < 8; i++) {
                vec3 P = surf + tdir * L;
                vec4 c = u_viewProj * vec4(P, 1.0);
                if (c.w > 0.05) {
                    vec2 suv = ssrNdcToUv(c.xy / c.w);
                    if (all(greaterThan(suv, vec2(0.002))) && all(lessThan(suv, vec2(0.998)))) {
                        float sd = sampleDepth(s_SceneDepth, suv);
                        vec3 sp = projToWorld(vec3(projFromUv(suv), sd), u_invViewProj);
                        float behind = length(P) - length(sp);
                        if (sd < 1.0 && sp.y > surfH && behind > 0.0 && behind < 2.0 + L * 0.6) {
                            outColor = san(textureLod(s_DiffuseLighting, suv, 0.0).rgb);
                            hit = true;
                            break;
                        }
                    }
                }
                L *= 1.7;
            }
            if (!hit) {
                outColor = calcOpenSkyColor(tdir);
#if CLOUD_ENABLED
                outColor = applyClouds(outColor, surf, tdir, 1e6, gl_FragCoord.xy, SubPixelOffset.xy,
                    CLOUD_REFL_STEPS, CLOUD_REFL_LSTEPS);
#endif
                outColor = clamp(san(outColor), vec3(0.0), vec3(SNELL_HDR_MAX));
            }
            outColor = applyWaterFog(outColor, tSurf, viewDir);   // only the leg inside the water
        }
    } else if (depth < 1.0) {
        outColor = texture(s_DiffuseLighting, uv).rgb;

#if UW_CAUSTICS
        // from OUTSIDE the water: a pixel below the sea level that is open to the sky is a lake / sea bed seen through the surface
        // (the water pass blends over it), so it gets the same caustics. Caves below sea level have no sky light and are skipped.
        bool uwInBody = waterBodyAt(uv);
        bool uwOutsideBed = !isUnderwaterFog() && uwD > 0.15 && uwInBody;
        if ((isUnderwaterFog() || uwOutsideBed) && uwLightLen > 0.5) {
            vec3 uwN = octToNdirSnorm(texture(s_Normal, uv).rg);
            float lUp = smoothstep(0.0, 0.1, uwLight.y / uwLightLen);
            float facing = smoothstep(0.0, 0.3, dot(uwN, -uwRs));          // faces turned away from the light get none
            float belowSurf = smoothstep(0.05, 0.6, uwD);                   // not on the water surface itself
            float reach = volShadow(worldPos + uwN * 0.05);                // the shadow map: roofs, overhangs, trees
            vec3 cau = waterCaustics(uwCu, waterTime(), uwFw);
            // relief: compare the pattern with neighbours a fixed number of blocks away
            float tc = waterTime();
            float c0 = waterCausticsLite(uwCu, tc, uwFw);
            float cx = waterCausticsLite(uwCu + vec2(CAUSTIC_RELIEF_OFFSET, 0.0), tc, uwFw);
            float cz = waterCausticsLite(uwCu + vec2(0.0, CAUSTIC_RELIEF_OFFSET), tc, uwFw);
            vec2 slope = clamp(vec2(cx - c0, cz - c0), vec2(-1.0), vec2(1.0));
            float sunOn = lUp * reach * facing * belowSurf;
            cau *= 1.0 - clamp((slope.x + slope.y) * CAUSTIC_RELIEF, -0.3, 0.3);
            vec4 bc = u_viewProj * vec4(worldPos + vec3(slope.x, 0.0, slope.y) * (CAUSTIC_BEND * sunOn), 1.0);
            if (bc.w > 0.05) {
                vec2 buv = clamp(ssrNdcToUv(bc.xy / bc.w), vec2(0.002), vec2(0.998));
                vec3 bp = projToWorld(vec3(projFromUv(buv), sampleDepth(s_SceneDepth, buv)), u_invViewProj);
                if (length(bp - worldPos) < 0.5) outColor = textureLod(s_DiffuseLighting, buv, 0.0).rgb;
            }
            outColor *= mix(vec3(1.0), cau, UW_CAUSTIC_STRENGTH * CAUSTIC_DIRECT_SHARE * sunOn);
        }
#endif

        // light that reaches a surface under water: same attenuation the water pass applies to the bed seen from above
        if (isUnderwaterFog()) outColor *= waterLightAtten(uwD);

        // mirror reflections on smooth surfaces
        uvec4 data16 = texelFetch(s_EmissiveAmbientLinearRoughness, ivec2(
            uv * vec2(textureSize(s_EmissiveAmbientLinearRoughness, 0))), 0) & 0xFFFFu;
        float roughness = float(data16.r >> 8) / 255.0;
        float smoothness = 1.0 - smoothstep(SSR_ROUGH_START, SSR_ROUGH_END, roughness);
        if (smoothness > 0.0 && !isUnderwaterFog() && !seeThrough) {
            vec4 data = texture(s_ColorMetalnessSubsurface, uv);
            vec3 normal = octToNdirSnorm(texture(s_Normal, uv).rg);
            vec3 f0 = mix(vec3(0.04), toLinear(data.rgb), unpackMetalness(data.a));
            float NdV = clamp01(dot(normal, -viewDir));
            vec3 fresnel = f0 + (1.0 - f0) * pow(1.0 - NdV, 5.0);
            vec3 nRefl = ssrReflectionNormal(ngRaw, normal, viewDir);
            vec3 R = reflect(viewDir, nRefl);

            float hitDist;
            vec2 hitUv;
            float confidence = traceSSR(s_SceneDepth, s_Normal,
                worldPos + normal * (0.02 + dist * 0.002), R, hitUv, hitDist);

            // rays that hit nothing see the sky, if this surface is open to it
            float skyLight = float(data16.a & 0xFFu) / 255.0;
            float skyVisible = isOverworld(FogSkyBlend.g) ? smoothstep(0.5, 1.0, skyLight) : 0.0;
            vec3 skyRefl = skyVisible > 0.0 ? calcAerialColor(R) : vec3(0.0);
#if CLOUD_ENABLED
            if (skyVisible > 0.0 && confidence < 1.0) {
                skyRefl = applyClouds(skyRefl, worldPos, R, 1e6, gl_FragCoord.xy, SubPixelOffset.xy,
                    CLOUD_REFL_STEPS, CLOUD_REFL_LSTEPS);
            }
#endif
            skyRefl = hdrLimit(skyRefl, HDR_REFL_MAX);
            vec3 miss = mix(outColor, skyRefl, skyVisible);
            vec3 hitColor = san(applyAerial(textureLod(s_DiffuseLighting, hitUv, 0.0).rgb, R, hitDist));
            vec3 reflection = mix(miss, hitColor, san(confidence));

            // One scalar weight for what gets replaced, the metal tint goes into the reflection. A per channel mix
            // removed only red / green from gold and left the blue of the sun highlight (cyan / blue spots).
            vec3 mirrorF = clamp(fresnel * smoothness, 0.0, 1.0);
            float k = max(mirrorF.r, max(mirrorF.g, mirrorF.b));
            vec3 own = outColor;
            vec3 mirrored = mix(own, reflection * (mirrorF / max(k, 1e-4)), k);
            // the direct sun / moon highlight stays on top
            outColor = mix(mirrored, max(mirrored, own), smoothstep(1.0, 3.0, luminance(own)));
        }

        float airDist = dist;
#if UW_OUTSIDE_FOG
        if (seeThrough) {
            // fog air sepanjang jalur di dalam air, sama dengan fungsi saat kamera menyelam
            airDist = max(dist - waterPath, 0.0);
            outColor = applyWaterFog(outColor * waterLightAtten(uwD), waterPath, viewDir);
            outColor *= mix(WATER_CENTER_TINT, vec3(1.0), pow(1.0 - clamp01(bedDown), WATER_CENTER_POWER));
        }
#endif
        outColor = applyAerial(outColor, viewDir, airDist);
    } else {
        outColor = calcSkyOrFogColor(viewDir);
        // seen from outside: water with nothing behind it shows the water medium (as under water), not the sky
        if (!isUnderwaterFog() && viewDir.y < 0.0 && waterBodyAt(uv)) {
            outColor = waterFogColor(refract(viewDir, vec3(0.0, 1.0, 0.0), 1.0 / WATER_IOR));
        }
    }

#if CLOUD_ENABLED
    if (isOverworld(FogSkyBlend.g) && !isUnderwaterFog()) {
        outColor = applyClouds(outColor, vec3(0.0), viewDir, depth < 1.0 ? dist : 1e6,
            gl_FragCoord.xy, SubPixelOffset.xy, CLOUD_STEPS, CLOUD_LSTEPS);
    }
#endif

#if VOL_ENABLED
    // Volumetric rays: shadow map march through the air (sky + terrain), jittered per frame for the TAA.
    // Above water: thin haze. Underwater: dense, blue-green water with the sun bent by refraction.
    if (isOverworld(FogSkyBlend.g)) {
        vec3 lightDir = DirectionalLightSourceWorldSpaceDirection.xyz;
        float lightLen = length(lightDir);
        float lightUp = lightLen > 0.5
            ? smoothstep(0.0, 0.07, lightDir.y / lightLen) * volCelestialFade(lightDir / lightLen) : 0.0;
        if (lightUp > 0.0) {
            vec3 absorbV, scatterV;
            calcBaseLighting(SunDir.xyz, MoonDir.xyz, SunColor.r, absorbV, scatterV);   // the light's own colour
            float cloudVis = 1.0;   // clouds in front of the pixel hide the haze / shafts behind them
#if CLOUD_ENABLED
            if (!isUnderwaterFog()) {
                cloudVis = mix(VOL_CLOUD_VIEW_MIN, 1.0, gCloudViewT);
                outColor += volLightColor(absorbV, viewDir, lightDir / lightLen) * (lightUp * (1.0 - gWet) * cloudVis)
                    * cloudShafts(viewDir, lightDir / lightLen, gl_FragCoord.xy, SubPixelOffset.xy,
                        depth < 1.0 ? dist : 1e6);
            }
            // clouds block the shafts. Sampled at the camera only: one value for the whole screen,
            // so the cloud pattern cannot draw arcs / steps into the haze
            absorbV *= cloudSunTransmittance(vec3(0.0), lightDir / lightLen);
#endif
            if (!isUnderwaterFog()) {
                outColor += calcVolumetricRays(
                    viewDir,
                    depth < 1.0 ? dist : VOL_MAX_DIST,
                    lightDir / lightLen,
                    absorbV,
                    lightUp * (1.0 - 0.7 * gWet) * cloudVis,
                    gl_FragCoord.xy,
                    SubPixelOffset
                );
            }
#if VOL_UW_ENABLED
            else {
                outColor += calcUnderwaterRays(
                    viewDir,
                    window ? tSurf : (depth < 1.0 ? dist : VOL_UW_MAX_DIST),
                    lightDir / lightLen,
                    absorbV,
                    lightUp,
                    gl_FragCoord.xy,
                    SubPixelOffset,
                    waterTime()
                );
            }
#endif
        }
    }
#endif

    outColor = preExposeLighting(outColor,
        texture(s_PreviousFrameAverageLuminance, vec2(0.5)).r);

    outColor = san(outColor);   // NaN / Inf guard, per channel
    fragData0 = vec4(outColor, 1.0);
#if REFRACT_DEBUG
    if (seeThrough) fragData0.rgb = mix(fragData0.rgb, vec3(1.0, 0.0, 0.0), 0.6);
#endif
#if CLOUD_CLOCK_DEBUG
    if (v_texcoord0.x < 0.1 && abs(v_texcoord0.y - 0.5) < 0.04) {
        float clk = v_texcoord0.x < 0.05 ? ViewPositionAndTime.w : Time.x;
        fragData0 = vec4(vec3(fract(clk * 0.5) * 2.0), 1.0);
    }
#endif
}
#endif //SURFACE_RADIANCE_UPSCALE_PASS
#endif //SHADER_STAGE__FRAGMENT
