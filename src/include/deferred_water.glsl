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
uniform vec4 SunDir;
uniform vec4 MoonDir;
uniform vec4 SunColor;

#include "lib/lighting.glsl"

in vec3 a_position;
in vec2 a_texcoord0;

layout(location = 0) flat out vec3 v_absorbColor;
layout(location = 1) out vec2 v_texcoord0;
layout(location = 2) out vec2 v_projPos;

void main() {
    v_texcoord0 = a_texcoord0;
    v_projPos = a_position.xy * 2.0 - 1.0;
    vec3 absorbColor, scatterColor;
    calcBaseLighting(SunDir.xyz, MoonDir.xyz, SunColor.r, absorbColor, scatterColor);
    v_absorbColor = absorbColor;   // fix 93: the scatter colour is not an output any more (nothing in the fragment shader depends on it, the link failed)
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
uniform vec4 CameraLightIntensity;   // engine: light at the camera (same value as the final pass)
uniform vec4 CameraIsUnderwater;   // already in the vanilla material (Mirai uses it the same way)
#define UW_CAMERA_UNIFORM 1
uniform vec4 RenderChunkFogAlpha;
uniform vec4 SunDir;
uniform vec4 SunColor;

SAMPLER2D(s_SceneDepth);
SAMPLER2D(s_WaterDepth);
SAMPLER2D(s_PreviousFrameAverageLuminance);
SAMPLER2D(s_ColorMetalnessSubsurface);
SAMPLER2D(s_Normal);
#define WATER_PASS_SSR 0   // 0 = Mirai: the SSR reflection of the water surface is added by DeferredIndirectSpecular, 1 = read s_SSRTexture here
#if WATER_PASS_SSR
SAMPLER2D(s_SSRTexture);
#endif
USAMPLER2D(s_EmissiveAmbientLinearRoughness);
uniform vec4 FogSkyBlend;
uniform vec4 AmbientLightParams;
uniform vec4 DirectionalLightSourceWorldSpaceDirection;
uniform vec4 MoonDir;

#include "lib/common.glsl"
#include "lib/space_transf.glsl"
#include "lib/fog.glsl"
#include "lib/materials.glsl"
#include "lib/ssr.glsl"
#include "lib/ssr_sample.glsl"
#include "lib/direct_light.glsl"
#include "lib/clouds.glsl"
#include "lib/water_caustics.glsl"
#include "lib/volumetric_rays.glsl"
#include "lib/water_waves.glsl"
#include "lib/water_surface_y.glsl"

// Flat water tint. Replace with your own water shading.
#define WATER_TINT vec3(0.02, 0.07, 0.14)
#define WATER_ALPHA 0.0       // warna badan air datang dari fog di pass akhir

// ---- water BRDF (flat surface for now; roughness is what the waves will drive later) ----
#define WATER_ROUGHNESS 0.09          // perceptual roughness of the surface (lobe width of reflection + glint)
#define WATER_SUN_RADIUS 0.08         // angular radius of the sun / moon for the glint (round disc, not a needle)
#define WATER_GLINT_STRETCH 4.0       // how much longer than wide the glint becomes when the sun is low (and the view is grazing)
#define WATER_GLINT_STRETCH_ELEV 0.65 // sun height (sin of elevation) at and above which the glint is round
#define WATER_GLINT_KEEP 0.6          // 0 = longer glint gets dimmer, 1 = keeps its peak brightness
#define WATER_SPEC_MAX 14.0           // cap of the glint (HDR; the bloom takes the rest)
#define WATER_SPEC_INTENSITY 1.0
// Reflection strength of the surface seen from above: a stronger Fresnel than the physical F0 = 0.02.
#define WATER_REFL_MAX 0.65           // ceiling of the reflection seen from above
#define WATER_FRESNEL_F0 0.02         // base reflectance looking straight down (physical water: 0.02)
#define WATER_FRESNEL_GAIN 1.0        // multiplier on the whole curve (1.0 = plain split-sum BRDF with the F0 above)
#define WATER_SIDE_REFL 0.3           // share of the reflection kept on non-horizontal water faces (1 = off)

// DeferredWater blend state is set by the engine. 1 = it adds the colour as is (premultiplied), so the
// colour must be multiplied by alpha here; 0 = it multiplies by alpha itself. Test with WATER_DEBUG 6.
#define WATER_PREMULTIPLY 1
#define WATER_DEBUG 0                 // 3 = surface depth source: R WaterDepth ok, G sea plane fallback | 2 = fract(time * 0.5) as grey (flashes if the clock works) | 5 = reflected sky + clouds
                                      // 6 = blend test: red with alpha 0. Water turns red = WATER_PREMULTIPLY 1, no change = 0
#define UW_DRY_DEPTH_W 10.0           // blocks (sky light): terrain above the camera with more sky light than this is above the water (the final pass uses the mask for the same decision, Mirai). Low sky light = a cave roof / hull under water: no surface over it
#define UW_TERRAIN_MIRROR 0.85        // mirror share over terrain seen through the surface from below (0 = never mirror terrain)
#define UW_RIPPLE 2.5                 // ripple contrast of the mirror seen from below (0 = off)
#define CLOUD_HDR_MAX 24.0            // cap on the sky + cloud colour used by the water reflection / Snell window
// absorption / scattering / in-scatter light: lib/water_medium.glsl (shared with the under-water fog, so both sides match)

layout(location = 0) flat in vec3 v_absorbColor;
layout(location = 1) in vec2 v_texcoord0;
layout(location = 2) in vec2 v_projPos;

out vec4 fragColor;

void main() {
#if WATER_MIRAI_EXACT
    if (isOverworld(FogSkyBlend.g)) {
        // ======== Mirai (WATER_SURFACE_PASS), exactly: specular glint, air fog, clouds, alpha 0.5 (from below: smoothstep of the refracted normal) ========
        float depthW = sampleDepth(s_SceneDepth, v_texcoord0);
        vec3 worldPosW = projToWorld(vec3(v_projPos, depthW), u_invViewProj);
        float distW = length(worldPosW);
        vec3 dirW = worldPosW / max(distW, EPS_4);
        initAtmosphere();

        vec3 normalW = octToNdirSnorm(texture(s_Normal, v_texcoord0).rg);
        vec3 outW = vec3(0.0);
        vec3 lightW = DirectionalLightSourceWorldSpaceDirection.xyz;
        float lenW = length(lightW);
        if (lenW > 0.5) {
            lightW /= lenW;
            float lightUpW = smoothstep(0.0, 0.2, lightW.y);
            if (lightUpW > 0.0) {
                float shadowW = calcDirectionalShadow(worldPosW, normalW, lightW, 1.0);
                float nDotVW = max(dot(normalW, -dirW), 1e-3);
                float lowSunW = pow(1.0 - clamp01(lightW.y / WATER_GLINT_STRETCH_ELEV), 1.5);
                float grazeW = 1.0 - smoothstep(0.2, 0.7, nDotVW);
                float stretchW = 1.0 + (WATER_GLINT_STRETCH - 1.0) * lowSunW * grazeW;
                outW = v_absorbColor * shadowW * lightUpW * WATER_SPEC_INTENSITY
                    * specularGGXStretched(normalW, -dirW, lightW, WATER_ROUGHNESS, WATER_MIRAI_F0,
                        stretchW, WATER_SUN_RADIUS, WATER_GLINT_KEEP, WATER_SPEC_MAX);
                outW = clamp(san(outW), vec3(0.0), vec3(WATER_SPEC_MAX));
            }
        }

        float alphaW = WATER_ABOVE_ALPHA;
        if (CameraIsUnderwater.r > 0.0) {
            alphaW = smoothstep(1.0, 0.0, dot(normalW, refract(dirW, -normalW, 1.333)) * exp(-distW * 0.15));
#if WATER_ALPHA_COMP
            alphaW = min(alphaW, WATER_UW_ALPHA_MAX);   // the indirect specular pass divides by (1 - this alpha) on the same pixels: the SSR survives the overlay
#endif
        } else {
            g_airOnly = true;
            outW = applyAerial(outW, dirW, distW);
            g_airOnly = false;
        }

#if CLOUD_ENABLED
        outW = applyClouds(outW, vec3(0.0), dirW, distW, gl_FragCoord.xy, vec2(0.0), CLOUD_STEPS, CLOUD_LSTEPS);
#endif
#if VOL_ENABLED
        if (CameraIsUnderwater.r <= 0.0)
            outW += volSceneRays(dirW, distW, distW, v_absorbColor, 1.0, gl_FragCoord.xy, vec4(0.0));
#endif
        outW = preExposeLighting(outW, texture(s_PreviousFrameAverageLuminance, vec2(0.5)).r);
        fragColor = vec4(san(outW), clamp01(san(alphaW)));   // not premultiplied: as Mirai
        return;
    }
#endif
    float exposure = texture(s_PreviousFrameAverageLuminance, vec2(0.5)).r;

    // SceneDepth is the bed under the water. The surface has its own depth in WaterDepth: the position of this pixel is
    // the surface itself, wherever it is (sea, cave pool, mountain lake, waterfall).
    float depth = sampleDepth(s_SceneDepth, v_texcoord0);
    float wdepth = sampleDepth(s_WaterDepth, v_texcoord0);
    bool wdOk = WATER_DEPTH_ENABLED != 0 && waterDepthValid(wdepth, depth);
    if (wdOk && !isUnderwaterFog()) {
        // world space test (the depth pre-filter is coarse far away): a surface texel BEHIND the bed point is not this pixel's surface
        float lenBed = length(projToWorld(vec3(v_projPos, depth), u_invViewProj));
        float lenSurf = length(projToWorld(vec3(v_projPos, wdepth), u_invViewProj));
        if (lenSurf > lenBed + WATER_SURF_TOL_ABS + WATER_SURF_TOL_REL * lenBed) wdOk = false;
    }
    vec3 worldPos = projToWorld(vec3(v_projPos, wdOk ? wdepth : depth), u_invViewProj);
    bool seaFallback = false;   // fix 89: no fallback surface any more
    vec3 dbgCloud = vec3(0.0);

    float dist = length(worldPos);
    vec3 viewDir = worldPos / max(dist, EPS_4);
    initAtmosphere();
    g_uwEye = clamp(CameraLightIntensity.y, UW_EYE_MIN, 1.0);   // light at the camera under water (SEUS eye brightness)

    vec3 outColor = WATER_TINT * luminance(v_absorbColor * 0.2);
    float alpha = WATER_ALPHA;

    vec3 sunSpec = vec3(0.0);

    if (!isUnderwaterFog()) {
        vec3 normal = octToNdirSnorm(texture(s_Normal, v_texcoord0).rg);
        if (dot(normal, viewDir) > 0.0) normal = -normal;
        vec3 R = reflect(viewDir, normal);
        float nDotV = max(dot(normal, -viewDir), 1e-3);

        // Reflection weight: split-sum environment BRDF (Fresnel x roughness x geometry) instead of
        // plain Schlick, so the reflection of the sky / scene follows the same BRDF as the sun glint.
        float fresnel = clamp01(san(envBRDFApprox(vec3(WATER_FRESNEL_F0), WATER_ROUGHNESS, nDotV).g * WATER_FRESNEL_GAIN));
        fresnel = min(fresnel, WATER_REFL_MAX);
        // Faces of the water that are not horizontal (waterfalls, the side of a pool next to a bank): seen at a grazing angle
        // their Fresnel is huge and they became pale glass sheets with straight edges laid over the scene. They keep only a
        // share of the reflection; the scene behind them already carries the water (fog + refraction, final pass).
        fresnel *= mix(WATER_SIDE_REFL, 1.0, smoothstep(0.25, 0.75, abs(normal.y)));

        // sky for rays that hit nothing, only where the water itself is open to the sky
        uvec4 water16 = texelFetch(s_EmissiveAmbientLinearRoughness, ivec2(
            v_texcoord0 * vec2(textureSize(s_EmissiveAmbientLinearRoughness, 0))), 0) & 0xFFFFu;
        float skyLight = float(water16.a & 0xFFu) / 255.0;
        float skyVisible = isOverworld(FogSkyBlend.g) ? smoothstep(0.5, 1.0, skyLight) : 0.0;
        // Open water with nothing under it (depth = far plane): the G-buffer holds no sky light there (it belongs to a bed that does not exist),
        // so the sky + cloud reflection was switched off exactly where there is no terrain. Open to the sky by definition.
        bool openWater = depth >= 1.0;
        if (openWater) skyVisible = isOverworld(FogSkyBlend.g) ? smoothstep(-0.06, 0.03, R.y) : 0.0;
        vec3 skyRefl = skyVisible > 0.0 ? calcAerialColor(R) : vec3(0.0);

        // Reflected scene: traced once by the ScreenSpaceReflections material from this same surface (WaterDepth + wave normal).
        #if WATER_PASS_SSR
        vec4 ssr = sampleSSR(s_SSRTexture, v_texcoord0, exposure);
#else
        vec4 ssr = vec4(0.0);
#endif
        float confidence = ssr.a;
#if CLOUD_ENABLED
        // clouds only where the ray did not hit the scene (a mountain in the reflection hides them)
        if (skyVisible > 0.0 && confidence < 0.999) {
            skyRefl = applyClouds(skyRefl, worldPos, R, 1e6, gl_FragCoord.xy, vec2(0.0),
                CLOUD_REFL_STEPS, CLOUD_REFL_LSTEPS);
            skyRefl = clamp(skyRefl, vec3(0.0), vec3(CLOUD_HDR_MAX));
        }
#endif
        skyRefl = san(skyRefl);
        dbgCloud = skyRefl;
        vec3 reflection = mix(outColor, skyRefl, skyVisible);

        if (confidence > 0.0) {
            reflection = mix(reflection, san(ssr.rgb), confidence);   // previous frame colour: already lit and fogged
        }

#if WATER_MIRROR_FINAL
        // The final pass mirrors every pixel that has a valid WaterDepth texel under the camera. A water pixel that does not (open water without
        // a bed, a texel the engine did not write) got NO mirror at all: the reflection existed only over terrain. This pass covers those itself
        // (alpha = Fresnel, over the frame), so the mirror is on the whole surface.
        // Fix 86: EXACTLY the pixels the final pass calls wdReal (valid WaterDepth in front of the bed): no height / ray direction test here. A pixel where the two passes
        // disagreed got both mirrors (the sky reflection of this pass over the SSR of the final pass) or neither.
        // Sea fallback pixels (no WaterDepth): the final pass only refracts / fogs them, this pass draws their mirror.
        bool finalMirrors = wdOk;   // fix 87: the final pass draws the mirror (SSR) for the plane of the fallback too: the SSR of the water over a bed without WaterDepth came back
        if (finalMirrors) {
            outColor = vec3(0.0);   // the final pass already mixed the mirror (SSR + sky + clouds) into the frame
            alpha = 0.0;
        } else {
            outColor = reflection;
            alpha = fresnel;
        }
#else
        outColor = reflection;      // alpha = fresnel, so dst * (1 - F) + reflection * F
        alpha = fresnel;
#endif

        // Direct sun / moon: Cook-Torrance with a stretched GGX lobe + the real shadow map.
        vec3 lightDir = DirectionalLightSourceWorldSpaceDirection.xyz;
        float lightLen = length(lightDir);
        if (lightLen > 0.5) {
            lightDir /= lightLen;
            float lightUp = smoothstep(0.0, 0.06, lightDir.y);
            if (lightUp > 0.0 && skyLight > 0.0) {
                float shadow = calcDirectionalShadow(worldPos, normal, lightDir, skyLight);
                // low sun -> long glint (not a small one): the stretch grows as the sun goes down
                float lowSun = pow(1.0 - clamp01(lightDir.y / WATER_GLINT_STRETCH_ELEV), 1.5);
                // only where the view is grazing: looking steeply down at the water the glint stays round, so the
                // streak does not run all the way to your feet
                float graze = 1.0 - smoothstep(0.2, 0.7, nDotV);
                float stretch = 1.0 + (WATER_GLINT_STRETCH - 1.0) * lowSun * graze;
                sunSpec = v_absorbColor * shadow * lightUp * WATER_SPEC_INTENSITY
                    * specularGGXStretched(normal, -viewDir, lightDir, WATER_ROUGHNESS, WATER_F0,
                        stretch, WATER_SUN_RADIUS, WATER_GLINT_KEEP, WATER_SPEC_MAX);
                sunSpec = clamp(san(sunSpec), vec3(0.0), vec3(WATER_SPEC_MAX));
            }
        }
    }

    if (isUnderwaterFog()) {
        // ---- the water surface seen from BELOW (camera inside the water) ----
        // Mirror (total internal reflection beyond the critical angle) of the underwater scene: screen space
        // reflections of the bed / objects, the water medium itself where the ray hits nothing.
        vec3 normal = octToNdirSnorm(texture(s_Normal, v_texcoord0).rg);
        // Terrain above the water (nothing of the surface in this pixel's G-buffer): the sky light says it is dry, so the surface is in
        // FRONT of it. Its mirror is full (outside the window), the trace is not started from the terrain, and the normal is the animated wave
        // normal on the world-fixed plane (the same lookup as the final pass), not the wall's own normal (that made the patches).
        bool dryAbove = false;
        if (depth < 1.0 && !wdOk && viewDir.y > 0.03) {
            uint sa = texelFetch(s_EmissiveAmbientLinearRoughness, ivec2(gl_FragCoord.xy), 0).a;
            dryAbove = (1.0 - float(sa & 0xFFu) / 255.0) * WATER_SKY_BLOCKS < UW_DRY_DEPTH_W;
        }
        // Fix 91, Mirai: the normal of the surface is the one the water SURFACE pass wrote at this pixel (G-buffer, real mesh position, fixed in the world).
        // It is only a surface normal on open sky (the window / total reflection zone); behind it there is terrain, whose normal is not the water: flat there.
        {
            vec3 gn = normal;
            normal = (depth >= 1.0 && abs(gn.y) > UW_SURF_NORMAL_MIN) ? normalize(vec3(gn.x, abs(gn.y), gn.z)) : vec3(0.0, 1.0, 0.0);
        }
        normal = normalize(vec3(normal.x * UW_WAVE_GAIN, normal.y, normal.z * UW_WAVE_GAIN));
        if (dot(normal, viewDir) > 0.0) normal = -normal;          // faces the camera (down)
        vec3 R = reflect(viewDir, normal);
        float nDotV = max(dot(normal, -viewDir), 1e-3);
        float fresnelUw = waterFresnelFromBelow(nDotV, WATER_IOR);

        vec3 reflection = waterFogColor(R);                        // miss: the medium
        // The SSR buffer only holds a mirror for a REAL water surface (valid WaterDepth): there the ray started at the surface with
        // the wave normal. Where the surface is not known (!wdOk) the buffer pixel belongs to the terrain behind it: no mirror trace.
        #if WATER_PASS_SSR
        vec4 ssr = sampleSSR(s_SSRTexture, v_texcoord0, exposure);
#else
        vec4 ssr = vec4(0.0);
#endif
        float confidence = (dryAbove || !wdOk) ? 0.0 : ssr.a;
        if (confidence > 0.0) {
            // previous frame colour at the hit (already lit and fogged under water)
            reflection = mix(reflection, san(ssr.rgb), confidence);
        }
        // bright / dark ripples on the mirror: tilt of the wave against the flat surface
        float ripple = nDotV - clamp01(viewDir.y);
        reflection *= clamp(1.0 + ripple * UW_RIPPLE, 0.6, 1.8);
        // Snell window: the sky AND the scene above are already in the frame behind this surface (drawn by the
        // final pass), so only the mirror part is blended on top: alpha = Fresnel (1 outside the critical angle).
        outColor = reflection;
        alpha = fresnelUw;
        // The surface has no depth of its own: where terrain (a wall, the bed) is behind it, SceneDepth is that terrain and the
        // reflected ray starts at the terrain, not at the surface. Total reflection (alpha = 1) would then paint the flat water
        // colour over the terrain wherever the trace misses, with a hard edge where the surface meets it (it follows the
        // camera depth). There the mirror is only blended in as far as the trace found something; otherwise the scene
        // (terrain + fog from the final pass) stays visible.
        // (with a valid WaterDepth the trace starts at the real surface, so the mirror is exact and stays full)
        if (depth < 1.0 && !wdOk && !dryAbove) alpha *= UW_TERRAIN_MIRROR * confidence;
#if UW_MIRROR_FINAL
        // open sky window / total reflection zone: the final pass already mixed the mirror (SSR + medium, Fresnel from below) into the frame
        if (depth >= 1.0 && viewDir.y > UW_WINDOW_MIN_Y) {
            outColor = vec3(0.0);
            alpha = 0.0;
        }
#endif
    }

    // The glint is added on top of the alpha blended water: raise the alpha where it is bright and
    // divide, so the blend does not dim it by the water transparency.
    float specAlpha = clamp01(luminance(sunSpec) * 0.5);
    float alphaFinal = mix(alpha, 1.0, specAlpha);
    outColor = (outColor * alpha + sunSpec) / max(alphaFinal, EPS_4);
    alpha = alphaFinal;

    outColor = applyAerialFog(outColor, worldPos);

#if VOL_ENABLED
    // The water surface is blended over the finished scene and would hide its shafts: march them again up to the
    // surface, so open water gets the same rays as the terrain next to it. From below only where the mirror shows
    // (alpha ~ 0 = the Snell window: the final pass already marched that part).
    if (!(isUnderwaterFog() && alpha < 0.03))
        outColor += volSceneRays(viewDir, dist, dist, v_absorbColor, 1.0, gl_FragCoord.xy, vec4(0.0));
#endif

    outColor = preExposeLighting(outColor,
        texture(s_PreviousFrameAverageLuminance, vec2(0.5)).r);

    outColor = san(outColor);          // NaN / Inf guard, per channel
    alpha = clamp01(san(alpha));       // a NaN alpha poisons the blend (it was not guarded before)
#if WATER_PREMULTIPLY
    outColor *= alpha;
#endif
    fragColor = vec4(outColor, alpha);
#if WATER_DEBUG == 6
    fragColor = vec4(1.0, 0.0, 0.0, 0.0);
#elif WATER_DEBUG == 3
    // R = WaterDepth valid (real surface) | G = sea plane fallback used | B = the scene behind has geometry
    fragColor = vec4(wdOk ? 1.0 : 0.0, seaFallback ? 1.0 : 0.0, depth < 1.0 ? 1.0 : 0.0, 1.0);
#elif WATER_DEBUG == 2
    fragColor = vec4(vec3(fract(ViewPositionAndTime.w * 0.5)), 1.0);
#endif
}
#endif
#endif //SHADER_STAGE__FRAGMENT
