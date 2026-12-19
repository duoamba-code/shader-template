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

layout(location = 0) flat out vec3 v_scatterColor;
layout(location = 1) flat out vec3 v_absorbColor;
layout(location = 2) out vec2 v_texcoord0;
layout(location = 3) out vec2 v_projPos;

void main() {
    v_texcoord0 = a_texcoord0;
    v_projPos = a_position.xy * 2.0 - 1.0;
    vec3 absorbColor, scatterColor;
    calcBaseLighting(SunDir.xyz, MoonDir.xyz, SunColor.r, absorbColor, scatterColor);
    v_absorbColor = absorbColor;
    v_scatterColor = scatterColor;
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
#include "lib/direct_light.glsl"
#include "lib/clouds.glsl"
#include "lib/water_caustics.glsl"
#include "lib/volumetric_rays.glsl"
#include "lib/water_waves.glsl"

// Flat water tint. Replace with your own water shading.
#define WATER_TINT vec3(0.02, 0.07, 0.14)
#define WATER_ALPHA 0.0       // warna badan air datang dari fog di pass akhir

// ---- water BRDF (flat surface for now; roughness is what the waves will drive later) ----
#define WATER_ROUGHNESS 0.14          // perceptual roughness of the surface (lobe width of reflection + glint)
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
#define UW_WAVE_PLANE_Y_W WATER_SURFACE_Y   // same as UW_WAVE_PLANE_Y of the final pass
#define UW_SURFACE_DROP_W 1.0         // same as SNELL_SURFACE_DROP of the final pass
#define UW_TERRAIN_MIRROR 0.85        // mirror share over terrain seen through the surface from below (0 = never mirror terrain)
#define UW_RIPPLE 2.5                 // ripple contrast of the mirror seen from below (0 = off)
#define CLOUD_HDR_MAX 24.0            // cap on the sky + cloud colour used by the water reflection / Snell window
// absorption / scattering / in-scatter light: lib/water_medium.glsl (shared with the under-water fog, so both sides match)

layout(location = 0) flat in vec3 v_scatterColor;
layout(location = 1) flat in vec3 v_absorbColor;
layout(location = 2) in vec2 v_texcoord0;
layout(location = 3) in vec2 v_projPos;

out vec4 fragColor;

// This pass has no lit scene colour, so the reflected block is lit again from the G-buffer
// (albedo, normal, lightmap, sun shadow map), the same data plain36 unpacks. No point lights.
vec3 shadeHit(vec2 uv, vec3 fallback) {
    vec4 data = texelFetch(s_ColorMetalnessSubsurface,
        ivec2(uv * vec2(textureSize(s_ColorMetalnessSubsurface, 0))), 0);
    if (dot(data.rgb, data.rgb) < 1e-5) return fallback;

    uvec4 data16 = texelFetch(s_EmissiveAmbientLinearRoughness, ivec2(
        uv * vec2(textureSize(s_EmissiveAmbientLinearRoughness, 0))), 0) & 0xFFFFu;
    float skyLight = float(data16.a & 0xFFu) / 255.0;
    vec3 blockLight = vec3(data16.g >> 8, data16.g & 0xFFu, data16.b >> 8) / 255.0
        * (float(data16.b & 0xFFu) / 255.0);
    float emissive = float(data16.r & 0xFFu) / 255.0;

    vec3 albedo = toLinear(data.rgb) * (1.0 - unpackMetalness(data.a));
    vec3 n = octToNdirSnorm(texelFetch(s_Normal,
        ivec2(uv * vec2(textureSize(s_Normal, 0))), 0).rg);
    vec3 lightDir = DirectionalLightSourceWorldSpaceDirection.xyz;

    // position of the reflected surface, for the shadow map
    vec3 ndc = vec3(uv * 2.0 - 1.0, sampleDepth(s_SceneDepth, uv));
#if !TRANSPILE_TARGET__GLSL
    ndc.y = -ndc.y;
#endif
    vec3 hitPos = projToWorld(ndc, u_invViewProj);

    float NdL = clamp01(dot(n, lightDir));
    float shadow = NdL > 0.0 ? calcDirectionalShadow(hitPos, n, lightDir, skyLight) : 0.0;

    vec3 sun = v_absorbColor * NdL * shadow;
    vec3 sky = v_scatterColor * SKY_AMBIENT_MULTIPLIER * skyLight * skyLight * mix(0.55, 1.0, n.y * 0.5 + 0.5);
    return albedo * (sun + sky + blockLight + emissive * EMISSIVE_MATERIAL_INTENSITY);
}

void main() {
    // SceneDepth is the bed under the water. The surface has its own depth in WaterDepth: the position of this pixel is
    // the surface itself, wherever it is (sea, cave pool, mountain lake, waterfall).
    float depth = sampleDepth(s_SceneDepth, v_texcoord0);
    float wdepth = sampleDepth(s_WaterDepth, v_texcoord0);
    bool wdOk = WATER_DEPTH_ENABLED != 0 && waterDepthValid(wdepth, depth);
    vec3 worldPos = projToWorld(vec3(v_projPos, wdOk ? wdepth : depth), u_invViewProj);
    bool seaFallback = false;
    if (!wdOk) {
        // fallback when the buffer is not valid: a point under sea level is the bed, the surface is the sea plane
        float ySurfRel = WATER_SURFACE_Y - WAVE_WORLD_SIGN * WorldOrigin.y;   // sea level, camera relative
        float dOne = length(worldPos);
        vec3 vd = worldPos / max(dOne, EPS_4);
        float tS = vd.y < -1e-3 ? ySurfRel / vd.y : -1.0;
        if (worldPos.y < ySurfRel - 0.15 && tS > 0.0 && tS < dOne - 0.05) {
            worldPos = vd * tS;
            seaFallback = true;
        }
    }
    vec3 dbgCloud = vec3(0.0);

    float dist = length(worldPos);
    vec3 viewDir = worldPos / max(dist, EPS_4);
    initAtmosphere();

    vec3 outColor = WATER_TINT * luminance(v_absorbColor * 0.2 + v_scatterColor);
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
        vec3 skyRefl = skyVisible > 0.0 ? calcAerialColor(R) : vec3(0.0);

        vec2 hitUv;
        float hitDist;
        float confidence = clamp01(san(traceSSR(s_SceneDepth, s_Normal,
            worldPos + normal * (0.02 + dist * 0.002), R, hitUv, hitDist)));
        hitDist = san(hitDist);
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
            vec3 hitColor = san(shadeHit(hitUv, reflection));
            hitColor = san(applyAerial(hitColor, R, hitDist));
            reflection = mix(reflection, hitColor, confidence);
        }

        outColor = reflection;      // alpha = fresnel, so dst * (1 - F) + reflection * F
        alpha = fresnel;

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
        // The G-buffer normal is only a surface normal where the surface itself was drawn (real WaterDepth) or on open sky;
        // anywhere else (terrain behind the surface, texel not written -> flat = a mirror that never moves) take the animated wave normal.
        if (dryAbove || (!wdOk && !(abs(normal.y) > 0.5 && depth >= 1.0))) {
            float camY = WAVE_WORLD_SIGN * WorldOrigin.y;
            float tWave = max(UW_WAVE_PLANE_Y_W - UW_SURFACE_DROP_W - camY, 1.0) / max(abs(viewDir.y), 0.03);
            vec3 surfW = viewDir * min(tWave, 400.0);
            vec3 wn = waveNormal(surfW.xz + WAVE_WORLD_SIGN * WorldOrigin.xz, ViewPositionAndTime.w);
            normal = normalize(mix(wn, vec3(0.0, 1.0, 0.0), smoothstep(WAVE_FADE_START, WAVE_FADE_END, tWave)));
        }
        normal = normalize(vec3(normal.x * UW_WAVE_GAIN, normal.y, normal.z * UW_WAVE_GAIN));
        if (dot(normal, viewDir) > 0.0) normal = -normal;          // faces the camera (down)
        vec3 R = reflect(viewDir, normal);
        float nDotV = max(dot(normal, -viewDir), 1e-3);
        float fresnelUw = waterFresnelFromBelow(nDotV, WATER_IOR);

        vec3 reflection = waterFogColor(R);                        // miss: the medium
        vec2 hitUv = vec2(0.0);
        float hitDist = 0.0;
        float confidence = dryAbove ? 0.0 : clamp01(san(traceSSR(s_SceneDepth, s_Normal,
            worldPos + normal * (0.02 + dist * 0.002), R, hitUv, hitDist)));
        hitDist = san(hitDist);
        if (confidence > 0.0) {
            // lit scene at the hit, lit through the water like the rest of the bed, then fogged along the ray
            vec3 hitP = projToWorld(vec3(ssrUvToNdc(hitUv), sampleDepth(s_SceneDepth, hitUv)), u_invViewProj);
            uint hitA = texelFetch(s_EmissiveAmbientLinearRoughness, ivec2(
                hitUv * vec2(textureSize(s_EmissiveAmbientLinearRoughness, 0))), 0).a;
            float hitD = (1.0 - float(hitA & 0xFFu) / 255.0) * WATER_SKY_BLOCKS;
            // re-light the hit from the G-buffer; no albedo there -> keep the water medium
            vec3 lit = san(shadeHit(hitUv, vec3(-1.0)));
            vec3 hitColor = lit.x < 0.0 ? reflection : san(applyAerial(lit * waterLightAtten(hitD), R, hitDist));
            reflection = mix(reflection, hitColor, confidence);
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
