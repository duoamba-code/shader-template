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
#define UW_CAMERA_UNIFORM 1
#define WATER_EYE_UNIFORM 1
uniform vec4 SunDir;
uniform vec4 MoonDir;
uniform vec4 SunColor;
uniform vec4 FogSkyBlend;
uniform vec4 DirectionalLightSourceWorldSpaceDirection;

SAMPLER2D(s_SceneDepth);
SAMPLER2D(s_WaterDepth);
SAMPLER2D(s_PreviousFrameAverageLuminance);
SAMPLER2D(s_Normal);
SAMPLER2D(s_ColorMetalnessSubsurface);
USAMPLER2D(s_EmissiveAmbientLinearRoughness);

#define ATMOS_TEXTURE 1
#include "lib/common.glsl"
#include "lib/space_transf.glsl"
#include "lib/sky_view.glsl"
#include "lib/materials.glsl"
#define SSR_STEPS 24         // here the march only answers "does the mirror ray hit the scene?" (mask of the clouds): fewer steps than the SSR pass
#define SSR_REFINE_STEPS 3
#include "lib/ssr.glsl"
#include "lib/clouds.glsl"
#include "lib/volumetric_rays.glsl"
uniform vec4 VolumeDimensions;
uniform vec4 VolumeNearFar;
uniform vec4 VolumeScatteringEnabledAndPointLightVolumetricsEnabled;
SAMPLER2DARRAY(s_ScatteringBuffer);
#include "lib/froxel_utils.glsl"
#include "lib/water_light.glsl"
#include "lib/pbr.glsl"

// kilau matahari / bulan di air (GGX memanjang), dibatasi shadow map + awan seperti Mirai
#define WATER_GLINT_STRENGTH 1.0   // 0 = mati
#define WATER_GLINT_ROUGH 0.22     // kecil = titik tajam, besar = jalur lebar
#define WATER_GLINT_MAX 20.0

layout(location = 0) in vec2 v_texcoord0;
layout(location = 1) in vec2 v_projPos;

out vec4 fragColor;

#define WATER_NEAR_DARK 0.55      // terang badan air tepat di dekat pemain (1 = tidak digelapkan)
#define WATER_NEAR_LO 4.0         // blok
#define WATER_NEAR_HI 48.0
#define WATER_SHADE_MIN 0.10      // fix 152: share of the body colour left where the sky light is 0
#define WATER_SHADE_LO 0.25       // sky light (0..1) below which the water is fully in the shade
#define WATER_SHADE_HI 0.90       // ... and from which it is fully lit
#define WATER_CLOUD_SSR_MASK 1    // fix 116: 1 = no clouds where the mirror ray hits the scene (the SSR reflection of trees / shore is NOT painted over by clouds). 0 = old
#define WATER_CLOUD_HIT_LO 0.05   // march confidence below this = no hit, above HI = clear hit
#define WATER_CLOUD_HIT_HI 0.35
#define WATER_CLOUD_REFL_Y0 0.04  // fix 105: reflected ray elevation where the cloud layer starts to show on the water
#define WATER_CLOUD_REFL_Y1 0.30  // ... and where it is full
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
    bool froxelOn = VOL_ENABLED == 1 && VolumeScatteringEnabledAndPointLightVolumetricsEnabled.x != 0.0
        && VolumeDimensions.z > 1.0 && textureSize(s_ScatteringBuffer, 0).x > 1;
    float volKeep = froxelOn ? 1.0 - smoothstep(0.01, max(VOL_RAIN_FADE_END, 0.02), 1.0 - clamp01(SunColor.r)) : 0.0;

    float alpha;
    if (isUnderwaterFog())
        gWaterSunVis = froxelWaterSunVis(v_projPos * 0.5 + 0.5, abs((u_view * vec4(pos, 1.0)).z), dist);
    vec3 color = waterFogColor(isUnderwaterFog() ? dir : vec3(0.0, 0.0, 1.0));
    float rayLen = dist;

    if (isUnderwaterFog()) {
        vec3 n = octToNdirSnorm(texture(s_Normal, v_texcoord0).rg);
        alpha = clamp01(waterWindowAlpha(n, dir));   // fix 102: no Fresnel floor on geometry that is not the water surface (the final pass already fogged it)
        color *= alpha;
#if UW_MIRROR_IN_SPECULAR
        // water surface pixel (same test as DeferredIndirectSpecular): only dim what is behind it, the colour is already in the frame
        if (all(lessThan(texture(s_ColorMetalnessSubsurface, v_texcoord0), vec4(EPS_4)))) {
            // fix 104: order of the passes is DeferredWater -> SSR -> DeferredIndirectSpecular (additive). So this pass only decides how much of what is behind survives
            //   result = dst * (1 - A) + C,   A = a + (1 - a) * k,   C = (1 - a) * k * fog
            // a = mirror weight (Snell / Fresnel); the mirror itself (SSR, or the water colour in the mirrored direction) is added by DeferredIndirectSpecular * a.
            // k = haze of the water between camera and surface on the window (the sky seen through it).
            float a = min(clamp01(waterSurfaceAlpha(n, dir, dist)), UW_ALPHA_CAP);
            float k = waterWindowHaze(dist);
            alpha = a + (1.0 - a) * k;
            color = waterFogColor(dir) * ((1.0 - a) * k);
            // fix 259: gelapkan yang terlihat menembus permukaan pada lereng gelombang (alpha naik, warna tetap)
            vec3 wn = dot(n, dir) > 0.0 ? -n : n;
            float tiltDark = smoothstep(0.0, 0.15, clamp(dir.y, 0.0, 1.0) - max(dot(wn, -dir), 1e-3));
            alpha = 1.0 - (1.0 - alpha) * (1.0 - UW_SHADE_WINDOW * tiltDark * exp(-dist * 0.05));
#if UW_SURF_DEBUG
            alpha = 1.0;
            color = vec3(0.0);   // only the debug grey of DeferredIndirectSpecular is visible on the surface
#endif
        }
#endif
    } else {
        alpha = WATER_SURFACE_ALPHA;
        rayLen = 4.0;
        if (hasBed) {
            rayLen = distance(projToWorld(vec3(v_projPos, depth), u_invViewProj), pos);
            alpha = min(mix(WATER_SURFACE_ALPHA, 1.0, 1.0 - luminance(waterTransmittance(rayLen))), WATER_ALPHA_MAX);
        }
        // fix 152: the body colour of the water seen from above came from the sun / sky of the CAMERA and ignored where the water is: in the shade of a roof / trees /
        // an overhang it stayed bright blue, while diving there the water is dark. The sky light of the water pixel (the same value that already hides the sky reflection)
        // dims it. WATER_SHADE_MIN = what is left in the deepest shade (cave).
        float skyLmBody = float(texelFetch(s_EmissiveAmbientLinearRoughness, ivec2(gl_FragCoord.xy), 0).a & 0xFFu) / 255.0;
        color *= mix(WATER_SHADE_MIN, 1.0, smoothstep(WATER_SHADE_LO, WATER_SHADE_HI, skyLmBody));
        if (isOverworld(FogSkyBlend.g)) {
            gHazeOwn = volKeep;
            gHazeOwnKm = VolumeNearFar.y / max(abs((u_view * vec4(dir, 0.0)).z), 0.2) * BLOCK_METERS * 0.001;
            color = applyAerial(color, dir, dist);
            gHazeOwn = 0.0;
        }
        color *= alpha;

        // fix 104: from above, A = F + (1 - F) * alpha: the stronger the Fresnel reflection, the less of the water body / bed shows. The reflection itself
        // (SSR where it hit, otherwise the sky) is added by DeferredIndirectSpecular * F, AFTER the SSR pass (SSRTexture does not exist yet in this pass).
        // Here only the cloud layer is added (positive part over the sky, weighted by F); the probe / sky has no clouds.
        vec3 n = octToNdirSnorm(texture(s_Normal, v_texcoord0).rg);
        if (dot(n, dir) > 0.0) n = -n;    // fix 106: face the CAMERA (n.y < 0 flipped the near-horizontal normal of a water column side away from the camera: F = 1 = black)
        vec3 R = reflect(dir, n);
        gWaterDist = dist;
        float F = waterReflFresnel(n, dir);
        // badan air dekat pemain digelapkan (termasuk dasar yang tembus), memudar menurut jarak
        float nearDark = mix(1.0, WATER_NEAR_DARK, 1.0 - smoothstep(WATER_NEAR_LO, WATER_NEAR_HI, dist));
        // only the water surface itself reflects (same test as DeferredIndirectSpecular: G-buffer colour is all zero)
        if (!all(lessThan(texture(s_ColorMetalnessSubsurface, v_texcoord0), vec4(EPS_4)))) F = 0.0;
        float skyLm = float(texelFetch(s_EmissiveAmbientLinearRoughness, ivec2(gl_FragCoord.xy), 0).a & 0xFFu) / 255.0;
        float reflVis = waterReflVis(R, skyLm);
        if (all(lessThan(texture(s_ColorMetalnessSubsurface, v_texcoord0), vec4(EPS_4)))) {
            color *= nearDark;
            alpha = 1.0 - (1.0 - alpha) * nearDark;
        }
        color *= (1.0 - F);
#if CLOUD_ENABLED
        if (F * reflVis > 0.0 && isOverworld(FogSkyBlend.g)) {
            vec3 sky = calcAerialColor(R);
            vec3 withClouds = applyClouds(sky, pos, R, 1e6, gl_FragCoord.xy, vec2(0.0), CLOUD_REFL_STEPS, CLOUD_REFL_LSTEPS);
            // clouds are high in the sky; a ray that leaves near the horizon is where the SSR hits (trees, shore): do not paint clouds over those hits
            float cloudW = F * reflVis * smoothstep(WATER_CLOUD_REFL_Y0, WATER_CLOUD_REFL_Y1, R.y);
#if WATER_CLOUD_SSR_MASK
            // This pass runs BEFORE the SSR pass (SSRTexture does not exist yet), and the clouds were added on top of whatever the SSR then drew: beige cloud shapes
            // over the reflection of the trees. The same question is asked here with a short march of the scene depth: where the mirror ray hits something, the
            // reflection is that object (SSR), not the sky, so no clouds there.
            if (cloudW > 0.0) {
                vec2 hitUvC;
                float hitDistC;
                cloudW *= 1.0 - smoothstep(WATER_CLOUD_HIT_LO, WATER_CLOUD_HIT_HI,
                    clamp01(traceSSR(s_SceneDepth, s_Normal, pos + n * 0.03, R, hitUvC, hitDistC)));
            }
#endif
            color += max(withClouds - sky, vec3(0.0)) * cloudW;
        }
#endif
        // fix 190: specular matahari = BRDF x shadow map x awan. F > 0 hanya pada permukaan air.
        if (F > 0.0 && isOverworld(FogSkyBlend.g)) {
            vec3 sunC, ambC;
            calcBaseLighting(SunDir.xyz, -SunDir.xyz, SunColor.r, sunC, ambC);
            vec3 L = gLig.y > 0.0 ? gLig : -gLig;
            float stretch = mix(3.0, 1.0, smoothstep(0.0, 0.5, L.y));
            vec3 glint = specularGGXStretched(n, -dir, L, WATER_GLINT_ROUGH, vec3(0.02),
                    stretch, 0.015, 0.5, WATER_GLINT_MAX)
                * sunC * (WATER_GLINT_STRENGTH * linearstep(0.85, 1.0, skyLm) * smoothstep(0.0, 0.05, L.y));
            if (max(glint.r, max(glint.g, glint.b)) > 0.002) {
                glint *= calcShadowMap(pos, vec3(0.0, 1.0, 0.0)).r;
#if CLOUD_ENABLED
                glint *= cloudSunTransmittance(pos, L);
#endif
                color += glint;
            }
        }
        alpha = F + (1.0 - F) * alpha;
        if (isOverworld(FogSkyBlend.g)) {
            float edge = atmEdge(pos, FogAndDistanceControl.z);
            if (edge > 0.0) {
                color = mix(color, calcSkyColor(dir), edge);
                alpha = mix(alpha, 1.0, edge);
            }
        }
    }

    // vol light dari froxel, seperti Mirai. Dari atas: hamburan UDARA sampai permukaan. Menyelam: berkas air (pass akhir sudah
    // menambahkannya, di sini hanya dikembalikan bagian yang tertutup blending = x alpha).
    if (isOverworld(FogSkyBlend.g)) {
        float surfDepth = abs((u_view * vec4(pos, 1.0)).z);
        if (isUnderwaterFog()) {
            color += froxelWaterRays(v_projPos * 0.5 + 0.5, surfDepth, dir) * alpha;
        } else if (volKeep > 0.0) {
            vec4 air = froxelAir(v_projPos * 0.5 + 0.5, surfDepth, dir, dist, volKeep);
            color = color * air.a + air.rgb;
            alpha = 1.0 - (1.0 - alpha) * air.a;
        }
    }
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
