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
uniform vec4 FogColor;
uniform vec4 FogAndDistanceControl;
uniform vec4 RenderChunkFogAlpha;
uniform vec4 CameraIsUnderwater;
uniform vec4 ViewportScale;
#define UW_CAMERA_UNIFORM 1
#define WATER_EYE_UNIFORM 1
uniform vec4 SunDir;
uniform vec4 MoonDir;
uniform vec4 SunColor;
uniform vec4 FogSkyBlend;
uniform vec4 DirectionalLightSourceWorldSpaceDirection;

SAMPLER2D(s_SceneDepth);
SAMPLER2D(s_WaterDepth);
SAMPLER2D(s_SSRTexture);
SAMPLER2D(s_PreviousFrameAverageLuminance);
SAMPLER2D(s_Normal);
USAMPLER2D(s_EmissiveAmbientLinearRoughness);

#include "lib/common.glsl"
#include "lib/space_transf.glsl"
#include "lib/fog.glsl"
#include "lib/materials.glsl"
#include "lib/clouds.glsl"
#include "lib/volumetric_rays.glsl"
#include "lib/water_light.glsl"

layout(location = 0) in vec2 v_texcoord0;
layout(location = 1) in vec2 v_projPos;

out vec4 fragColor;

#define WATER_SURFACE_ALPHA 0.5   // Mirai: opacity air dilihat dari luar
#define WATER_ALPHA_MAX 0.5       // fix 94: = WATER_SURFACE_ALPHA. The reflection (SSR + probe, DeferredIndirectSpecular) is in the scene when this pass draws over it with
                                  // (1 - alpha); DeferredIndirectSpecular puts back exactly 1 / (1 - 0.5) (INDIRECT_WATER_BOOST 2.0), so the reflection is the SAME at every depth,
                                  // fully clear. With a higher max the deep water kept only 35 % of it (the half-hearted intensity). The darkening of the bed with depth is
                                  // WaterExtinction's job.
#define UW_CLEAR_MIRROR 1         // fix 94: the water surface seen from below = Fresnel of water -> air (exact, 1 beyond the critical angle) x a clear mirror of the SSR texture;
                                  // where SSR has no hit, the colour of the water in the reflected direction. 0 = the old Snell alpha (fades with distance, fog only).
#define UW_WINDOW_FADE 0.0        // > 0: the surface seen from below turns into mirror with distance (1 - exp(-d * this)); 0 = physical, the window stays a window
#define WATER_SURF_F0 0.02             // Fresnel dasar air (dari atas)
#define WATER_REFL_STRENGTH 1.0   // kekuatan refleksi langit + awan (kode shader sebelumnya)
#define WATER_DEBUG 0             // 1 = warnai semua piksel yang digambar pass ini (ungu)
#define WATER_WAVE_DEBUG 0        // 1 = tampilkan normal gelombang (rgb = n * 0.5 + 0.5): gelombang terlihat tanpa refleksi

void main() {
    float depth = sampleDepth(s_SceneDepth, v_texcoord0);
    float wdepth = sampleDepth(s_WaterDepth, v_texcoord0);
    // permukaan = depth terdekat (SceneDepth di pass ini bisa permukaan atau dasar)
    bool hasBed = wdepth > 0.01 && wdepth < depth;
    vec3 pos = projToWorld(vec3(v_projPos, hasBed ? wdepth : depth), u_invViewProj);
    float dist = length(pos);
    vec3 dir = pos / max(dist, EPS_4);
    initAtmosphere();

    float alpha;
    vec3 color = waterFogColor(isUnderwaterFog() ? dir : vec3(0.0, 0.0, 1.0));
    float rayLen = dist;

    if (isUnderwaterFog()) {
        vec3 n = octToNdirSnorm(texture(s_Normal, v_texcoord0).rg);
#if UW_CLEAR_MIRROR
        if (dot(n, dir) > 0.0) n = -n;                               // faces the camera
        float F = waterFresnelBelow(n, dir);
        F = mix(F, 1.0, 1.0 - exp(-dist * UW_WINDOW_FADE));
        // the mirror: what the SSR pass found in the reflected direction (last frame's colour at the hit, already fogged by the water in front of it) ...
        vec2 ssrScale = (ViewportScale.x > 0.0 && ViewportScale.y > 0.0) ? ViewportScale.xy : vec2(1.0);
        vec4 ssr = texture(s_SSRTexture, v_texcoord0 * ssrScale);
        float conf = clamp01(san(ssr.a));
        // (bilinear mixes hits with misses: divide the weight of the hits out again so a half hit pixel keeps the colour of the hit)
        vec3 hitCol = unExposeLighting(max(san(ssr.rgb), vec3(0.0)) / max(conf, 1e-3),
            texture(s_PreviousFrameAverageLuminance, vec2(0.5)).r);
        // ... and where nothing was hit, the water itself in that direction (not a darker, fainter version of it)
        vec3 mirror = mix(waterFogColor(reflect(dir, n)), hitCol, conf);
        alpha = F;
        color = mirror * F;
#else
        alpha = clamp01(waterSurfaceAlpha(n, dir, dist));
        color *= alpha;
#endif
    } else {
        alpha = WATER_SURFACE_ALPHA;
        rayLen = 4.0;
        if (hasBed) {
            rayLen = distance(projToWorld(vec3(v_projPos, depth), u_invViewProj), pos);
            alpha = min(mix(WATER_SURFACE_ALPHA, 1.0, 1.0 - luminance(waterTransmittance(rayLen))), WATER_ALPHA_MAX);
        }
        color = applyAerial(color, dir, dist) * alpha;

        // Refleksi langit + awan permukaan air (kode shader sebelumnya): langit atmosfer + awan asli di arah pantulan dari normal gelombang
        // (water_prepass.glsl), Fresnel Schlick, hanya kalau terbuka ke langit (sky light) dan sinar pantul ke atas.
        vec3 n = octToNdirSnorm(texture(s_Normal, v_texcoord0).rg);
        if (n.y < 0.0) n = -n;
        vec3 R = reflect(dir, n);
        float nDotV = clamp01(dot(n, -dir));
        float F = WATER_SURF_F0 + (1.0 - WATER_SURF_F0) * pow(1.0 - nDotV, 5.0);
        float skyLm = float(texelFetch(s_EmissiveAmbientLinearRoughness, ivec2(gl_FragCoord.xy), 0).a & 0xFFu) / 255.0;
        float reflVis = smoothstep(-0.02, 0.12, R.y) * smoothstep(0.5, 1.0, skyLm);
        if (reflVis > 0.0) {
            // Sky + SSR of the surface come from DeferredIndirectSpecular (probe + SSR, Mirai) and are already in the scene. The probe has no clouds:
            // only the cloud layer of the earlier shader is added here (positive part = what the clouds add over the sky).
            vec3 sky = calcAerialColor(R);
            vec3 refl = sky;
#if CLOUD_ENABLED
            if (isOverworld(FogSkyBlend.g))
                refl = applyClouds(sky, pos, R, 1e6, gl_FragCoord.xy, vec2(0.0), CLOUD_REFL_STEPS, CLOUD_REFL_LSTEPS);
#endif
            color += max(refl - sky, vec3(0.0)) * (F * reflVis * WATER_REFL_STRENGTH);
        }
    }

    // Under water the final pass already adds the shafts to EVERY pixel (water surface seen from below included): adding them here as well doubled them.
    if (!isUnderwaterFog()) color += waterRays(pos, dir, rayLen, gl_FragCoord.xy, vec4(0.0));
    color = preExposeLighting(color, texture(s_PreviousFrameAverageLuminance, vec2(0.5)).r);
    fragColor = vec4(san(color), alpha);
#if WATER_WAVE_DEBUG
    fragColor = vec4(octToNdirSnorm(texture(s_Normal, v_texcoord0).rg) * 0.5 + 0.5, 1.0);
#endif
#if WATER_DEBUG == 1
    fragColor = vec4(0.5, 0.0, 0.5, 0.5);
#endif
}
#endif
#endif //SHADER_STAGE__FRAGMENT
