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
uniform vec4 RenderChunkFogAlpha;
uniform vec4 SunDir;
uniform vec4 SunColor;

SAMPLER2D(s_SceneDepth);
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

// ---- refraction + caustics (the terrain under the water is re-drawn here) ----
#define REFRACTION_ENABLED 0          // needs DiffuseLighting, which the vanilla DeferredWater pass does not bind
// DeferredWater blend state is set by the engine. 1 = it adds the colour as is (premultiplied), so the
// colour must be multiplied by alpha here; 0 = it multiplies by alpha itself. Test with WATER_DEBUG 6.
#define WATER_PREMULTIPLY 1
#define WATER_DEBUG 0                 // 1 = R: bed found, G: pixel accepted, B: final mask | 2 = fract(time * 0.5) as grey (flashes if the clock works)
                                      // 4 = caustic multiplier | 5 = reflected sky + clouds
                                      // 6 = blend test: red with alpha 0. Water turns red = WATER_PREMULTIPLY 1, no change = 0
                                      // 3 = R: WaterDepth is bound and valid, G: sea-plane fallback in use, B: refraction applied
#define CLOUD_HDR_MAX 24.0            // cap on the sky + cloud colour used by the water reflection / Snell window
#define REFRACT_STRENGTH 3.0          // 1 = physical, higher = stronger bend
#define REFRACT_MAX_THICK 12.0        // blocks: the refracted ray is not followed deeper than this (screen offset stays sane)
#define REFRACT_FRONT_MARGIN 0.4      // blocks: something this much nearer than the water at the refracted pixel = not water bed, rejected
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

vec2 uvToNdc(vec2 uv) {
    vec2 n = uv * 2.0 - 1.0;
#if !TRANSPILE_TARGET__GLSL
    n.y = -n.y;
#endif
    return n;
}

vec2 worldToUv(vec3 p) {
    vec4 c = u_viewProj * vec4(p, 1.0);
    vec2 uv = c.xy / c.w * 0.5 + 0.5;
#if !TRANSPILE_TARGET__GLSL
    uv.y = 1.0 - uv.y;
#endif
    return uv;
}

void main() {
    // Two depth buffers: the nearer one is the water surface, the farther one the bed under it
    // (whichever way round the engine fills them). Without water both are the same / the bed is far.
    float depthA = sampleDepth(s_SceneDepth, v_texcoord0);
    float depthB = depthA;   // WaterDepth is not bound in this pass
    // WaterDepth is only real if the engine bound it for this pass; unbound it reads a constant (0 or 1), or
    // it equals SceneDepth where there is no separate bed. Then there is only ONE depth to work with.
    bool wdOk = depthB > 1e-6 && depthB < 0.99999 && abs(depthA - depthB) > 1e-6;
    float ySurfRel = WATER_SURFACE_Y - WAVE_WORLD_SIGN * WorldOrigin.y;   // sea level, camera relative
    float depth = min(depthA, depthB);          // water surface
    float depthBed = max(depthA, depthB);       // bed
    vec3 worldPos = projToWorld(vec3(v_projPos, depth), u_invViewProj);
    bool fbBed = false;
    if (!wdOk) {
        // Fallback: the single depth. If that point lies under the sea level it is the bed, and the water
        // surface is where the view ray crosses the sea plane. (Only sea level water; WaterDepth handles the rest.)
        depth = depthA;
        depthBed = depthA;
        vec3 pOne = projToWorld(vec3(v_projPos, depthA), u_invViewProj);
        float dOne = length(pOne);
        vec3 vd = pOne / max(dOne, EPS_4);
        float tS = vd.y < -1e-3 ? ySurfRel / vd.y : -1.0;
        if (pOne.y < ySurfRel - 0.15 && tS > 0.0 && tS < dOne - 0.05) {
            worldPos = vd * tS;
            fbBed = true;
        } else {
            worldPos = pOne;
        }
    }
    float dbgBed = 0.0, dbgOk = 0.0, dbgV = 0.0;
    vec3 dbgCloud = vec3(0.0), dbgCau = vec3(0.0);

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

        // sky for rays that hit nothing, only where the water itself is open to the sky
        uvec4 water16 = texelFetch(s_EmissiveAmbientLinearRoughness, ivec2(
            v_texcoord0 * vec2(textureSize(s_EmissiveAmbientLinearRoughness, 0))), 0) & 0xFFFFu;
        float skyLight = float(water16.a & 0xFFu) / 255.0;
        float skyVisible = isOverworld(FogSkyBlend.g) ? smoothstep(0.5, 1.0, skyLight) : 0.0;
        vec3 skyRefl = calcAerialColor(R);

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

        alpha = mix(WATER_ALPHA, 1.0, fresnel);

#if REFRACTION_ENABLED
        // ---- refraction: follow the refracted view ray to the bed, redraw the bed from the lit scene ----
        // the nearer of the two depth buffers is the water surface, the farther one the bed
        float dFar = depthBed;
        vec3 bedPos0 = projToWorld(vec3(v_projPos, min(dFar, 0.999999)), u_invViewProj);
        float thick0 = length(bedPos0 - worldPos);
        float hasBed = (dFar < 0.99999 && thick0 > 0.05) ? 1.0 : 0.0;

        vec3 lightDirC = DirectionalLightSourceWorldSpaceDirection.xyz;
        float lightLenC = max(length(lightDirC), 1e-4);
        lightDirC /= lightLenC;
        vec3 rs = refract(-lightDirC, vec3(0.0, 1.0, 0.0), 1.0 / WATER_IOR);   // sun ray inside the water
        float rsY = min(rs.y, -0.15);

        // pixel footprint for the caustic fade, from the un-refracted bed point (derivatives: uniform flow)
        float uD0 = max(worldPos.y - bedPos0.y, 0.0);
        vec2 cu0 = bedPos0.xz + WAVE_WORLD_SIGN * WorldOrigin.xz - rs.xz / (-rsY) * uD0;
        float fw = min(max(length(dFdx(cu0)), length(dFdy(cu0))), 2.0);

        vec3 rdir = refract(viewDir, normal, 1.0 / WATER_IOR);
        // REFRACT_STRENGTH > 1 exaggerates the bend (real refraction of a near flat surface is subtle)
        vec3 hitP = worldPos + (viewDir + (rdir - viewDir) * REFRACT_STRENGTH) * min(thick0, REFRACT_MAX_THICK);
        vec2 ruv = worldToUv(hitP);
        vec2 edge = smoothstep(vec2(0.0), vec2(0.03), ruv) * (1.0 - smoothstep(vec2(0.97), vec2(1.0), ruv));
        vec2 ruvC = clamp(ruv, vec2(0.002), vec2(0.998));

        float dR = sampleDepth(s_SceneDepth, ruvC);
        float dRW = wdOk ? sampleDepth(s_WaterDepth, ruvC) : dR;
        float farR = max(dR, dRW);
        float nearR = min(dR, dRW);
        vec3 bedR = projToWorld(vec3(uvToNdc(ruvC), min(farR, 0.999999)), u_invViewProj);
        vec3 nearP = projToWorld(vec3(uvToNdc(ruvC), min(nearR, 0.999999)), u_invViewProj);
        // reject: no bed there (sky) or something stands in front of the water at that pixel (player, mob, shore)
        float okR = (farR < 0.99999 && length(nearP) > dist - REFRACT_FRONT_MARGIN) ? 1.0 : 0.0;
        // without WaterDepth the only test is "is that point under the sea level" (land / shore / objects are above it)
        if (!wdOk) okR = (farR < 0.99999 && bedR.y < ySurfRel - 0.1) ? 1.0 : 0.0;
        float v = hasBed * okR * edge.x * edge.y;
        dbgBed = hasBed; dbgOk = okR; dbgV = v;

        vec3 bedCol = texture(s_DiffuseLighting, ruvC).rgb;
        float thickR = length(bedR - worldPos);
        float uD = max(worldPos.y - bedR.y, 0.0);
        // The bed is lit through the water (light attenuation by depth) and seen through the water (fog along
        // the view path). Both are the SAME functions the under-water camera uses (lib/water_medium.glsl).
        vec3 litAtten = waterLightAtten(uD);

        // caustics on the bed, only where the sun reaches it
        float sunLit = 0.0;
        if (lightLenC > 0.5) {
            float lUp = smoothstep(0.0, 0.1, lightDirC.y);
            sunLit = lUp * calcDirectionalShadow(bedR, vec3(0.0, 1.0, 0.0), lightDirC, 1.0);
        }
        vec2 cu = bedR.xz + WAVE_WORLD_SIGN * WorldOrigin.xz - rs.xz / (-rsY) * uD;
        vec3 cau = waterCaustics(cu, waterTime(), fw);
        dbgCau = cau;
        vec3 cauMul = mix(vec3(1.0), cau, CAUSTIC_STRENGTH * CAUSTIC_DIRECT_SHARE * sunLit);

        // only blend where the refraction was accepted: mix(a, NaN, 0.0) would still be NaN
        if (v > 0.0) {
            vec3 seen = san(applyWaterFog(san(bedCol) * litAtten * cauMul, thickR, rdir));
            outColor = mix(outColor, seen, v);
            alpha = mix(alpha, 1.0, v);
        }
#endif
#if REFRACTION_ENABLED
        outColor = mix(outColor, reflection, fresnel);
#else
        outColor = reflection;      // alpha = fresnel, jadi dst*(1-F) + refleksi*F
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
        if (dot(normal, viewDir) > 0.0) normal = -normal;          // faces the camera (down)
        vec3 R = reflect(viewDir, normal);
        float nDotV = max(dot(normal, -viewDir), 1e-3);
        float fresnelUw = waterFresnelFromBelow(nDotV, WATER_IOR);

        vec3 reflection = waterFogColor(R);                        // miss: the medium
        vec2 hitUv;
        float hitDist;
        float confidence = clamp01(san(traceSSR(s_SceneDepth, s_Normal,
            worldPos + normal * (0.02 + dist * 0.002), R, hitUv, hitDist)));
        hitDist = san(hitDist);
        if (confidence > 0.0) {
            // lit scene at the hit, lit through the water like the rest of the bed, then fogged along the ray
            vec3 hitP = projToWorld(vec3(uvToNdc(hitUv), sampleDepth(s_SceneDepth, hitUv)), u_invViewProj);
            uint hitA = texelFetch(s_EmissiveAmbientLinearRoughness, ivec2(
                hitUv * vec2(textureSize(s_EmissiveAmbientLinearRoughness, 0))), 0).a;
            float hitD = (1.0 - float(hitA & 0xFFu) / 255.0) * WATER_SKY_BLOCKS;
            // re-light the hit from the G-buffer; no albedo there -> keep the water medium
            vec3 lit = san(shadeHit(hitUv, vec3(-1.0)));
            vec3 hitColor = lit.x < 0.0 ? reflection : san(applyAerial(lit * waterLightAtten(hitD), R, hitDist));
            reflection = mix(reflection, hitColor, confidence);
        }
        // ---- Snell window: inside the critical angle (~49 deg from straight up) the surface is transparent and you
        // see the whole sky squeezed into a circle: the view ray is refracted water -> air (the wave normal bends it, so
        // the edge of the circle wobbles). Outside the circle the surface is the mirror above (fresnelUw = 1).
        uvec4 uw16 = texelFetch(s_EmissiveAmbientLinearRoughness, ivec2(
            v_texcoord0 * vec2(textureSize(s_EmissiveAmbientLinearRoughness, 0))), 0) & 0xFFFFu;
        float uwSkyLight = float(uw16.a & 0xFFu) / 255.0;
        float windowVis = isOverworld(FogSkyBlend.g) ? smoothstep(0.5, 1.0, uwSkyLight) : 0.0;
        vec3 tdir = refract(viewDir, normal, WATER_IOR);
        vec3 windowSky = vec3(0.0);
        if (windowVis > 0.0 && fresnelUw < 0.999 && dot(tdir, tdir) > 0.5) {
            tdir = normalize(tdir);
            windowSky = calcOpenSkyColor(tdir);
#if CLOUD_ENABLED
            windowSky = applyClouds(windowSky, worldPos, tdir, 1e6, gl_FragCoord.xy, vec2(0.0),
                CLOUD_REFL_STEPS, CLOUD_REFL_LSTEPS);
            windowSky = clamp(san(windowSky), vec3(0.0), vec3(CLOUD_HDR_MAX));
#endif
        } else {
            windowVis = 0.0;
        }
        // where the sky is visible the surface becomes opaque (mirror + window); elsewhere it is the mirror only,
        // blended over what is behind it by the Fresnel term
        float alphaUw = mix(fresnelUw, 1.0, windowVis);
        outColor = (reflection * fresnelUw + windowSky * (1.0 - fresnelUw) * windowVis) / max(alphaUw, EPS_4);
        alpha = alphaUw;
    }

    // The glint is added on top of the alpha blended water: raise the alpha where it is bright and
    // divide, so the blend does not dim it by the water transparency.
    float specAlpha = clamp01(luminance(sunSpec) * 0.5);
    float alphaFinal = mix(alpha, 1.0, specAlpha);
    outColor = (outColor * alpha + sunSpec) / max(alphaFinal, EPS_4);
    alpha = alphaFinal;

    outColor = applyAerialFog(outColor, worldPos);

#if VOL_ENABLED
    // The water surface is blended over the finished scene and would hide its shafts: march them again up to
    // the surface, so open water gets the same rays as the terrain next to it.
    vec3 rayLd = DirectionalLightSourceWorldSpaceDirection.xyz;
    float rayLdLen = length(rayLd);
    if (isOverworld(FogSkyBlend.g) && rayLdLen > 0.5) {
        rayLd /= rayLdLen;
        float rayUp = smoothstep(0.0, 0.07, rayLd.y) * volCelestialFade(rayLd);
        if (rayUp > 0.0) {
            vec3 rayCol = v_absorbColor;
#if CLOUD_ENABLED
            if (!isUnderwaterFog()) {
                outColor += volLightColor(rayCol, viewDir, rayLd) * (rayUp * (1.0 - gWet))
                    * cloudShafts(viewDir, rayLd, gl_FragCoord.xy, vec2(0.0), dist);
            }
            rayCol *= cloudSunTransmittance(vec3(0.0), rayLd);
#endif
            if (!isUnderwaterFog()) {
                outColor += calcVolumetricRays(viewDir, dist, rayLd, rayCol,
                    rayUp * (1.0 - 0.7 * gWet), gl_FragCoord.xy, vec4(0.0));
            }
#if VOL_UW_ENABLED
            else {
                outColor += calcUnderwaterRays(viewDir, dist, rayLd, rayCol,
                    rayUp, gl_FragCoord.xy, vec4(0.0), waterTime());
            }
#endif
        }
    }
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
#elif WATER_DEBUG == 4
    fragColor = vec4(dbgCau * 0.5, 1.0);   // 4 = caustic multiplier only (x0.5): neutral = grey, magenta here = the caustic colour is the culprit
#elif WATER_DEBUG == 5
    fragColor = vec4(dbgCloud * 0.5, 1.0); // 5 = reflected sky + clouds only (x0.5): magenta here = the cloud colour is the culprit
#elif WATER_DEBUG == 1
    fragColor = vec4(dbgBed, dbgOk, dbgV, 1.0);
#elif WATER_DEBUG == 3
    fragColor = vec4(wdOk ? 1.0 : 0.0, fbBed ? 1.0 : 0.0, dbgV, 1.0);
#elif WATER_DEBUG == 2
    fragColor = vec4(vec3(fract(ViewPositionAndTime.w * 0.5)), 1.0);
#endif
}
#endif
#endif //SHADER_STAGE__FRAGMENT
