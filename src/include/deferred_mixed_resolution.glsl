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
#if DIRECTIONAL_LIGHTING_PASS || DISCRETE_INDIRECT_COMBINED_LIGHTING_PASS || SURFACE_RADIANCE_UPSCALE_PASS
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
#include "lib/rsm.glsl"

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
                vec3 cw = worldPos - WorldOrigin.xyz;   // diproyeksikan searah matahari, jadi dinding tidak bergaris tegak
                float caustic = waterCaustic(cw.xz - lightDir.xz / max(lightDir.y, 0.3) * cw.y, Time.x, length(worldPos) * 0.0015, CAUSTIC_CONTRAST);
                direct *= (FogAndDistanceControl.r < EPS_4) ? caustic + 0.1 : caustic + 1.0;
#if CAUSTIC_DEBUG
                direct = vec3(caustic) * 0.3;   // pola caustic saja (badan air)
#endif
            }
            fragData0.rgb += direct;

#if RSM_ENABLED
            // RSM mentah (bernoise) ke SpecularLighting.gb; blur + albedo di pass SurfaceRadiance.
            // Gerbang skylight: RSM tidak menguji oklusi, jadi tidak boleh bocor ke gua.
            float rsmGate = smoothstep(0.35, 0.85, skyLightmap);
            // fix 278: RSM disimpan sebagai warna biasa (r = 1 + merah, g, b). Kode kroma lama rusak (ungu) kalau buffer
            // berpresisi rendah atau ditambah pass lain. r >= 1 tetap berarti "bukan air" untuk waterBodyAt.
            if (rsmGate > 0.0 && waterBodyMask >= 1.0) {
                vec3 rsm = clamp(san(rsmIndirect(worldPos, nGeo, v_absorbColor, gl_FragCoord.xy)) * rsmGate, vec3(0.0), vec3(4.0));
                fragData1.rgb = vec3(1.0 + rsm.r, rsm.g, rsm.b);
            }
#endif

            // shadow x Lambert on the sky ambient: the ambient pass adds the full sky ambient,
            // this removes the part that a surface turned away from the light does not get.
            // Never larger than the sky ambient itself, so the total cannot go negative.
            fragData0.rgb += diffuseColor
                * calcSkyAmbientOverworld(v_scatterColor, skyLightmap, foliageNormal(normal, unpackSubsurface(data.a)))
                * (mix(shadowLambertFactor(shadow, lambert, skyLightmap), 1.0,
                    max(rainAmount(1.0 - clamp(SunColor.r, 0.0, 1.0)), 0.7 * unpackSubsurface(data.a))) - 1.0)   // fix 218: mendung / daun
                * AMBIENT_LIGHT_MULTIPLIER;
        }
        fragData0.rgb = san(fragData0.rgb);   // fix 228: boleh negatif (koreksi bayangan), hanya NaN / inf yang dibuang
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
    albedo.rgb = toLinear(data.rgb) * (1.0 - metalness);

    // normal muka (bukan normal map) untuk SSAO; turunan dihitung di luar percabangan
    vec3 aoN = cross(dFdx(wetPos), dFdy(wetPos));
    aoN = dot(aoN, aoN) > 1e-12 ? normalize(aoN) : normal;
    if (dot(aoN, wetPos) > 0.0) aoN = -aoN;
    if (dot(aoN, normal) < 0.3) aoN = normal;   // tepi siluet: turunan tidak bisa dipercaya
    vec3 ambientLight = vec3(0.0);

    if (isOverworld(FogSkyBlend.g)) {
        ambientLight = calcAmbientLightOverworld(albedo, blockAmbient, v_scatterColor,
            skyLightmap, foliageNormal(normal, unpackSubsurface(data.a)));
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
    {
        // di luar percabangan supaya turunannya sah
        float ssao = depth < 1.0 ? calcSSAO(wetPos, aoN, v_texcoord0, v_projPos) : 1.0;
        float camDist = length(wetPos);
        if (fwidth(camDist) < 0.02 * camDist) {   // jangan merata-ratakan lintas tepi benda
            vec2 q = mod(floor(gl_FragCoord.xy), 2.0) - 0.5;
            ssao -= dFdx(ssao) * q.x;
            ssao -= dFdy(ssao) * q.y;
        }
        ambientLight *= clamp(ssao, 0.0, 1.0);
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

layout(location = 3) in vec2 v_projPos;
layout(location = 0) in vec2 v_texcoord0;
out vec4 fragData0;

#define SKY_MIE_SHADOW 0.75      // fix 288: porsi Mie langit yang bisa dibayangi awan / froxel (0 = mati)
#define SKY_MIE_FROXEL 0.35      // andil bayangan froxel (dekat) terhadap bayangan itu
#define AER_ON_CLOUD 0.0   // porsi aerosol / kabut yang tetap mengenai awan (0 = awan bersih, 1 = seperti fix 283)

// ---- fix 256: ground fog. Dari simulasi HTML; noise gabungan (value + Worley) di-bake ke atlas, 1 sampel per langkah ----
#define GFOG_ENABLED 1
#if GFOG_ENABLED
// ---- 4 pengatur utama ----
#define GFOG_DENSITY 0.007     // ketebalan (0.006 tipis, 0.02 tebal)
#define GFOG_MAX_OPACITY 0.55  // batas tutupan: dunia tidak pernah hilang di balik kabut
#define GFOG_CLEAR_DIST 64.0   // blok: di dekat pemain kabut masih bening, penuh mulai jarak ini
#define GFOG_SKY_MERGE 0.6     // fix 287: porsi minimum warna langit pada kabut tanah, juga di jarak dekat
#define GFOG_RISE 14.0         // fix 280: blok di atas muka laut yang masih berkepadatan penuh (naik = kabut lebih tinggi)
#define GFOG_BASE_Y (SEA_LEVEL_Y + GFOG_RISE)   // di bawah ini penuh, di atasnya menipis eksponensial
#define GFOG_TIME 0.3          // tambahan pagi / sore / malam (0 = sama sepanjang hari, 1 = seperti dulu)
#define GFOG_H_MORNING 6.0     // blok: tinggi skala saat matahari rendah / malam (lapisan inversi dangkal, pekat)
#define GFOG_H_NOON 28.0       // blok: siang, udara teraduk naik sehingga lapisan tinggi dan tipis
#define GFOG_H_RAIN 40.0
#define GFOG_COLUMN 8.0        // isi kolom air tetap: kepadatan = GFOG_DENSITY * COLUMN / H
#define GFOG_SKY_DIST 4000.0   // blok: jarak sinar langit
#define GFOG_VAR 0.8525        // 0 = rata, 1 = penuh variasi noise
#define GFOG_PERIOD 96.0       // blok: panjang ulang noise (besar = gumpalan besar)
#define GFOG_SPEED 1.0
#define GFOG_SUN 1.0
#define GFOG_AMB 0.6105
#define GFOG_G 0.65
#define GFOG_RAIN 0.015
#define GFOG_MAX_DIST 96.0    // blok: sampai sini dihitung bertahap (noise + bayangan), sisanya analitik
#define GFOG_STEPS 12
#define GFOG_SHADE 0.06        // sisa kabut di udara teduh
#define GFOG_LAYER 4           // layer noise di textures/rand.png

// noise 48^3 berulang: irisan 50x50 di atlas, 2 gather per sampel
float gfSlice(float k, vec2 c, vec2 f) {
    vec2 cell = vec2(mod(k, 10.0), floor(k / 10.0)) * 50.0;
    vec4 g = textureGather(s_CausticsTexture, vec3((cell + c + 2.0) / 512.0, float(GFOG_LAYER)), 0);
    return mix(mix(g.w, g.z, f.x), mix(g.x, g.y, f.x), f.y);
}
float gfNoise(vec3 q) {   // q dalam satuan periode
    vec3 p = fract(q) * 48.0 - 0.5;
    vec3 i = floor(p), f = p - i, c = mod(i, 48.0);
    return mix(gfSlice(c.z, c.xy, f.xy), gfSlice(mod(c.z + 1.0, 48.0), c.xy, f.xy), f.z);
}
// atmosfer eksponensial: rho(y) = exp(-max(y - GFOG_BASE_Y, 0) / H), tanpa batas atas
float gfProfile(float y, float H) { return exp(-max(y - GFOG_BASE_Y, 0.0) / H); }
float gfPrim(float h, float H) { return h < 0.0 ? h : H * (1.0 - exp(-h / H)); }
// integral tepat rho sepanjang sinar dari a sampai b
float gfColumn(float camY, float ry, float a, float b, float H) {
    float ha = camY - GFOG_BASE_Y + ry * a, hb = camY - GFOG_BASE_Y + ry * b;
    if (abs(hb - ha) < 0.05) return (b - a) * exp(-max(0.5 * (ha + hb), 0.0) / H);
    return (gfPrim(hb, H) - gfPrim(ha, H)) / ry;
}
float gfDensity(vec3 w, float h) {
    vec3 q = w + vec3(0.9, 0.0, 0.4) * clTime() * GFOG_SPEED;
    q.xz += 7.0 * sin(q.zx * 0.021);      // memecah pola berulang tanpa sampel tambahan
    q.y = q.y * 2.5 + sin((q.x + q.z) * 0.047) * 3.0;
    float n = gfNoise(q / GFOG_PERIOD);
    float lift = (1.0 - h) * 0.18;        // makin tinggi makin terkikis: puncak berserabut
    return h * mix(1.0, smoothstep(0.2 + lift, 0.8 + lift, n) * 2.0, GFOG_VAR);
}
vec3 groundFog(vec3 color, vec3 rd, float d, vec2 fragCoord) {
    float open = 1.0 - volIndoor();   // tidak ada kabut tanah di ruangan / gua
    if (open <= 0.0) return color;
    float camY = -WorldOrigin.y;
    float H = mix(mix(GFOG_H_MORNING, GFOG_H_NOON, smoothstep(0.05, 0.7, gLig.y)), GFOG_H_RAIN, gWet);
    float t1 = min(d, GFOG_MAX_DIST);
    bool moon = gLig.y < 0.0;
    vec3 ld = moon ? -gLig : gLig;
    vec3 sunC = 10.0 * skySunTrans(ld) * smoothstep(0.0, 0.1, ld.y) * (moon ? ATM_MOON_TINT * 0.024 : vec3(1.0)) * (1.0 - teduh());
    vec3 amb = (skyIrradiance(gLig) * INV_PI + vec3(0.003, 0.004, 0.007)) * GFOG_AMB * (1.0 - 0.45 * teduh());
    float phase = mix(atmHG(dot(rd, ld), GFOG_G), atmHG(dot(rd, ld), -0.15), 0.25);
    float k = (GFOG_DENSITY * mix(1.0, hazeTime(), GFOG_TIME) + GFOG_RAIN * gWet) * open * GFOG_COLUMN / H;
    float jit = volJitter(fragCoord, SubPixelOffset);

    float T = 1.0;
    vec3 L = vec3(0.0);
    for (int i = 0; i < GFOG_STEPS; i++) {
        float u = float(i) / float(GFOG_STEPS), v = float(i + 1) / float(GFOG_STEPS);
        float a = t1 * u * (0.3 + 0.7 * u), b = t1 * v * (0.3 + 0.7 * v);
        vec3 p = rd * mix(a, b, jit);
        vec3 w = p - WorldOrigin.xyz;
        float h = gfProfile(w.y, H);
        // noise memudar ke rata-rata sebelum bagian analitik, jadi tidak ada batas
        float full = mix(gfDensity(w, h), h, smoothstep(0.5, 1.0, length(p) / GFOG_MAX_DIST)) * k * smoothstep(0.2 * GFOG_CLEAR_DIST, GFOG_CLEAR_DIST, length(p));
        if (full * (b - a) < 0.001) continue;   // sela bening: bayangan tidak perlu dibaca
        float vis = volShadow(p);
        float s = full * mix(1.0, mix(GFOG_SHADE, 1.0, vis), smoothstep(0.02, 0.12, ld.y) * (1.0 - gWet));
        float od = full * H / max(ld.y, 0.12);
        vec3 S = sunC * GFOG_SUN * (vis * exp(-od) * phase + 0.3 * exp(-od * 0.25) / (4.0 * PI)) + amb;
        float st = exp(-s * (b - a));
        L += S * T * (1.0 - st);
        T *= st;
        if (T < 0.005) break;
    }
    // sisa jalur sampai benda / langit: integral analitik
    float jauh = 0.0;
    if (d > t1) {
        float od = k * H * gfProfile(camY + rd.y * t1, H) / max(ld.y, 0.12);
        vec3 S = sunC * GFOG_SUN * (exp(-od) * phase + 0.3 * exp(-od * 0.25) / (4.0 * PI)) + amb;
        float st = exp(-k * gfColumn(camY, rd.y, t1, d, H));
        jauh = T * (1.0 - st);
        L += S * jauh;
        T *= st;
    }
    float alpha = 1.0 - T;
    if (alpha <= 1e-4) return color;
    float capped = GFOG_MAX_OPACITY * (1.0 - exp(-alpha / GFOG_MAX_OPACITY));   // mendekati batas dengan halus
    vec3 kabut = atmRainFog(L, gWet) * SKY_BRIGHT / alpha;
    // kabut jauh mengambil warna langit di arah yang sama, supaya laut / bukit dan langit menyatu
    // fix 280: JANGAN jepit rd.y ke horizon. Azimut yang sama dengan elevasi tetap = pendar matahari jadi pilar sampai
    // ke bawah kaki (bertemu di titik gelap saat melihat lurus ke bawah). calcSkyColor sudah menangani bawah horizon.
    vec3 langit = calcSkyColor(rd);
    kabut = coldAir(kabut / SKY_BRIGHT, rd.y) * SKY_BRIGHT;   // fix 287
    kabut = mix(kabut, langit, max(clamp(jauh / alpha, 0.0, 1.0), GFOG_SKY_MERGE) * (1.0 - teduh()));
    return mix(color, kabut, capped);
}
#endif

bool waterBodyAt(vec2 uv) {
    return texture(s_SpecularLighting, uv).r < 1.0;
}

// blur bilateral 4x4 untuk RSM: jendela 4x4 memuat ke-16 pola sampel sekali. Bobot: sebidang dan searah.
vec3 rsmBlur(vec2 uv, vec3 P, vec3 N) {
    ivec2 size = textureSize(s_SpecularLighting, 0);
    ivec2 c = ivec2(uv * vec2(size));
    float tol = 0.08 + 0.01 * length(P);
    vec3 sum = vec3(0.0);
    float wsum = 0.0;
    for (int y = -2; y <= 1; y++) {
        for (int x = -2; x <= 1; x++) {
            ivec2 p = clamp(c + ivec2(x, y), ivec2(0), size - 1);
            vec2 tuv = (vec2(p) + 0.5) / vec2(size);
            float d = sampleDepth(s_SceneDepth, tuv);
            if (d >= 1.0) continue;
            vec3 Q = projToWorld(vec3(ssrUvToNdc(tuv), d), u_invViewProj);
            vec3 Nq = octToNdirSnorm(texture(s_Normal, tuv).rg);
            float w = (1.0 - smoothstep(tol, 3.0 * tol, abs(dot(Q - P, N)))) * pow(max(dot(N, Nq), 0.0), 4.0) + 1e-4;
            vec3 t = texelFetch(s_SpecularLighting, p, 0).rgb;
            if (t.r >= 1.0) sum += max(vec3(t.r - 1.0, t.g, t.b), vec3(0.0)) * w;
            wsum += w;
        }
    }
    return sum / max(wsum, 1e-4);
}

// ---- Refraction + blur of the bed seen through the water (the earlier shader, fix 82) -------------------------------------------------
#define REFRACT_TIME 0.70          // wave speed used for the refraction (1 = same as the surface); small = slow sway
#define REFRACT_STRENGTH 0.2275    // SEUS: refractAmount 0.125 x refractionAmount 1.82. Screen slide (uv) per unit of wave tilt, divided by the depth of the surface
#define REFRACT_DEPTH 1.0          // water depth (blocks) that gives the full slide; shallower water slides less
#define REFRACT_NEAR 1.0           // blocks: the depth divisor never goes below this
#define REFRACT_ABERR 0            // fix 160: 0 = satu sampel.  1 = SEUS chromatic aberration: R / G / B slide by 1.82 / 2.02 / 2.22 (3 fetches per tap)
#define REFRACT_ABERR_G 1.1099
#define REFRACT_ABERR_B 1.2198
#define REFRACT_BLUR 3.0           // 0 = tajam.  > 0 = blur 5 tap (piksel) pada kedalaman penuh
#define WATER_SEA_Y 62.9           // fix 246: tinggi laut, cadangan bila WaterDepth tidak terbaca (dari fix 65)
#define REFRACT_BLUR_DENSITY 0.4   // blur = REFRACT_BLUR * (1 - exp(-water path * this))
#define REFRACT_BELOW 0.4          // blocks below the surface over which the slide is let in (no cut at the waterline of a shore)
#define REFRACT_EDGE 0.05          // screen border (uv) over which the bend fades to nothing
#define REFRACT_SOFT 0.35           // 0 = all wave layers, 1 = only the big waves (smoother)

// Blur bawah air: gambar tajam dicampur dengan versi lembut yang lebar, makin jauh makin lebar (benda dekat / tangan tetap tajam)
#define UW_BLUR_RADIUS 0.009       // radius penuh, bagian dari tinggi layar (0 = mati)
#define UW_BLUR_MIX 0.70           // porsi gambar lembut dalam campuran (kecil = lebih tajam)
#define UW_BLUR_NEAR 1.0           // blok: sampai sejauh ini tajam
#define UW_BLUR_FAR 14.0           // blok: blur penuh mulai dari sini
#define UW_BLUR_TAPS 16

vec3 underwaterBlur(vec2 uv, vec3 sharp, float dist) {
    float k = smoothstep(UW_BLUR_NEAR, UW_BLUR_FAR, dist);
    vec2 res = vec2(textureSize(s_DiffuseLighting, 0));
    float radius = UW_BLUR_RADIUS * res.y * k;
    if (radius < 0.75) return sharp;
    vec3 sum = sharp;
    float wsum = 1.0;
    for (int i = 0; i < UW_BLUR_TAPS; i++) {   // spiral tetap (tanpa noise = tidak kedut)
        float r = sqrt((float(i) + 0.5) / float(UW_BLUR_TAPS));
        float a = float(i) * 2.39996323;
        vec2 tuv = clamp(uv + vec2(cos(a), sin(a)) * (r * radius) / res, vec2(0.002), vec2(0.998));
        vec3 c = max(san(textureLod(s_DiffuseLighting, tuv, 0.0).rgb), vec3(0.0));
        float w = exp(-1.5 * r * r);
        sum += c * w;
        wsum += w;
    }
    return mix(sharp, sum / wsum, UW_BLUR_MIX * k);
}

#define REFRACT_MAX 0.03           // geser maksimum (bagian layar), supaya tidak liar di dekat kamera
#define REFRACT_DEBUG 0            // 1 = dasar air dari atas diwarnai: hijau = air terdeteksi, makin merah makin besar geserannya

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

    // fix 220: di luar guard awan (CLOUD_ENABLED 0), supaya perbaikan bocor fix 218 benar-benar jalan
    float skyLight = float(texelFetch(s_EmissiveAmbientLinearRoughness, ivec2(gl_FragCoord.xy), 0).a & 0xFFu) / 255.0;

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
    int surfSrc = 0;   // 1 = WaterDepth, 2 = bidang laut, 3 = perkiraan
    if (!uwCam && wetGeo) {
        // fix 246: dulu tanpa WaterDepth = tanpa refraksi dan tanpa blur sama sekali. Sekarang ada cadangan.
        vec3 S = projToWorld(vec3(v_projPos, wdepthR), u_invViewProj);
        if (waterDepthValid(wdepthR, depth) && length(S) <= dist + 0.01) {
            surfSrc = 1;
        } else {
            float ySea = WATER_SEA_Y - WAVE_WORLD_SIGN * WorldOrigin.y;   // relatif kamera
            if (ySea < 0.0 && viewDir.y < -0.01 && worldPos.y < ySea + 0.5) {
                S = viewDir * min(ySea / viewDir.y, max(dist - 0.2, dist * 0.5));
                surfSrc = 2;
            } else {
                S = viewDir * max(dist - 1.0, dist * 0.5);              // danau / sungai: anggap air 1 blok
                surfSrc = 3;
            }
        }
        float surfDistOut = length(S);
        {
            vec2 uv0 = uv;
            float straightPath = max(dist - surfDistOut, 0.0);
            vec3 wn = waveNormalSoft(S.xz + WAVE_WORLD_SIGN * WorldOrigin.xz, waterTime() * REFRACT_TIME, REFRACT_SOFT);
            wn = normalize(mix(wn, vec3(0.0, 1.0, 0.0), smoothstep(WAVE_FADE_START, WAVE_FADE_END, surfDistOut)));
            vec2 tilt = (u_view * vec4(0.0, 1.0, 0.0, 0.0)).xy - (u_view * vec4(wn, 0.0)).xy;
            float surfLin = abs((u_view * vec4(S, 0.0)).z);
            float k = clamp(straightPath * REFRACT_DEPTH, 0.35, 1.0) * REFRACT_STRENGTH / max(surfLin, REFRACT_NEAR);
            float bendEdge = smoothstep(0.0, REFRACT_EDGE, min(min(uv0.x, 1.0 - uv0.x), min(uv0.y, 1.0 - uv0.y)));
            vec2 slide = ssrNdcToUv(tilt * (2.0 * k * bendEdge * REFRACT_AMOUNT)) - ssrNdcToUv(vec2(0.0));
            slide *= min(1.0, REFRACT_MAX / max(length(slide), 1e-6));
            // fix 247: sampel ditolak (benda di depan air) = coba geseran lebih kecil, jangan langsung nol (bercak kaku)
            vec2 uvR = uv0;
            float wR = 0.0;
            for (int t = 0; t < 3; t++) {
                vec2 cand = clamp(uv0 + slide * (t == 0 ? 1.0 : (t == 1 ? 0.5 : 0.2)), vec2(0.002), vec2(0.998));
                float sdR = sampleDepth(s_SceneDepth, cand);
                if (sdR < 1.0 && waterBodyAt(cand)
                    && length(projToWorld(vec3(ssrUvToNdc(cand), sdR), u_invViewProj)) > surfDistOut - 0.05) {
                    uvR = cand;
                    wR = 1.0;
                    break;
                }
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
        // RSM (hanya overworld, di luar badan air)
        if (!waterBody && isOverworld(FogSkyBlend.g)) {
            vec4 cm = texture(s_ColorMetalnessSubsurface, uv);
            vec3 rsm = rsmBlur(uv, worldPos, octToNdirSnorm(texture(s_Normal, uv).rg));
            outColor += rsm * toLinear(cm.rgb) * (1.0 - unpackMetalness(cm.a));
        }
        if (uwCam) outColor = underwaterBlur(colUv, outColor, dist);   // sebelum fog: fog tetap dihitung tajam per piksel
#if REFRACT_DEBUG
        if (surfSrc > 0) {   // hijau = WaterDepth, kuning = bidang laut, merah = perkiraan
            vec3 tint = surfSrc == 1 ? vec3(0.0, 1.0, 0.0) : (surfSrc == 2 ? vec3(1.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0));
            outColor = mix(outColor, tint, 0.5);
        }
#endif
    }

    if (uwWater) {
        float uwDepth = hasGeo ? abs((u_view * vec4(worldPos, 1.0)).z) : VolumeNearFar.y;
        float uwLen = hasGeo ? dist : VolumeNearFar.y;
        gWaterSunVis = froxelWaterSunVis(v_projPos * 0.5 + 0.5, uwDepth, uwLen);
        outColor = hasGeo ? waterFog(outColor, dist, viewDir) : waterFogColor(viewDir);
        gWaterSunVis = 1.0;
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

    vec4 volFog = vec4(0.0, 0.0, 0.0, 1.0);
#if VOL_DEBUG
    float dbgDark = gVolDark;
#endif
    // fix 204: serahkan kabut dekat ke froxel (hanya piksel yang memang dikomposit froxel di bawah)
    float hazeOwn = froxelData && !uwCam && !wetGeo && (hasGeo || VOL_ON_SKY == 1) && isOverworld(FogSkyBlend.g) ? volKeep : 0.0;
    gHazeOwnKm = VolumeNearFar.y / max(abs((u_view * vec4(viewDir, 0.0)).z), 0.2) * BLOCK_METERS * 0.001;

    float skyEdge = 0.0;
    vec3 skyMie = vec3(0.0);
    gSkyMie = vec3(0.0);
    if (uwWater) {
        // sudah diberi kabut air di atas
    } else if (!hasGeo) {
        gHazeOwn = hazeOwn;
        if (isOverworld(FogSkyBlend.g)) outColor = calcSkyOrFogColor(viewDir);
        else if (isNetherworld(FogSkyBlend.g)) outColor = netherFog(vec3(0.0), FogColor.rgb, viewDir, 1e6);
        else outColor = END_SKY_COLOR;
        gHazeOwn = 0.0;
        if (isOverworld(FogSkyBlend.g) && !isUnderwaterFog()) skyMie = gSkyMie;
    } else if (!waterBody) {
        if (isOverworld(FogSkyBlend.g)) {
            // fix 218: kabut analitik tidak tahu ada tembok. Pendar matahari hanya untuk udara terbuka (piksel dan kamera melihat langit).
            float openAir = 1.0;
            openAir = smoothstep(0.1, 0.7, skyLight) * (1.0 - volIndoor());
            gSunVis *= openAir * (froxelData ? mix(1.0, VOL_AERIAL_SUN, volKeep) : 1.0);
#if CLOUD_ENABLED
            gSunVis *= cloudSunTransmittance(vec3(0.0), gLig);
#endif
        }
        gRainFogOpen = smoothstep(0.1, 0.7, skyLight);
        gHazeOwn = hazeOwn;   // sesudah refleksi: refleksi tidak dikomposit froxel
        if (isOverworld(FogSkyBlend.g)) outColor = applyAerial(outColor, viewDir, dist);
        else if (isNetherworld(FogSkyBlend.g)) outColor = netherFog(outColor, FogColor.rgb, viewDir, dist);
        gRainFogOpen = 1.0;
        gSunVis = 1.0;
        if (isOverworld(FogSkyBlend.g)) {
            float edge = atmEdge(worldPos, FogAndDistanceControl.z);
            if (edge > 0.0) {
                outColor = mix(outColor, calcSkyColor(viewDir), edge);   // sama dengan piksel langit
                skyMie = gSkyMie * edge;
            }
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
        // fix 261: di bawah langit hujan warna dunia memudar ke kelabu (dari HTML)
        float kelabu = teduh() * (1.0 - smoothstep(500.0, 900.0, -WorldOrigin.y))
            * (hasGeo ? smoothstep(40.0, 260.0, dist) : 1.0);
        outColor = mix(outColor, vec3(luminance(outColor)) * 0.5, kelabu);
        // fix 288: Mie matahari dibayangi awan (jauh) dan froxel (dekat), SEBELUM awan digambar
        if (!uwCam && luminance(skyMie) > 0.03 * luminance(outColor)) {
            float lit = cloudAirLit(viewDir, gLig);
            if (froxelData) {
                vec4 f = froxelDry(v_projPos * 0.5 + 0.5, 1.0);
                float media = clamp(1.0 - san(f.a), 0.0, 1.0);
                if (media > 1e-4) lit *= mix(1.0, clamp(san(f.r) / media, 0.0, 1.0), SKY_MIE_FROXEL * volKeep);
            }
            vec3 lost = min(skyMie * (SKY_MIE_SHADOW * (1.0 - lit)), outColor);
            outColor -= lost;
            skyMie = max(skyMie - lost, vec3(0.0));
        }
        gCloudBackMie = uwCam ? vec3(0.0) : skyMie;
        vec3 under = outColor;
        outColor = applyClouds(outColor, vec3(0.0), viewDir, hasGeo && !edgeSky ? dist : 1e6,
            gl_FragCoord.xy, SubPixelOffset.xy, CLOUD_STEPS, CLOUD_LSTEPS);
        gCloudBackMie = vec3(0.0);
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
            float rayDepth = hasGeo ? abs((u_view * vec4(worldPos, 1.0)).z) : VolumeNearFar.y;
            outColor += froxelWaterRays(v_projPos * 0.5 + 0.5, rayDepth, viewDir);
            outColor = max(outColor, vec3(0.0));
        }
#if VOL_ENABLED
        // fix 284: awan jauh di atas lapisan aerosol / kabut tanah, jadi jangan ditimpa (jadi pudar seperti lukisan)
        vec3 beforeMedia = outColor;
        // fix 283: aerosol. Urutan dari belakang: bagian analitik jauh, lalu froxel di depannya
        if (!uwCam && !wetGeo) {
            vec3 aSky = calcSkyColor(viewDir);
            bool isSky = !hasGeo;
            bool useFroxel = froxelData && (hasGeo || VOL_ON_SKY == 1);
            float t0 = useFroxel ? VolumeNearFar.y / max(abs((u_view * vec4(viewDir, 0.0)).z), 0.2) : 0.0;
            vec4 farA = aerFar(viewDir, t0, isSky ? AER_MAX_DIST : dist, isSky, aSky);
            vec3 farColor = outColor * farA.a + farA.rgb;
            outColor = max(san(farColor), vec3(0.0));
            if (useFroxel) {
                float viewDepth = hasGeo ? abs((u_view * vec4(worldPos, 1.0)).z) : VolumeNearFar.y;
                float w = clamp((viewDepth - VolumeNearFar.x) / (VolumeNearFar.y - VolumeNearFar.x), 0.0, 1.0);
                vec4 fog = froxelDry(v_projPos * 0.5 + 0.5, linearToLogDepth(w));   // fix 181
                vec4 nearA = aerNear(fog, viewDir, isSky ? -1.0 : dist, aSky);
                vec4 dust = volDust(fog.b, viewDepth, viewDir);
                volFog = vec4((nearA.rgb * dust.a + dust.rgb) * volKeep, mix(1.0, nearA.a * dust.a, volKeep));
                outColor = outColor * volFog.a + volFog.rgb;
            }
        }
#endif
#if GFOG_ENABLED
        if (!uwCam) outColor = groundFog(outColor, viewDir, hasGeo ? mix(dist, GFOG_SKY_DIST, skyEdge) : GFOG_SKY_DIST, gl_FragCoord.xy);
#endif
#if CLOUD_ENABLED
        if (!uwCam) {
            float cover = (1.0 - clamp01(gCloudViewT)) * (1.0 - teduh());   // 1 = tertutup awan penuh
            outColor = mix(outColor, beforeMedia, cover * (1.0 - AER_ON_CLOUD));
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
