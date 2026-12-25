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
#if DIRECTIONAL_LIGHTING_PASS || SURFACE_RADIANCE_UPSCALE_PASS
layout(location = 2) flat out vec3 v_absorbColor;
#endif
#if DIRECTIONAL_LIGHTING_PASS || SURFACE_RADIANCE_UPSCALE_PASS || DISCRETE_INDIRECT_COMBINED_LIGHTING_PASS
layout(location = 3) out vec2 v_projPos;
#endif

void main() {
    v_texcoord0 = a_texcoord0;
#if DIRECTIONAL_LIGHTING_PASS || DISCRETE_INDIRECT_COMBINED_LIGHTING_PASS || SURFACE_RADIANCE_UPSCALE_PASS
    vec3 absorbColor, scatterColor;
    calcBaseLighting(SunDir.xyz, MoonDir.xyz, SunColor.r, absorbColor, scatterColor);
#endif
#if DIRECTIONAL_LIGHTING_PASS || SURFACE_RADIANCE_UPSCALE_PASS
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
#define CAUSTIC_DEBUG 0   // 1 = cahaya langsung di badan air diganti pola caustic saja (cek bahwa caustic baru terpakai)
uniform vec4 DirectionalLightSourceWorldSpaceDirection;
uniform vec4 FogSkyBlend;
uniform vec4 AmbientLightParams;
uniform vec4 FogAndDistanceControl;
#ifndef TIME_UNIFORM
#define TIME_UNIFORM
uniform vec4 Time;                // uniform tambahan: materials/DeferredMixedResolutionLightingPrepass/uniforms/Time.json (seperti Mirai)
#endif

SAMPLER2D(s_ColorMetalnessSubsurface);
SAMPLER2D(s_Normal);
SAMPLER2D(s_SceneDepth);
SAMPLER2D(s_CausticsMultiplier);
USAMPLER2D(s_EmissiveAmbientLinearRoughness);

#include "lib/materials.glsl"
#include "lib/rain_wet.glsl"
#include "lib/space_transf.glsl"
#include "lib/direct_light.glsl"
#include "lib/ambient.glsl"
#include "lib/water_wave.glsl"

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
    float wetRough = float(data16.r >> 8) / 255.0;
    gInWater = textureSize(s_CausticsMultiplier, 0).x > 4 && texture(s_CausticsMultiplier, v_texcoord0).r < 1.0;
    applyRainDeferred(data, normal, wetRough, skyLightmap, worldPos);
    albedo = toLinear(data.rgb);

    // derivatives: computed before any branch
    vec3 viewDir = normalize(-worldPos);
    vec3 nGeo = calcGeometricNormal(worldPos, normal, viewDir);

    vec3 alwaysLit = albedo * emissive * EMISSIVE_MATERIAL_INTENSITY;

    fragData0 = vec4(0.0);
    // water body mask (0 = inside water, 1 = not), the same trick Mirai uses; read by the final pass as s_SpecularLighting.r
    float waterBodyMask = texture(s_CausticsMultiplier, v_texcoord0).r;
    fragData1 = vec4(waterBodyMask, 0.0, 0.0, 1.0);

    if (depth < 1.0) {
        fragData0 = vec4(alwaysLit, 1.0);

        if (isOverworld(FogSkyBlend.g)) {
            float roughness = wetRough;
            vec3 f0 = mix(DEFAULT_F0, albedo, metalness);
            vec3 diffuseColor = albedo * (1.0 - metalness);
            vec3 lightDir = DirectionalLightSourceWorldSpaceDirection.xyz;

            float shadow, lambert;
            vec3 direct = calcDirectionalLightPBR(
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
                unpackSubsurface(data.a),
                shadow,
                lambert
            );

            // caustic (Mirai): di dalam badan air, cahaya langsung dikalikan pola caustic. Kamera di dalam air: hanya caustic
            // (+ 0.1) yang lolos; dilihat dari luar (dasar air): 1 + caustic.
            if (waterBodyMask < 1.0) {
                // caustic Gerstner (kode shader sebelumnya): rata-rata 1, pola di piksel itu sendiri, memudar dengan jarak
                float caustic = waterCaustic((worldPos - WorldOrigin.xyz).xz, Time.x, length(worldPos) * 0.0015, CAUSTIC_CONTRAST);
                direct *= (FogAndDistanceControl.r < EPS_4) ? caustic + 0.1 : caustic + 1.0;
#if CAUSTIC_DEBUG
                direct = vec3(caustic) * 0.3;   // pola caustic saja (badan air)
#endif
            }
            fragData0.rgb += direct;

            // shadow x Lambert on the sky ambient: the ambient pass adds the full sky ambient,
            // this removes the part that a surface turned away from the light does not get.
            // Never larger than the sky ambient itself, so the total cannot go negative.
            fragData0.rgb += diffuseColor
                * calcSkyAmbientOverworld(v_scatterColor, skyLightmap, normal)
                * (shadowLambertFactor(shadow, lambert, skyLightmap) - 1.0)
                * AMBIENT_LIGHT_MULTIPLIER;
        }
        fragData0.rgb = max(san(fragData0.rgb), vec3(0.0));   // fix 189: tanpa NaN
    }
}
#endif //DIRECTIONAL_LIGHTING_PASS

// Sky ambient + block light.
#if DISCRETE_INDIRECT_COMBINED_LIGHTING_PASS
uniform vec4 AmbientLightParams;
uniform vec4 FogSkyBlend;

SAMPLER2D(s_ColorMetalnessSubsurface);
SAMPLER2D(s_Normal);
SAMPLER2D(s_CausticsMultiplier);   // penanda badan air (supaya genangan tidak bocor ke dalam air)
SAMPLER2D(s_SceneDepth);
USAMPLER2D(s_EmissiveAmbientLinearRoughness);

#include "lib/materials.glsl"
#include "lib/rain_wet.glsl"
#include "lib/space_transf.glsl"
#include "lib/ambient.glsl"
#include "lib/pbr.glsl"
#include "lib/ssao.glsl"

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
    float wetRough = float(data16.r >> 8) / 255.0;
    vec3 wetPos = projToWorld(vec3(v_projPos, sampleDepth(s_SceneDepth, v_texcoord0)), u_invViewProj);
    gInWater = textureSize(s_CausticsMultiplier, 0).x > 4 && texture(s_CausticsMultiplier, v_texcoord0).r < 1.0;
    applyRainDeferred(data, normal, wetRough, skyLightmap, wetPos);
    albedo.rgb = toLinear(data.rgb) * (1.0 - metalness);

    // normal muka (bukan normal map) untuk SSAO; turunan dihitung di luar percabangan
    vec3 aoN = cross(dFdx(wetPos), dFdy(wetPos));
    aoN = dot(aoN, aoN) > 1e-12 ? normalize(aoN) : normal;
    if (dot(aoN, wetPos) > 0.0) aoN = -aoN;
    if (dot(aoN, normal) < 0.3) aoN = normal;   // tepi siluet: turunan tidak bisa dipercaya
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
        float roughness = pbrRoughness(wetRough);
        vec3 f0 = mix(DEFAULT_F0, toLinear(data.rgb), metalness);

        vec3 skyColor = vec3(0.0);
        float skyForSpec = 0.0;
        if (isOverworld(FogSkyBlend.g)) {
            // pantulan langit sudah ditambahkan DeferredIndirectSpecular (skylight > 0.85): di sini hanya sisanya, supaya tidak dobel
            skyColor = v_scatterColor * (1.0 - linearstep(0.85, 1.0, skyLightmap));
            skyForSpec = skyLightmap;
        }
        ambientLight += calcAmbientSpecular(
            f0, roughness, normal, viewDir,
            skyColor, clamp(blockAmbient, 0.0, 1.0), skyForSpec, vanillaAO
        );
    }

#if SSAO_ENABLED
    if (depth < 1.0) {
        float ssao = calcSSAO(wetPos, aoN, v_texcoord0, v_projPos);
        ambientLight *= ssao;
#if SSAO_DEBUG
        ambientLight = vec3(ssao);
#endif
    }
#endif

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
uniform vec4 CameraIsUnderwater;   // camera state from the engine (same as Mirai); used by isUnderwaterFog()
#define UW_CAMERA_UNIFORM 1
#define WATER_EYE_UNIFORM 1
uniform vec4 RenderChunkFogAlpha;
uniform vec4 SunDir;
uniform vec4 MoonDir;
uniform vec4 SunColor;
#define SUNCOLOR_DECLARED 1
uniform vec4 DirectionalLightSourceWorldSpaceDirection;
uniform vec4 SubPixelOffset;

SAMPLER2D(s_SceneDepth);
SAMPLER2D(s_DiffuseLighting);
SAMPLER2D(s_SpecularLighting);
SAMPLER2D(s_WaterDepth);
SAMPLER2D(s_PreviousFrameAverageLuminance);
SAMPLER2D(s_ColorMetalnessSubsurface);
SAMPLER2D(s_Normal);
USAMPLER2D(s_EmissiveAmbientLinearRoughness);
uniform vec4 FogSkyBlend;

#define ATMOS_TEXTURE 1
#include "lib/common.glsl"
#include "lib/space_transf.glsl"
#include "lib/lighting.glsl"
#include "lib/sky_view.glsl"
#include "lib/materials.glsl"
#include "lib/pbr.glsl"
#define SSR_STEPS 16           // hanya untuk mask awan di refleksi: apakah sinar pantul kena benda
#define SSR_REFINE_STEPS 2
#include "lib/ssr.glsl"
#include "lib/volumetric_rays.glsl"
// froxel dari PopulateVolume (diintegrasi VolumeScattering vanilla): r = panjang jalur teduh
#define VOL_MARCH_STRENGTH 2.0     // sama, untuk berkas dari march per piksel
#define VOL_FROXEL_STRENGTH 2.0    // kejelasan berkas di LANGIT (1 = setara haze fisik)
#define VOL_BLOCK_STRENGTH 1.2     // seberapa kuat benda memblokir kabut di terrain (0 = mati)
#define VOL_BLOCK_FLOOR 0.15       // sisa kabut di tempat yang teduh penuh
#define VOL_SHADE_MAX 0.35        // porsi tergelap bayangan berkas
#define VOL_DEBUG 0                // 1 = putih: jalur kena matahari, hitam: terblokir, merah: froxel mati
uniform vec4 VolumeDimensions;
uniform vec4 VolumeNearFar;
uniform vec4 DirectionalLightSourceDiffuseColorAndIlluminance;
uniform vec4 VolumeScatteringEnabledAndPointLightVolumetricsEnabled;
SAMPLER2DARRAY(s_ScatteringBuffer);
#include "lib/froxel_utils.glsl"
#include "lib/clouds.glsl"
#include "lib/water_light.glsl"
#include "lib/rain_wet.glsl"

// Refleksi awan pada blok PBR. Langitnya ditambahkan DeferredIndirectSpecular; di sini hanya selisih awan,
// karena pass ini pasti mem-bind rand.png.
#define PBR_CLOUD_REFL_MAX_ROUGH 0.35   // lebih kasar dari ini: tidak dihitung
#define METAL_REFL_MAX_ROUGH 0.60       // logam: pantulan benda / awan sampai roughness ini (bukan logam: PBR_CLOUD_REFL_MAX_ROUGH)

// data / n / roughness sudah termasuk efek basah; rawRough = roughness asli G-buffer
vec3 pbrCloudReflection(vec4 data, vec3 n, float roughness, float rawRough, float skyLight, vec3 worldPos, vec3 viewDir) {
    if (all(lessThan(data, vec4(EPS_4)))) return vec3(0.0);   // permukaan air: sudah di pass air
    float metal = unpackMetalness(data.a);
    // fix 164: genangan dari applyRainWetness (kontinu). Dulu `rawRough >= 0.35` menganggap SEMUA permukaan basah yang jadi licin sebagai genangan
    float pk = gWetPuddle;
    bool puddle = pk > 0.08;
    if (!puddle && (roughness >= mix(PBR_CLOUD_REFL_MAX_ROUGH, METAL_REFL_MAX_ROUGH, metal) || (rawRough >= PBR_CLOUD_REFL_MAX_ROUGH && metal < 0.5))) return vec3(0.0);
    float occluder = puddle ? wetSkyGate(skyLight) : linearstep(0.85, 1.0, skyLight);
    if (occluder <= 0.0) return vec3(0.0);
    vec3 R = reflect(viewDir, n);
    if (R.y <= (puddle ? 0.0 : 0.03)) return vec3(0.0);
    vec3 f0 = mix(DEFAULT_F0, toLinear(data.rgb), metal);
    if (puddle) f0 = mix(f0, max(f0, vec3(WET_PUDDLE_F0)), pk);
    // fix 159: Fresnel genangan tidak dibatasi (tanpa pengali (1 - sqrt(roughness)), tanpa potongan sudut landai); logam tidak meredup oleh roughness
    float ri = puddle ? 1.0 : mix(1.0 - sqrt(roughness), 1.0 - 0.5 * roughness, metal);
    float horizon = puddle ? smoothstep(0.0, 0.06, R.y) : smoothstep(0.03, 0.15, R.y);
    vec3 weight = envBRDFApprox(f0, roughness, clamp01(dot(-viewDir, n))) * (occluder * ri * horizon * 1.0);
    if (!puddle && max(weight.r, max(weight.g, weight.b)) < 0.01) return vec3(0.0);
    vec2 hitUv;
    float hitDist;
    float hit = clamp01(traceSSR(s_SceneDepth, s_Normal, worldPos + n * 0.03, R, hitUv, hitDist));
    if (!puddle && hit > 0.95) return vec3(0.0);   // memantulkan benda, bukan langit
    vec3 sky = calcAerialColor(R);
    // fix 165: saat hujan pantulan langit genangan = mendung rata (dulu pendar matahari ikut terpantul jadi bercak putih)
    if (puddle) sky = mix(sky, rainFogColor(R), gWet);
    vec3 withClouds = applyClouds(sky, worldPos, R, 1e6, gl_FragCoord.xy, SubPixelOffset.xy,
        CLOUD_REFL_STEPS, CLOUD_REFL_LSTEPS);
    if (puddle) {
        float nv = clamp01(dot(-viewDir, n));
        // lapisan air tipis memantul lebih lemah daripada genangan, berpindah halus
        float wf0 = mix(WET_FILM_F0, WET_PUDDLE_F0, gWetPool);
        float fw = wf0 + (mix(WET_FILM_F_MAX, WET_PUDDLE_F_MAX, gWetPool) - wf0) * pow(1.0 - nv, 5.0);
        float objW = mix(min(fw * WET_FILM_SSR_GAIN, WET_PUDDLE_SSR), WET_PUDDLE_SSR, gWetPool);
        vec3 skyW = mix(vec3(fw), f0, metal);
        vec3 refl = max(san(withClouds), vec3(0.0)) * skyW * (1.0 - hit);
        if (hit > 0.0)   // benda: pantulan SSR penuh, tidak diredupkan Fresnel
            refl += max(san(textureLod(s_DiffuseLighting, hitUv, 0.0).rgb), vec3(0.0))
                * mix(vec3(objW), f0, metal) * hit;
        return refl * (occluder * horizon * wetReflShare(pk));
    }
    return max(withClouds - sky, vec3(0.0)) * (1.0 - hit) * weight;
}

layout(location = 2) flat in vec3 v_absorbColor;   // colour of the light, computed once per vertex
layout(location = 3) in vec2 v_projPos;
layout(location = 0) in vec2 v_texcoord0;
out vec4 fragData0;

bool waterBodyAt(vec2 uv) {
    return texture(s_SpecularLighting, uv).r < 1.0;
}

// ---- Refraction + blur of the bed seen through the water (the earlier shader, fix 82) -------------------------------------------------
#define REFRACT_TIME 0.45          // wave speed used for the refraction (1 = same as the surface); small = slow sway
#define REFRACT_STRENGTH 0.2275    // SEUS: refractAmount 0.125 x refractionAmount 1.82. Screen slide (uv) per unit of wave tilt, divided by the depth of the surface
#define REFRACT_DEPTH 1.0          // water depth (blocks) that gives the full slide; shallower water slides less
#define REFRACT_NEAR 1.0           // blocks: the depth divisor never goes below this
#define REFRACT_ABERR 0            // fix 160: 0 = satu sampel.  1 = SEUS chromatic aberration: R / G / B slide by 1.82 / 2.02 / 2.22 (3 fetches per tap)
#define REFRACT_ABERR_G 1.1099
#define REFRACT_ABERR_B 1.2198
#define REFRACT_BLUR 3.0           // fix 160: 0 = satu sampel (dulu 3.0 = 5 tap).  pixels of blur at full depth (0 = off)
#define REFRACT_BLUR_DENSITY 0.4   // blur = REFRACT_BLUR * (1 - exp(-water path * this))
#define REFRACT_BELOW 0.4          // blocks below the surface over which the slide is let in (no cut at the waterline of a shore)
#define REFRACT_EDGE 0.18          // screen border (uv) over which the bend fades to nothing
#define REFRACT_SOFT 0.6           // 0 = all wave layers, 1 = only the big waves (smoother)

vec3 refractTap(vec2 uvR, vec2 uvG, vec2 uvB, vec2 o) {
    vec2 lo = vec2(0.002);
    vec2 hi = vec2(0.998);
#if REFRACT_ABERR
    return vec3(textureLod(s_DiffuseLighting, clamp(uvR + o, lo, hi), 0.0).r,
                textureLod(s_DiffuseLighting, clamp(uvG + o, lo, hi), 0.0).g,
                textureLod(s_DiffuseLighting, clamp(uvB + o, lo, hi), 0.0).b);
#else
    return textureLod(s_DiffuseLighting, clamp(uvR + o, lo, hi), 0.0).rgb;
#endif
}

vec3 refractFetch(vec2 uvc, vec2 slide, float blurPx) {
    bool bend = dot(slide, slide) > 1e-12;
    if (blurPx < 0.01 && !bend) return textureLod(s_DiffuseLighting, uvc, 0.0).rgb;
    vec2 uvG = uvc + slide * (REFRACT_ABERR_G - 1.0);
    vec2 uvB = uvc + slide * (REFRACT_ABERR_B - 1.0);
    if (blurPx < 0.01) return refractTap(uvc, uvG, uvB, vec2(0.0));
    vec2 res = vec2(textureSize(s_DiffuseLighting, 0));
    vec2 b = vec2(blurPx * 0.70710678) / res;
    vec3 acc = refractTap(uvc, uvG, uvB, vec2(0.0)) * 2.0;
    acc += refractTap(uvc, uvG, uvB, vec2( b.x,  b.y));
    acc += refractTap(uvc, uvG, uvB, vec2(-b.x,  b.y));
    acc += refractTap(uvc, uvG, uvB, vec2( b.x, -b.y));
    acc += refractTap(uvc, uvG, uvB, vec2(-b.x, -b.y));
    return acc / 6.0;
}

// deteksi sama dengan Mirai: hanya mask badan air (juga untuk piksel langit)
// fix 181: kebocoran air lewat vol light. Froxel vanilla juga berisi hamburan AIR (biru) dan satu selnya besar: interpolasi trilinear menyebarkan
// kolom yang menatap air ke tembok / langit di atas garis air. Kolom yang pusatnya di badan air dibuang dari interpolasi (bobot dinormalkan lagi);
// kalau keempatnya air, diambil kolom kering dari baris di atasnya. Vol light di udara tidak berubah.
#define VOL_FROXEL_WATER_REJECT 0   // fix 207: froxel sendiri tidak berisi hamburan air

// fix 183: rekonstruksi froxel tajam. Temporal tetap dari froxel engine; yang diubah hanya cara membaca grid: Catmull-Rom (5 tap bilinear per slice)
// sebagai ganti bilinear, lalu selisihnya ke bilinear diperkuat. Detail tidak bisa lebih kecil dari satu sel froxel.
#define VOL_FROXEL_SHARP 1.5       // 0 = bilinear (lama, lembut), 1 = Catmull-Rom, > 1 = lebih tajam (terlalu besar: tepi bergaris terang / gelap)

vec4 froxelSharp(vec2 uv, float wz) {
    float slices = VolumeDimensions.z;
    vec4 bil = sampleVolume(s_ScatteringBuffer, vec3(uv, wz), slices);
    if (VOL_FROXEL_SHARP <= 0.0) return bil;
    vec2 dim = vec2(textureSize(s_ScatteringBuffer, 0).xy);
    vec2 p = uv * dim;
    vec2 c = floor(p - 0.5) + 0.5;
    vec2 f = p - c;
    vec2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f));
    vec2 w1 = 1.0 + f * f * (-2.5 + 1.5 * f);
    vec2 w2 = f * (0.5 + f * (2.0 - 1.5 * f));
    vec2 w3 = f * f * (-0.5 + 0.5 * f);
    vec2 w12 = w1 + w2;
    vec2 t0 = (c - 1.0) / dim;
    vec2 t3 = (c + 2.0) / dim;
    vec2 t12 = (c + w2 / w12) / dim;
    vec4 sum = sampleVolume(s_ScatteringBuffer, vec3(t12.x, t0.y, wz), slices) * (w12.x * w0.y)
        + sampleVolume(s_ScatteringBuffer, vec3(t0.x, t12.y, wz), slices) * (w0.x * w12.y)
        + sampleVolume(s_ScatteringBuffer, vec3(t12, wz), slices) * (w12.x * w12.y)
        + sampleVolume(s_ScatteringBuffer, vec3(t3.x, t12.y, wz), slices) * (w3.x * w12.y)
        + sampleVolume(s_ScatteringBuffer, vec3(t12.x, t3.y, wz), slices) * (w12.x * w3.y);
    sum /= w12.x * w0.y + w0.x * w12.y + w12.x * w12.y + w3.x * w12.y + w12.x * w3.y;
    // fix 186: di kabut pekat selisih antar sel besar dan Catmull-Rom melampaui nilai di siluet (garis tepi gelap di sekeliling pohon / bangunan).
    // Penajaman hanya di udara yang jernih (transmitansi tinggi).
    float amt = VOL_FROXEL_SHARP * smoothstep(0.30, 0.85, bil.a);
    return max(bil + (sum - bil) * amt, vec4(0.0));
}

vec4 froxelDry(vec2 fuv, float wz) {
    float slices = VolumeDimensions.z;
#if VOL_FROXEL_WATER_REJECT
    vec2 dim = vec2(textureSize(s_ScatteringBuffer, 0).xy);
    vec2 st = fuv * dim - 0.5;
    vec2 base = floor(st);
    vec2 f = st - base;
    bool wet[4];
    bool anyWet = false;
    for (int j = 0; j < 4; j++) {
        vec2 c = (clamp(base + vec2(float(j & 1), float(j >> 1)), vec2(0.0), dim - 1.0) + 0.5) / dim;
        wet[j] = waterBodyAt(ssrNdcToUv(c * 2.0 - 1.0));
        anyWet = anyWet || wet[j];
    }
    if (anyWet) {
        vec4 sum = vec4(0.0);
        float wsum = 0.0;
        for (int j = 0; j < 4; j++) {
            if (wet[j]) continue;
            vec2 o = vec2(float(j & 1), float(j >> 1));
            vec2 c = (clamp(base + o, vec2(0.0), dim - 1.0) + 0.5) / dim;
            float w = max((o.x > 0.5 ? f.x : 1.0 - f.x) * (o.y > 0.5 ? f.y : 1.0 - f.y), 1e-3);
            sum += sampleVolume(s_ScatteringBuffer, vec3(c, wz), slices) * w;
            wsum += w;
        }
        if (wsum > 0.0) return sum / wsum;
        for (int k = 2; k <= 3; k++) {
            vec2 c = (clamp(base + vec2(f.x > 0.5 ? 1.0 : 0.0, float(k)), vec2(0.0), dim - 1.0) + 0.5) / dim;
            if (!waterBodyAt(ssrNdcToUv(c * 2.0 - 1.0))) return sampleVolume(s_ScatteringBuffer, vec3(c, wz), slices);
        }
        return vec4(0.0, 0.0, 0.0, 1.0);
    }
#endif
    return froxelSharp(fuv, wz);
}

void main() {
    bool uwCam = isUnderwaterFog();
    vec2 uv = v_texcoord0;
    float depth = sampleDepth(s_SceneDepth, uv);
    vec3 worldPos = projToWorld(vec3(v_projPos, depth), u_invViewProj);
    float dist = length(worldPos);
    vec3 viewDir = worldPos / max(dist, EPS_4);
    bool hasGeo = depth < 1.0;

#if CLOUD_ENABLED && PBR_CLOUD_REFL
    // di awal main: applyRainDeferred memakai dFdx, harus di alur seragam
    uvec4 data16 = texelFetch(s_EmissiveAmbientLinearRoughness, ivec2(gl_FragCoord.xy), 0) & 0xFFFFu;
    float rawRough = float(data16.r >> 8) / 255.0;
    float skyLight = float(data16.a & 0xFFu) / 255.0;
    vec4 matData = texture(s_ColorMetalnessSubsurface, uv);
    vec3 matNormal = octToNdirSnorm(texture(s_Normal, uv).rg);
    float matRough = rawRough;
    gInWater = waterBodyAt(uv);
    applyRainDeferred(matData, matNormal, matRough, skyLight, worldPos);
#endif

    bool waterBody = waterBodyAt(uv);
    bool uwWater = uwCam && waterBody;
    bool wetGeo = waterBody && hasGeo;

    g_airOnly = !uwWater;
    initAtmosphere();
    gCamAlt = skyAltKm() * 1000.0;

    // Bed seen through the water from outside: the ray is bent at the REAL surface (WaterDepth) by the wave tilt, the colour is read where it lands,
    // blurred by the depth of the water (the earlier shader's code). Nothing here uses a height: only WaterDepth and SceneDepth.
    vec2 colUv = uv;
    vec2 refrSlide = vec2(0.0);
    float refrBlur = 0.0;
    float wdepthR = sampleDepth(s_WaterDepth, uv);
    if (!uwCam && wetGeo && waterDepthValid(wdepthR, depth)) {
        vec3 S = projToWorld(vec3(v_projPos, wdepthR), u_invViewProj);
        float surfDistOut = length(S);
        if (surfDistOut <= dist + 0.01) {
            vec2 uv0 = uv;
            float straightPath = max(dist - surfDistOut, 0.0);
            vec3 wn = waveNormalSoft(S.xz + WAVE_WORLD_SIGN * WorldOrigin.xz, waterTime() * REFRACT_TIME, REFRACT_SOFT);
            wn = normalize(mix(wn, vec3(0.0, 1.0, 0.0), smoothstep(WAVE_FADE_START, WAVE_FADE_END, surfDistOut)));
            vec2 tilt = (u_view * vec4(0.0, 1.0, 0.0, 0.0)).xy - (u_view * vec4(wn, 0.0)).xy;
            float surfLin = abs((u_view * vec4(S, 0.0)).z);
            float k = clamp01(straightPath * REFRACT_DEPTH) * REFRACT_STRENGTH / max(surfLin, REFRACT_NEAR);
            float bendEdge = smoothstep(0.0, REFRACT_EDGE, min(min(uv0.x, 1.0 - uv0.x), min(uv0.y, 1.0 - uv0.y)));
            vec2 slide = ssrNdcToUv(tilt * (2.0 * k * bendEdge * REFRACT_AMOUNT)) - ssrNdcToUv(vec2(0.0));
            vec2 uvR = clamp(uv0 + slide, vec2(0.002), vec2(0.998));
            float sdR = sampleDepth(s_SceneDepth, uvR);
            float wR = 0.0;
            if (sdR < 1.0) {
                vec3 pR = projToWorld(vec3(ssrUvToNdc(uvR), sdR), u_invViewProj);
                // allowed where the new pixel is below the surface and behind it (not a block that stands in the water or in front of it)
                wR = smoothstep(0.0, REFRACT_BELOW, S.y - pR.y) * smoothstep(surfDistOut, surfDistOut + 0.6, length(pR));
            }
            vec2 uvF = mix(uv0, uvR, wR);
            float sdF = sampleDepth(s_SceneDepth, uvF);
            if (wR > 0.001 && sdF < 1.0) {
                colUv = uvF;
                refrSlide = uvF - uv0;
                float pathF = max(length(projToWorld(vec3(ssrUvToNdc(uvF), sdF), u_invViewProj) - S), 0.0);
                refrBlur = REFRACT_BLUR * (1.0 - exp(-pathF * REFRACT_BLUR_DENSITY));
            } else {
                refrBlur = REFRACT_BLUR * (1.0 - exp(-straightPath * REFRACT_BLUR_DENSITY));
            }
        }
    }

    vec3 outColor = vec3(0.0);
    if (hasGeo) {
        outColor = max(san(refractFetch(colUv, refrSlide, refrBlur)), vec3(0.0));
    }

    if (uwWater) {
        outColor = hasGeo ? waterFog(outColor, dist, viewDir) : waterFogColor(viewDir);
    }

    // Volumetric Light di setting game. Tekstur froxel pengganti (kosong) berukuran 1x1x2.
    bool volOn = VOL_ENABLED == 1 && VolumeScatteringEnabledAndPointLightVolumetricsEnabled.x != 0.0;   // sama dengan vanilla
    // fix 186: hujan = kabut pack (rainFogAmount), froxel engine dimatikan (engine juga memberi kabut hujan: dobel, dan masuk hujan terlihat menyilaukan)
    float volKeep = 1.0 - smoothstep(0.01, max(VOL_RAIN_FADE_END, 0.02), 1.0 - clamp01(SunColor.r));
    if (VOL_RAIN_FADE_END <= 0.0) volKeep = 1.0;
    // fix 192: matahari rendah (subuh / senja) = engine punya kabut tebalnya sendiri di froxel, dobel dengan kabut pack. Dipudarkan seperti saat hujan.
    volKeep *= mix(VOL_DUSK_KEEP, 1.0, smoothstep(0.0, 0.3, abs(SunDir.y)));   // fix 202: froxel tetap hidup di subuh / senja
    bool froxelData = VOL_USE_FROXEL == 1 && volOn && isOverworld(FogSkyBlend.g) && volKeep > 0.001 && VolumeDimensions.z > 1.0 && textureSize(s_ScatteringBuffer, 0).x > 1;
    // semua berkas (bayangan + berkas awan) hanya jalan kalau ada sumber penghalang
    bool raysActive = froxelData || (volOn && VOL_FALLBACK == 1);

    // cadangan per piksel (VOL_FALLBACK 1): hanya kalau setting menyala tapi froxel kosong
    gVolDark = 0.0;
    if (!wetGeo && raysActive && !froxelData) {
        bool raysAllowed = !uwCam && (hasGeo || VOL_ON_SKY == 1);
        float sceneLum = hasGeo ? luminance(outColor) : luminance(skyIrradiance(gLig)) * INV_PI;
        volPrepare(viewDir, hasGeo ? dist : 1e6, hasGeo, v_absorbColor, sceneLum,
            raysAllowed, gl_FragCoord.xy, SubPixelOffset);
    }

    float froxelVis = 1.0;
    vec4 volFog = vec4(0.0, 0.0, 0.0, 1.0);
#if VOL_DEBUG
    float dbgDark = gVolDark;
#endif
    if (hasGeo && !wetGeo && !uwCam && gVolDark > 0.0 && isOverworld(FogSkyBlend.g)) {
        // bagian jalur pandang yang teduh: memblokir SELURUH hamburan matahari (Rayleigh, Mie, haze), bukan haze saja
        float len = clamp(dist, 1.0, VOL_MAX_DIST);
        float darkLen = gVolDark / max(volHazeDensity(vec3(0.0)), 1e-6);
        froxelVis = mix(1.0, VOL_BLOCK_FLOOR, clamp01(darkLen / len * VOL_BLOCK_STRENGTH));
        gVolDark = 0.0;   // sudah dipakai di sini, jangan dikurangi dua kali
    }

    if (!froxelData) gVolDark *= VOL_MARCH_STRENGTH;   // langit: kejelasan berkas, setara VOL_FROXEL_STRENGTH

    // fix 204: serahkan kabut dekat ke froxel (hanya piksel yang memang dikomposit froxel di bawah)
    float hazeOwn = froxelData && !uwCam && !wetGeo && (hasGeo || VOL_ON_SKY == 1) && isOverworld(FogSkyBlend.g) ? volKeep : 0.0;
    gHazeOwnKm = VolumeNearFar.y / max(abs((u_view * vec4(viewDir, 0.0)).z), 0.2) * BLOCK_METERS * 0.001;

    float skyEdge = 0.0;
    if (uwWater) {
        // sudah diberi kabut air di atas
    } else if (!hasGeo) {
        gHazeOwn = hazeOwn;
        outColor = calcSkyOrFogColor(viewDir);
        gHazeOwn = 0.0;
    } else if (!waterBody) {
        if (isOverworld(FogSkyBlend.g)) {
            gSunVis = froxelVis;   // bayangan benda x awan
            if (volOn) gSunVis *= mix(1.0, VOL_AERIAL_SUN, volKeep);      // sisanya datang dari berkas froxel (ada penghalang)
#if CLOUD_ENABLED
            gSunVis *= cloudSunTransmittance(vec3(0.0), gLig);
#endif
        }
#if CLOUD_ENABLED && PBR_CLOUD_REFL
        if (!uwCam && isOverworld(FogSkyBlend.g))
            outColor = max(outColor + pbrCloudReflection(matData, matNormal, matRough, rawRough, skyLight, worldPos, viewDir), vec3(0.0));
#endif
#if CLOUD_ENABLED && PBR_CLOUD_REFL
        gRainFogOpen = smoothstep(0.1, 0.7, skyLight);
#endif
        gHazeOwn = hazeOwn;   // sesudah refleksi: refleksi tidak dikomposit froxel
        outColor = applyAerial(outColor, viewDir, dist);
        gRainFogOpen = 1.0;
        gSunVis = 1.0;
        if (isOverworld(FogSkyBlend.g)) {
            float edge = atmEdge(worldPos, FogAndDistanceControl.z);
            if (edge > 0.0) outColor = mix(outColor, calcSkyColor(viewDir), edge);   // sama dengan piksel langit
            skyEdge = edge;
        }
    }
    gHazeOwn = 0.0;
    // dasar air dilihat dari luar: extinction = pass WaterExtinction, fog = pass DeferredWater

#if CLOUD_ENABLED
    // permukaan air menutup awan: hanya piksel udara
    if (isOverworld(FogSkyBlend.g) && !uwWater && !(wetGeo && !uwCam)) {
        // medan yang memudar jadi langit: awan di belakangnya ikut tampil sebanyak porsi pudarnya
        // (hanya kalau kamera dan medan di bawah lapisan, jadi tidak ada awan di depannya)
        bool edgeSky = skyEdge > 0.0 && clLocal(vec3(0.0)).y < 0.0 && clLocal(worldPos).y < 0.0;
        vec3 under = outColor;
        outColor = applyClouds(outColor, vec3(0.0), viewDir, hasGeo && !edgeSky ? dist : 1e6,
            gl_FragCoord.xy, SubPixelOffset.xy, CLOUD_STEPS, CLOUD_LSTEPS);
        if (edgeSky) {
            outColor = mix(under, outColor, skyEdge);
            gCloudViewT = mix(1.0, gCloudViewT, skyEdge);
        }
    }
#endif

    // hujan: langit dekat horizon (sesudah awan) dan medan di tepi render larut ke warna kabut
    if (isOverworld(FogSkyBlend.g) && !uwCam && gWet > 0.0) {
        float k = !hasGeo ? rainSkyCover(viewDir) : skyEdge * gWet;
        if (k > 0.0) outColor = mix(outColor, rainFogColor(viewDir), k);
    }

    if (isOverworld(FogSkyBlend.g)) {
        if (uwWater) {
            outColor += waterRays(vec3(0.0), viewDir, hasGeo ? dist : WATER_RAY_MAX, waterEyeDepth(),
                gl_FragCoord.xy, SubPixelOffset);
            outColor = max(outColor, vec3(0.0));
        }
#if VOL_ENABLED
        if (raysActive && !froxelData && !uwCam && !wetGeo && (hasGeo || VOL_ON_SKY == 1)) {
            float cloudVis = 1.0;
#if CLOUD_ENABLED
            cloudVis = mix(VOL_CLOUD_VIEW_MIN, 1.0, gCloudViewT);
#endif
            vec3 rays = volSceneRays(viewDir, hasGeo ? dist : 1e6, v_absorbColor, cloudVis,
                gl_FragCoord.xy, SubPixelOffset);
            rays = san(rays);
            outColor = max(san(outColor), vec3(0.0));
            // fix 175: bagian teduh meredupkan lewat luminansi, bukan mengurangi warna matahari per kanal
            // (dulu merah / hijau habis lebih dulu: langit jadi biru pekat). Paling gelap VOL_SHADE_MAX.
            float loss = luminance(max(-rays, vec3(0.0))) / max(luminance(outColor), 1e-4);
            outColor *= 1.0 - VOL_SHADE_MAX * (1.0 - exp(-loss / VOL_SHADE_MAX));
            outColor += max(rays, vec3(0.0));
        }
        // froxel VANILLA: rgb = cahaya tersebar (satuan lux engine), a = transmitansi
        if (froxelData && !uwCam && !wetGeo && (hasGeo || VOL_ON_SKY == 1)) {
            float viewDepth = hasGeo ? abs((u_view * vec4(worldPos, 1.0)).z) : VolumeNearFar.y;
            float w = clamp((viewDepth - VolumeNearFar.x) / (VolumeNearFar.y - VolumeNearFar.x), 0.0, 1.0);
            vec4 fog = froxelDry(v_projPos * 0.5 + 0.5, linearToLogDepth(w));   // fix 181
            // fix 207: froxel dari PopulateVolume sendiri. r = integral hamburan berbayangan, a = transmitansi; tanpa warna.
            // r tidak pernah lebih besar dari 1 - a; jepitan ini juga membuat data asing (bin vanilla masih terpasang) tidak bisa meledak.
            float media = clamp01(1.0 - san(fog.a));
            float lit = clamp(san(fog.r), 0.0, media);
            float tmaxKm = hasGeo ? dist * BLOCK_METERS * 0.001 : 1e9;
            float hKm = max(gCamAlt, 1.0) * 0.001;
            float mu = dot(viewDir, gLig);
            if (hasGeo) mu = atmGeoMu(mu, tmaxKm);
            vec3 light = 10.0 * atmSunT(hKm, gLig.y) * sunFade(gLig) * atmHG(mu, FOG_G) * (1.0 - 0.9 * gWet);
            float mw = moonWeight(gLig);
            if (mw > 0.0) light += mw * ATM_MOON_TINT * 10.0 * atmSunT(hKm, -gLig.y) * atmHG(-mu, FOG_G);
            vec3 ambient = skyIrradiance(gLig) / (2.0 * PI);             // sama dengan suku sA di atmosMarch
            if (mw > 0.0) ambient += mw * ATM_MOON_TINT * skyIrradiance(-gLig) / (2.0 * PI);
            vec3 scatter = atmRainFog(light * (lit * VOL_SHAFT_BOOST) + ambient * media, gWet) * SKY_BRIGHT;
            volFog = vec4(scatter * volKeep, mix(1.0, 1.0 - media, volKeep));
            outColor = max(san(outColor), vec3(0.0)) * volFog.a + volFog.rgb;
        }
#endif
    }

#if VOL_DEBUG
    // 5 kolom dari kiri ke kanan, hijau = ada, merah = kosong:
    // 1 FogAndDistanceControl (pembanding) | 2 VolumeDimensions | 3 VolumeNearFar | 4 flag volumetrik | 5 tekstur froxel
    float col = floor(clamp01(v_projPos.x * 0.5 + 0.5) * 4.999);
    bool ok = col < 0.5 ? FogAndDistanceControl.z > 0.0
        : col < 1.5 ? VolumeDimensions.z > 1.0
        : col < 2.5 ? VolumeNearFar.y > 0.0
        : col < 3.5 ? VolumeScatteringEnabledAndPointLightVolumetricsEnabled.x != 0.0
        : textureSize(s_ScatteringBuffer, 0).x > 1;
    // * 0.001: warna asli tetap "dipakai" supaya vertex / fragment tetap bisa di-link
    outColor = (ok ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)) + outColor * 0.001;
    // bawah 80% layar: isi froxel mentah (hitam = tidak ada cahaya berkas)
    if (v_projPos.y < 0.6) outColor = volFog.rgb;
#endif

    outColor = preExposeLighting(outColor,
        texture(s_PreviousFrameAverageLuminance, vec2(0.5)).r);
    fragData0 = vec4(san(outColor), 1.0);
}
#endif //SURFACE_RADIANCE_UPSCALE_PASS
#endif //SHADER_STAGE__FRAGMENT
