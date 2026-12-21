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
uniform vec4 CameraLightIntensity;   // engine: light at the camera (smoothed by the engine). Mirai: wFogModulator = luminance(absorb) * CameraLightIntensity.y
uniform vec4 CameraIsUnderwater;   // camera state from the engine (same as Mirai); used by isUnderwaterFog()
#define UW_CAMERA_UNIFORM 1
uniform vec4 RenderChunkFogAlpha;
uniform vec4 SunDir;
uniform vec4 MoonDir;
uniform vec4 SunColor;
uniform vec4 DirectionalLightSourceWorldSpaceDirection;
uniform vec4 SubPixelOffset;

SAMPLER2D(s_SceneDepth);
SAMPLER2D(s_WaterDepth);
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
#include "lib/water_surface_y.glsl"

#define UW_OUTSIDE_FOG 1
// Fix 72: the water leg of what is seen through the surface from outside uses the extinction of Mirai (water_extinction.glsl, the engine
// WaterExtinction pass): T = exp(-WATER_EXTINCTION_COEFFICIENTS * distance(water surface, what is behind it)), the straight distance along
// the view ray. This pack's own medium (WATER_SIGMA_T ~ 0.1 per block) is 3 to 7 times clearer, so at a flat angle, where that distance is
// 10 - 20 blocks, a plant under the far sea still showed through. The in-scatter of the medium (the water colour) is unchanged.
#define WATER_MIRAI_EXTINCTION 1            // 0 = pack medium only (fix 70 look)
#define WATER_EXTINCTION_COEFFICIENTS vec3(0.85, 0.28, 0.2)   // per block, Mirai / game
#define WATER_EXTINCTION_SCALE 1.0          // 1 = Mirai; < 1 clearer water
// Fix 74: full alpha water seen from OUTSIDE. The water leg used to be the difference of two depth buffer distances (bed - surface). Far away that
// difference falls under the depth precision and reads 0: the bed (a kelp stalk, an island wall) kept all its colour and only the air haze
// and the sky mirror lay over it, so it showed through as a pale cut-out. Now the leg is the larger of: that difference, the straight distance
// down to the bed (depth / -ray.y, flat surface, the way Mirai's extinction measures it) and a floor that grows with the distance of the surface.
// Beyond WATER_HIDE_START the bed is replaced by the open water colour (the colour of water that has nothing behind it): same pixel, same Fresnel.
#define WATER_FULL_ALPHA 1
#define WATER_PATH_MIN_SIN 0.03     // smallest -ray.y of the vertical path (flatter rays are clamped, WATER_PATH_MAX caps the result)
#define WATER_PATH_MAX 400.0        // blocks
#define WATER_FAR_START 24.0        // blocks to the surface from where the water leg gets a floor ...
#define WATER_FAR_RATE 0.30         // ... of this many blocks of water per block of distance (0.3: 100 blocks away = 23 blocks of water)
#define WATER_HIDE_START 60.0       // blocks to the surface: the bed starts to be replaced by the open water colour ...
#define WATER_HIDE_END 120.0        // ... and is gone here (nothing seen through, full alpha)
#define WATER_HIDE_START_FRAC 0.30  // the hide distances are also capped by a share of the render distance (FogAndDistanceControl.z, else the fog end):
#define WATER_HIDE_END_FRAC 0.65    // the bed must be gone BEFORE the edge of the loaded terrain, or that edge is a visible ring on the sea (fix 75)
#define WATER_DEPTH_OPACITY 0.35    // water cover that grows with the depth of what is seen (1 - exp(-0.5 * depth)): deep water is never glass
// water mirror (WATER_MIRROR_FINAL): same look as the water pass had
#define WM_F0 0.03   // reflection looking straight down (physical water 0.02). Was 0.2: even a straight down view was 20% mirror
#define WM_POW 5.0   // power of (1 - N.V): 5 = Schlick. Was 3: the reflection reached 40 - 65% at 10 - 20 degrees above the water, i.e. nearly a mirror at mid distance
#define WM_GAIN 1.0             // multiplier on the whole curve
#define WM_MAX 0.95   // ceiling of the reflection
#define WM_SKY_EDGE 0.03        // a missed ray shows the sky from R.y = -0.06 (nothing) to this height (full): far water, whose ray is nearly level, is full sky
// Calm reflection normal: the ripples of the small wave layers throw the reflected ray in a different direction every pixel (aliasing = the
// noisy, unclear SSR). The reflection ray only keeps this share of the wave tilt, less so far away; the Fresnel uses the same normal.
#define WM_CALM 0.45
#define WM_CALM_FAR 0.2
#define WM_CALM_NEAR_DIST 8.0   // blocks: full WM_CALM up to here, then fades to WM_CALM_FAR
#define WM_CALM_FAR_DIST 70.0
// Fix 67: the reflection ray of horizontal water.
// The wave tilt is large against a grazing view (3 degrees up at 80 blocks, waves tilt 5-10 degrees): about a third of the rays pointed
// INTO the water, hit the bed / the submerged side of an island / kelp and the mirror showed the underwater scene, with the steps of
// the bed terraces (white / cyan stair bands) and pillars under the islands. Now:
//  1. the normal of the mirror is the SOFT wave (only the big layers, WM_SOFT) and its tilt shrinks with the grazing angle (WM_GRAZE_CALM),
//  2. a ray that still points down is bounced up again by the surface (y = |y|) and never flatter than WM_MIN_ELEV,
//  3. a hit that lies at or below the water level is not a reflection: it is dropped and the ray shows the sky.
#define WM_SOFT 0.85            // 0 = all four wave layers, 1 = only the two big ones (same helper as the refraction)
#define WM_GRAZE_LO 0.03        // -pixelRay.y at and below which the tilt is WM_GRAZE_CALM
#define WM_GRAZE_HI 0.35        // -pixelRay.y at and above which the full calm tilt is used
#define WM_GRAZE_CALM 0.15      // share of the tilt that stays at a flat grazing view (1 = no grazing damping)
#define WM_MIN_ELEV 0.015       // flattest reflected ray (y of the unit vector) on horizontal water
#define WM_HIT_BELOW 0.25       // blocks: a hit this far under the surface (or deeper) is rejected
#define WM_HIT_SOFT 0.30        // blocks: fade width of that rejection
#define WM_HIT_FAR0 60.0        // blocks: SSR hits farther than this start to fade into the sky reflection
#define WM_HIT_FAR1 160.0       // blocks: ... and are gone here
#define WM_SSR_BOOST 2.0        // multiplier of the Fresnel weight where the SSR hit something
#define WM_SSR_MIN 0.12         // floor of that weight (times the SSR confidence): a reflected block stays visible looking down
#define WM_SIDE 0.3             // share kept on non horizontal faces (waterfalls, pool walls)
// Sky visibility of the mirror. The sky light that is read at this pixel belongs to the BED, and water takes it away (a few
// blocks down it is 0), so using it switched the sky + cloud reflection off on almost every water surface.
// 0 = the surface is open to the sky unless the SSR ray finds a roof / wall (needs no light data)
// 1 = the old way (bed sky light), only good for shallow water
#define WM_SKY_FROM_BED 0
#ifndef CLOUD_HDR_MAX
#define CLOUD_HDR_MAX 24.0       // cap on the sky + cloud colour of the mirror (also defined in deferred_water.glsl)
#endif
#define WM_DEBUG 0              // 1 = mirror weights: R = SSR hit, G = sky share, B = Fresnel
// WaterDepth is not always usable (it made the water effect vanish, from outside and from inside). Two guards:
//  1. the buffer is only believed when it makes geometric sense: seen from outside the surface is BELOW the camera and in front of
//     the scene; from under water it is ABOVE the camera and the ray goes up. Anything else is ignored (it was treated as a surface
//     on pixels that never cross one, which cut the fog / caustics / light loss of the whole under water view).
//  2. WATER_SEA_FALLBACK 1: when it is not there from outside, the surface is the sea plane (WATER_SURFACE_Y) at pixels inside the
//     water body mask (the way fix 26 did it), so the fog + refraction still show.
#define WATER_SEA_FALLBACK 0   // fix 89: gone (it estimated a surface from the sky light of the bed: a border that followed the player). Outside, only a real WaterDepth texel is a surface.
#define FINAL_PASS_MIRROR 0   // 0 = Mirai: no mirror in this pass (DeferredIndirectSpecular does it), 1 = old in-pass mirror (needs sampleSSR / SSRTexture)
#define WATERMASK_ENABLED 1   // 1 = water body mask from the caustics pass (SpecularLighting.r < 1), 0 = below sea level + open sky
bool waterBodyAt(vec2 uv) {
#if WATERMASK_ENABLED
    return texture(s_SpecularLighting, uv).r < 1.0;
#else
    return float(texelFetch(s_EmissiveAmbientLinearRoughness, ivec2(
        uv * vec2(textureSize(s_EmissiveAmbientLinearRoughness, 0))), 0).a & 0xFFu) / 255.0 > 0.55;
#endif
}
// 1 = bars top left: FogAndDistanceControl x, y, z, w on a log scale (1e-5 .. 1e3), green = below UW_DETECT_START_MAX;
// the square right of them is green when isUnderwaterFog() is true. Take a screenshot above and under water.
#define UW_DETECT_DEBUG 0          // underwater sudah terdeteksi (fogs json terpasang)
// Camera OUTSIDE the water: where there is water, and how thick, comes from the real surface (WaterDepth) only.
// No water mask, no sky light, no sea level (those made fog areas with straight edges that followed the sun / player).
#define REFRACT_AMOUNT 1.0         // 1 = physical bend (IOR 1.33), 0 = off; the picture is refracted for real, not offset
#define WATER_BED_DEBUG 0          // fix 73, DIAGNOSTIC (set 0 for the normal look): green = what is seen through the water, brightness = how much of it the
                           // Mirai extinction lets through (exp(-0.2 * path), bright = visible); magenta = a water pixel that is NOT seen through (WaterDepth
                           // rejected); the normal picture = not a water pixel of this pass (a plant drawn later keeps its colour inside the tinted water)
#define REFRACT_DEBUG 0            // 1 = refracted pixels red, blue = the march found nothing (straight view)
#define REFRACT_TIME 0.45          // wave speed used for the refraction (1 = same as the surface); small = slow sway
#define REFRACT_STRENGTH 0.2275    // SEUS: refractAmount 0.125 x refractionAmount 1.82. Screen slide (uv) per unit of wave tilt, divided by the depth of the surface
#define REFRACT_DEPTH 1.0          // water depth (blocks) that gives the full slide; shallower water slides less
#define REFRACT_NEAR 1.0           // blocks: the depth divisor never goes below this (SEUS has none; no huge slide right under the camera)
#define REFRACT_ABERR 1            // 1 = SEUS chromatic aberration: R / G / B slide by 1.82 / 2.02 / 2.22 (3 fetches per tap)
#define REFRACT_ABERR_G 1.1099     // 2.02 / 1.82
#define REFRACT_ABERR_B 1.2198     // 2.22 / 1.82
#define REFRACT_BLUR 3.0           // pixels of blur at full depth (SEUS blends mip 1..4 of the scene, more of the small mips the deeper the water; 0 = off)
#define REFRACT_BLUR_DENSITY 0.4   // SEUS: visibility = exp(-water depth * 0.4); blur = REFRACT_BLUR * (1 - visibility)
#define REFRACT_BELOW 0.4          // blocks below the surface over which the slide is let in (no cut at the waterline of a shore)
#define REFRACT_EDGE 0.18          // screen border (uv) over which the bend fades to nothing: no stair at the corners
#define REFRACT_SOFT 0.6           // 0 = all wave layers, 1 = only the big waves (smoother)
#define WATER_FOG_DENSITY 1.0      // multiplier of the water path used for the fog (>1 = thicker)

// Blocks of water above a pixel, from its sky light (water takes about one light level per block). Only used when the
// camera is UNDER water (no WaterDepth for the walls seen from below).
float waterDepthAt(vec2 uv) {
    ivec2 p = ivec2(uv * vec2(textureSize(s_EmissiveAmbientLinearRoughness, 0)));
    float sky = float(texelFetch(s_EmissiveAmbientLinearRoughness, p, 0).a & 0xFFu) / 255.0;
    return (1.0 - sky) * WATER_SKY_BLOCKS;
}

layout(location = 2) flat in vec3 v_absorbColor;   // colour of the light, computed once per vertex
layout(location = 3) in vec2 v_projPos;
layout(location = 0) in vec2 v_texcoord0;

out vec4 fragData0;

// ---- caustics seen from under water (terrain / entities lit by the sun through the surface) ----
#define UW_CAUSTICS 1
#define UW_CAUSTIC_STRENGTH 1.0

// caustic relief: all offsets are in BLOCKS, so the effect scales with perspective and never leaves the pattern size
#define CAUSTIC_RELIEF 0.40          // light / shadow side of the caustic lines (0 = off)
#define CAUSTIC_RELIEF_OFFSET 0.14   // blocks
#define CAUSTIC_BEND 0.26            // blocks: the bed texture is bent by the caustic slope (0 = off)

// water body seen from above: darker looking straight down, clear towards grazing angles
#define WATER_CENTER_TINT vec3(0.42, 0.62, 0.72)   // vec3(1) = off
#define WATER_CENTER_POWER 2.5

// Snell window: what lies above the surface, seen along the refracted ray
#define WATER_MIN_DEPTH 1.0        // blocks: least water depth assumed over a bed whose surface is not measured (sky light barely drops in shallow water)
#define UW_DRY_MIN_Y 0.50          // dry (air) terrain needs a ray at least this steep upward; flatter rays are water. Snell: from under water the air is only
                           // visible inside the cone of 48.6 deg around the vertical (cos = 0.66); beyond it the surface is a mirror (total reflection),
                           // so a ray flatter than ~0.5 (cone + wave margin) can never show anything above the water. 0.08 let the mask noise of the
                           // far sea bed / horizon turn pieces of the water into "air" (dark dashes along the horizon).

// Fix 84: the sky seen from under water is fog colour (already merged with the fog); what is left to give it is the volumetric rays. Terrain far away
// is marched for its whole distance (up to VOL_UW_MAX_DIST) but the window was cut at UW_RAY_SKY_LEN / the leg to the surface, and the total
// reflection zone got none: the shafts stopped in a hole where the ray met the sky. Now every under water pixel without terrain marches the same
// length as the far terrain.
#ifndef UW_RIPPLE
#define UW_RIPPLE 2.5              // ripple contrast of the mirror seen from below (0 = off); same value as the water pass
#endif
// Fix 85: what the water fog does to the scene seen through the water from above (a blur that grows with the water path, REFRACT_BLUR) now also works
// under water: the scene is blurred more the farther it is (camera -> terrain, or the water leg for terrain seen through the surface).
#define UW_BLUR 1
#define UW_BLUR_SCALE 1.0          // x REFRACT_BLUR (pixels at full distance)
#define UW_BLUR_DENSITY 0.10       // blur = REFRACT_BLUR * UW_BLUR_SCALE * (1 - exp(-distance * this)); above the water it is 0.4 per block of PATH
#define UW_RAY_SKY_CLAMP 0         // 1 = old: sky window shafts only over min(UW_RAY_SKY_LEN, leg to the surface)
#define UW_RAY_IN_TIR 1            // 1 = the total reflection zone (above the window) gets the shafts as well
#define UW_RAY_SKY_LEN 24.0        // blocks: length of the light shafts marched towards the sky window (no water height is assumed for them)
#define SNELL_HDR_MAX 24.0
#define UW_WIN_SKY_TINT vec3(0.80, 0.93, 1.0)   // constant tint of the sky seen through the window (1 = none)
#define UW_WIN_SKY_SEPARATE 1      // 1 = the sky in the Snell window is its own light path (tint of a short leg), not the underwater fog colour; 0 = old
#define UW_WIN_PATH_SCALE 0.35     // share of the nominal slanted leg that tints / fogs the sky in the window (smaller = clearer sky)
#define UW_WIN_TINT_BASE 0.5       // share of the base absorption exponent (UW_ABSORB_BASE) applied to the window sky
#define UW_WIN_FOG_MIX 0.6         // share of the in-scatter of that leg that is added (0 = none)
// (fix 87: no height plane any more: the window waves come from the real WaterDepth point, else from a lookup that depends on the view direction only)
#define UW_WINDOW_PATH 4.0         // blocks: nominal water path of the window (fog + wave lookup). A constant on purpose: the engine does
                           // not give these passes the surface height, and anything measured from the screen flickers
#define UW_DRY_DEPTH 3.0           // blocks of water (from sky light) below which a pixel above the camera counts as dry / above the water.
                           // Wide on purpose: shaded dry faces have a lower sky light, and for terrain within 3 blocks of the surface
                           // the water / air split barely changes the picture
#define UW_THROUGH_MARGIN 0.3      // blocks: terrain this much behind the real surface counts as above the water
#define UW_WATERLINE_SEARCH 0     // fix 87: 0 = no waterline guess from the sky light (the surface is only ever the real WaterDepth)      // 1 = find the waterline of a wall / shore by itself (sky light edge) when WaterDepth is not there from below
#define UW_DRY_STRICT 0.5          // blocks of water (sky light) below which a face counts as above the water: only full sky light
#define UW_CLASSIFY_MIRAI 1        // 1 = exactly Mirai: under water, a pixel looking up that is NOT in the water body (SpecularLighting.r == 1) is air: air shading, no water fog,
                           // no refraction; the water pass covers it with the surface (opaque outside the Snell window). No sky light / nominal surface guesses.
#define UW_SURF_BEYOND 0.85        // dry terrain must lie beyond (this x) the point where the ray crosses the nominal water surface. Far sea bed at the horizon (ray almost level)
                           // crosses the surface hundreds of blocks away, so it is water, not land above the surface
#define UW_DRY_WATER_TINT 0.0      // 0..1 water fog (nominal leg) on top of that dry terrain; 0 = none (Mirai)
// (fix 49, unused: no refraction) #define UW_REFRACT_ABOVE 1         // 1 = terrain above the water, seen from below, is refracted through the surface like the sky (the only physical picture:
                           // from under water nothing above the surface is seen at its real place). 0 = drawn straight, which doubles the scene next to the window
// (fix 49, unused: no refraction) #define UW_MISS_SKY 0              // 0 = where the warped fetch of a land pixel lands on water, the pixel keeps its own colour (no hole); 1 = sky there
// (fix 49, unused: no refraction) #define UW_WARP_DIST 48.0          // blocks: distance along the ray at which the refraction shift of the above-water picture is measured
#define UW_SURF_DEBUG 0            // 1 = tint: green = terrain seen through the surface, red = window with a real surface, blue = window on the nominal path
#define UW_SURFACE_NORMAL 1        // 1 = refract the window with the normal stored at the pixel (the one the water pass uses)
// (fix 49, unused: no refraction) #define UW_SNELL_REFRACT 1         // 1 = refracted window (march); 0 = the part above the water is seen straight
#define UW_MIRAI_GATE 1            // 1 = Mirai rule: water fog under water only on pixels INSIDE the water body (mask / wet sky light); dry terrain above the surface gets the air shading
// (fix 49, unused: no refraction) #define SNELL_BEND_TERRAIN 1.0     // 0..1: how much of the physical bend (IOR 1.33) is applied to land / buildings / blocks seen through the surface from below. 0 = no shift (stays in place), 1 = full physical
// (fix 49, unused: no refraction) #define SNELL_BEND_SKY 1.0         // 0..1: same for open sky + clouds (the Snell window itself)
#define SNELL_SURFACE_DROP 1.0     // blocks: the surface used for the window / terrain-through-surface is moved this far DOWN (bigger = lower).
                           // Use it when the Snell effect starts at the top of buildings instead of at the water line (e.g. a block on the surface)
#define SNELL_EDGE_START 0.78      // sin^2 of the refracted angle where the window starts to fade (1 = critical angle, hard edge)

// Colour of the lit scene read the SEUS way: the three channels from three slightly different places (chromatic aberration of the
// refraction) and softened with depth (the mip blend of SEUS, here 5 taps). slide = the uv shift of the refraction (0 = none).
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

// Normal of the WATER SURFACE at a pixel, from the surface itself (WaterDepth): the position of the neighbours of the surface texel.
// The G-buffer normal at a water pixel belongs to what lies BEHIND the water (bed, terrace risers, pillars of an island), so a mirror that
// read it changed its behaviour along every step of the bed: the reflection was cut into the stairs of the terrain under the water.
// Returns the up vector where a neighbour is not a surface or is a different surface (an edge), the true face where the water is vertical.
vec3 waterSurfaceNormal(vec2 uvS, vec3 P, vec3 pixRay) {
    vec2 px = 1.0 / vec2(textureSize(s_WaterDepth, 0));
    float lenP = length(P);
    float tol = 0.25 + 0.03 * lenP;
    vec3 dX = vec3(0.0);
    vec3 dY = vec3(0.0);
    float okX = 0.0;
    float okY = 0.0;
    float bestX = 1e9;
    float bestY = 1e9;
    for (int i = 0; i < 2; i++) {
        float sgn = i == 0 ? 1.0 : -1.0;
        vec2 uX = uvS + vec2(px.x * sgn, 0.0);
        vec2 uY = uvS + vec2(0.0, px.y * sgn);
        float wX = sampleDepth(s_WaterDepth, uX);
        float wY = sampleDepth(s_WaterDepth, uY);
        if (waterDepthValid(wX, wX)) {
            vec3 PX = projToWorld(vec3(ssrUvToNdc(uX), wX), u_invViewProj);
            float e = abs(length(PX) - lenP);
            if (e < tol && e < bestX) { bestX = e; dX = (PX - P) * sgn; okX = 1.0; }
        }
        if (waterDepthValid(wY, wY)) {
            vec3 PY = projToWorld(vec3(ssrUvToNdc(uY), wY), u_invViewProj);
            float e = abs(length(PY) - lenP);
            if (e < tol && e < bestY) { bestY = e; dY = (PY - P) * sgn; okY = 1.0; }
        }
    }
    if (okX * okY < 0.5) return vec3(0.0, 1.0, 0.0);
    vec3 n = cross(dX, dY);
    float nl = length(n);
    if (nl < 1e-8) return vec3(0.0, 1.0, 0.0);
    n /= nl;
    if (dot(n, pixRay) > 0.0) n = -n;
    // far away the depth precision makes the face noisy: it is horizontal water there; near, a clearly tilted face is kept (waterfall, pool wall)
    float farK = smoothstep(40.0, 80.0, lenP);
    vec3 nUp = vec3(0.0, 1.0, 0.0);
    return normalize(mix(abs(n.y) >= 0.75 ? nUp : n, nUp, farK));
}

#if WATER_MIRROR_FINAL
// The mirror of the water surface (SSR of the lit scene of this frame + sky + clouds, Fresnel weight) over the colour of the water at
// this pixel (outColor: what is seen through the water, or the water medium where nothing lies behind it). One function for every
// water pixel, with or without something behind the water: the surface is the same plane, so its Fresnel / alpha must be as well.
vec3 waterMirror(vec3 outColor, vec2 uv0, vec3 waterSurfPos, vec3 pixelRay, float surfDistOut, float surfYAbs) {
        // mirror of the water surface: SSR of the lit scene of THIS frame (full resolution, no temporal noise) where the ray hits
        // something, the sky (+ clouds) where it does not and the surface is open to the sky. Weighted by Fresnel.
        // the face of the water surface itself, not the normal of the bed behind it (see waterSurfaceNormal)
        vec3 nM = waterSurfaceNormal(uv0, waterSurfPos, pixelRay);
        if (dot(nM, pixelRay) > 0.0) nM = -nM;
        nM = normalize(mix(nM, vec3(0.0, 1.0, 0.0), smoothstep(WAVE_FADE_START, WAVE_FADE_END, surfDistOut)));
        float flatWaterM = smoothstep(0.6, 0.9, abs(nM.y));   // horizontal water (a waterfall / pool wall keeps its own face)
        {
            // calm normal for the reflection ray: the soft waves, less tilt far away and at a grazing view
            vec3 wS = waveNormalSoft(waterSurfPos.xz + WAVE_WORLD_SIGN * WorldOrigin.xz, waterTime(), WM_SOFT);
            wS = normalize(mix(wS, vec3(0.0, 1.0, 0.0), smoothstep(WAVE_FADE_START, WAVE_FADE_END, surfDistOut)));
            float calm = mix(WM_CALM, WM_CALM_FAR, smoothstep(WM_CALM_NEAR_DIST, WM_CALM_FAR_DIST, surfDistOut));
            calm *= mix(WM_GRAZE_CALM, 1.0, smoothstep(WM_GRAZE_LO, WM_GRAZE_HI, -pixelRay.y));
            vec3 nCalm = normalize(vec3(wS.x * calm, wS.y, wS.z * calm));
            nM = normalize(mix(nM, nCalm, flatWaterM));
        }
        vec3 Rm = reflect(pixelRay, nM);
        // a ray that still points into the water is bounced up again by the surface; never flatter than WM_MIN_ELEV
        Rm.y = mix(Rm.y, max(abs(Rm.y), WM_MIN_ELEV), flatWaterM);
        Rm = normalize(Rm);
        float nDotVm = max(dot(nM, -pixelRay), 1e-3);
        float c5 = pow(1.0 - nDotVm, WM_POW);
        float Fm = WM_F0 + (1.0 - WM_F0) * c5;
        Fm = min(Fm * WM_GAIN, WM_MAX) * mix(WM_SIDE, 1.0, smoothstep(0.25, 0.75, abs(nM.y)));
        uvec4 w16 = texelFetch(s_EmissiveAmbientLinearRoughness, ivec2(
            uv0 * vec2(textureSize(s_EmissiveAmbientLinearRoughness, 0))), 0) & 0xFFFFu;
#if WM_SKY_FROM_BED
        float skyVisM = isOverworld(FogSkyBlend.g) ? smoothstep(0.5, 1.0, float(w16.a & 0xFFu) / 255.0) : 0.0;
#else
        float skyVisM = isOverworld(FogSkyBlend.g) ? smoothstep(-0.06, WM_SKY_EDGE, Rm.y) : 0.0;   // a ray that goes down has no sky to show
#endif
        vec2 hitUvM;
        float hitDistM;
        float confM = clamp(san(traceSSRWater(s_SceneDepth, s_Normal, waterSurfPos + nM * 0.03, Rm, hitUvM, hitDistM)), 0.0, 1.0);
        if (confM > 0.0) {
            // a reflection shows what is ABOVE the water: a hit at or under the surface level is the bed / a submerged wall, not a reflection
            float hitD = sampleDepth(s_SceneDepth, hitUvM);
            vec3 hitP = projToWorld(vec3(ssrUvToNdc(hitUvM), hitD), u_invViewProj);
            float hitYAbs = hitP.y + WAVE_WORLD_SIGN * WorldOrigin.y;
            confM *= mix(1.0, smoothstep(surfYAbs - WM_HIT_BELOW, surfYAbs - WM_HIT_BELOW + WM_HIT_SOFT, hitYAbs), flatWaterM);
            // a far hit is a few pixels of the screen blown up (a crisp, painted copy of an island wall): it fades into the sky / haze reflection
            confM *= 1.0 - smoothstep(WM_HIT_FAR0, WM_HIT_FAR1, hitDistM);
        }
        vec3 skyM = skyVisM > 0.0 ? calcAerialColor(Rm) : vec3(0.0);
#if CLOUD_ENABLED
        if (skyVisM > 0.0 && confM < 0.999) {
            skyM = clamp(san(applyClouds(skyM, waterSurfPos, Rm, 1e6, gl_FragCoord.xy, SubPixelOffset.xy,
                CLOUD_REFL_STEPS, CLOUD_REFL_LSTEPS)), vec3(0.0), vec3(CLOUD_HDR_MAX));
        }
#endif
        vec3 reflM = mix(outColor, hdrLimit(san(skyM), HDR_REFL_MAX), skyVisM);
        if (confM > 0.0) {
            vec3 hcM = max(san(textureLod(s_DiffuseLighting, hitUvM, 0.0).rgb), vec3(0.0));
            hcM = applyAerial(hcM, Rm, clamp(san(hitDistM), 0.0, 1000.0));
            reflM = mix(reflM, hdrLimit(hcM, HDR_REFL_MAX), confM);
        }
        // Where the SSR found something, the mirror is shown with a stronger weight than the sky (the sky probe is a smooth, dark-ish
        // fill; a reflected block / bank is what makes the water look like water and it was the Fresnel of 0.03 looking down that made it
        // paper thin). Still scaled by the Fresnel, with a floor: near = faint, far / grazing = full.
        float Fe = mix(Fm, max(Fm * WM_SSR_BOOST, WM_SSR_MIN), confM);
        outColor = mix(outColor, reflM, clamp01(min(Fe, WM_MAX)));
#if WM_DEBUG
        outColor = vec3(confM, skyVisM, Fm);
#endif
    return outColor;
}

#endif

// Mask with its 4 neighbours (1.5 texel): a pixel is 'dry' only when the pixel AND its neighbours are outside the water body. The mask is the caustics
// output, jittered / noisy at the edge of the body: a single pixel flipping between water and air flashed the fog on and off (dashes at the horizon).
bool waterBodyNear(vec2 uv) {
    vec2 px = 1.5 / vec2(textureSize(s_SpecularLighting, 0));
    return waterBodyAt(uv) || waterBodyAt(uv + vec2(px.x, 0.0)) || waterBodyAt(uv - vec2(px.x, 0.0))
        || waterBodyAt(uv + vec2(0.0, px.y)) || waterBodyAt(uv - vec2(0.0, px.y));
}

// Final scene colour: lit surfaces with aerial fog, atmosphere sky + Mie sun/moon, volumetric light shafts.
void main() {
#if WATER_MIRAI_EXACT
    if (isOverworld(FogSkyBlend.g)) {
        // ======== Mirai (SURFACE_RADIANCE_UPSCALE_PASS), the water part exactly ========
        vec2 uvM = v_texcoord0;
        float depthM = sampleDepth(s_SceneDepth, uvM);
        vec3 worldPosM = projToWorld(vec3(v_projPos, depthM), u_invViewProj);
        float worldDistM = length(worldPosM);
        vec3 worldDirM = worldPosM / max(worldDistM, EPS_4);

        bool isWaterbody = waterBodyAt(uvM);            // texture(s_SpecularLighting, uv).r < 1.0
        bool isUndewater = isUnderwaterFog();           // Mirai: FogAndDistanceControl.r < EPS_4 here, CameraIsUnderwater in its water pass; this device: the uniform (lib/fog.glsl)
        bool isTerrain = depthM < 1.0;

        // caustic coordinates: derivatives must be taken in uniform control flow (before any condition on the pixel)
        vec2 cuM = worldPosM.xz + WAVE_WORLD_SIGN * WorldOrigin.xz;
        float fwM = min(max(length(dFdx(cuM)), length(dFdy(cuM))), 2.0);

        initAtmosphere();

        vec3 outM = vec3(0.0);
        if (isTerrain) outM = texture(s_DiffuseLighting, uvM).rgb;
        else outM = calcOpenSkyColor(worldDirM);        // the atmosphere sky: never the water fog colour

        // Gerstner caustics on what lies in a water body (Mirai: calcCaustic in the lighting pass, only where the mask says water)
        if (isTerrain && isWaterbody) {
            vec3 lightM = DirectionalLightSourceWorldSpaceDirection.xyz;
            float lenM = length(lightM);
            vec3 rsM = sunRayInWater(lightM / max(lenM, 1e-4));
            vec3 nM = octToNdirSnorm(texture(s_Normal, uvM).rg);
            float lUpM = lenM > 0.5 ? smoothstep(0.0, 0.1, lightM.y / lenM) : 0.0;
            float facingM = smoothstep(0.0, 0.3, dot(nM, -rsM));
            float reachM = lUpM > 0.0 ? volShadow(worldPosM + nM * 0.05) : 0.0;
            vec2 slopeM;
            vec3 c0M = waterCausticRGB(cuM, waterTime(), fwM, CAUSTIC_CONTRAST, slopeM);
            vec3 cauM = min(c0M * (1.0 - clamp((slopeM.x + slopeM.y) * CAUSTIC_RELIEF, -0.3, 0.3)), vec3(CAUSTIC_MAX));
            outM *= mix(vec3(1.0), cauM, UW_CAUSTIC_STRENGTH * CAUSTIC_DIRECT_SHARE * lUpM * reachM * facingM);
        }

#if CLOUD_ENABLED
        outM = applyClouds(outM, vec3(0.0), worldDirM, isTerrain ? worldDistM : 1e6,
            gl_FragCoord.xy, SubPixelOffset.xy, CLOUD_STEPS, CLOUD_LSTEPS);
#endif

        if (isWaterbody && isUndewater) {
            float wFogModulator = luminance(v_absorbColor) * CameraLightIntensity.y;
            outM = outM * exp(-WATER_EXTINCTION_COEFFICIENTS * worldDistM)
                + WATER_MIRAI_SCATTERING * wFogModulator * 0.01;
        }

        if (!isWaterbody && isTerrain) {
            g_airOnly = true;                           // air fog even when the camera is under water
            outM = applyAerial(outM, worldDirM, worldDistM);
            g_airOnly = false;
        }

#if VOL_ENABLED
        if (!isWaterbody != isUndewater) {              // !isWaterbody ^^ isUndewater
            float cloudVisM = 1.0;
#if CLOUD_ENABLED
            if (!isUndewater) cloudVisM = mix(VOL_CLOUD_VIEW_MIN, 1.0, gCloudViewT);
#endif
            float rayLenM = isTerrain ? worldDistM : (isUndewater ? VOL_UW_MAX_DIST : VOL_MAX_DIST);
            outM += volSceneRays(worldDirM, rayLenM, isTerrain ? worldDistM : 1e6, v_absorbColor, cloudVisM,
                gl_FragCoord.xy, SubPixelOffset);
        }
#endif

        outM = preExposeLighting(outM, texture(s_PreviousFrameAverageLuminance, vec2(0.5)).r);
        fragData0 = vec4(san(outM), 1.0);
        return;
    }
#endif
    vec2 uv = v_texcoord0;
    float depth = sampleDepth(s_SceneDepth, uv);
    vec3 worldPos = projToWorld(vec3(v_projPos, depth), u_invViewProj);

    // The real water surface at this pixel (any water body, any height), before the refraction moves the uv.
    float wdepth = sampleDepth(s_WaterDepth, uv);
    bool wdOk = WATER_DEPTH_ENABLED != 0 && waterDepthValid(wdepth, depth);
    vec3 waterSurfPos = wdOk ? projToWorld(vec3(v_projPos, wdepth), u_invViewProj) : vec3(0.0);
    vec3 pixRay0 = worldPos / max(length(worldPos), EPS_4);
#if WATER_DETECT_MIRAI
    // Mirai: a water pixel is a pixel of the water body mask. waterBodyNear = the pixel or a neighbour (1.5 texel): the mask is jittered at its
    // edge, a hole in it would cut the water; the world space test below (surface in front of the bed) trims the extra pixel at the bank.
    if (!isUnderwaterFog() && !waterBodyNear(uv)) wdOk = false;
#endif
    if (wdOk) {
        if (isUnderwaterFog()) wdOk = waterSurfPos.y > 0.0 && pixRay0.y > 0.03;
        // Fix 86: a valid WaterDepth texel IN FRONT OF the bed (world space) IS a water surface. No height test (surface below the camera) and no ray direction test:
        // they cut every water face above eye level (a column / waterfall: a line at the height of the camera that followed the player) and
        // made the water pass and this pass disagree about who draws the mirror (a second reflection over the SSR near the horizon).
        else wdOk = length(waterSurfPos) <= length(worldPos) + WATER_SURF_TOL_ABS + WATER_SURF_TOL_REL * length(worldPos);
    }
    // every pixel that has a surface (real WaterDepth or the plane above) gets its mirror (SSR + sky + clouds) in this pass; the water pass draws none there
    bool wdReal = wdOk && !isUnderwaterFog();
    float camAbsY = WAVE_WORLD_SIGN * WorldOrigin.y;
    // absolute y of the surface of THIS pixel: the real surface point, else the pixel's own sky light depth (no player height, no frame estimate)
    float surfYAbs = wdOk ? waterSurfPos.y + camAbsY
                          : worldPos.y + camAbsY + max(waterDepthAt(uv), WATER_MIN_DEPTH);

    // ---- camera OUTSIDE the water ----------------------------------------------------------------
    // The ray enters the water at its REAL surface (WaterDepth). The water on this ray is what lies between that point and
    // the first thing behind it. The pixel is refracted for real: the ray is bent at the surface point (wave normal), marched
    // through the depth buffer, and the colour / light / fog of the point it hits is shown here. Nothing of the unbent
    // picture is left under it (an offset copy of the scene looked like a second, stiff layer).
    float bedDist = length(worldPos);
    float bedDown = -worldPos.y / max(bedDist, EPS_4);
    float bedDepth = isUnderwaterFog() ? waterDepthAt(uv) : 0.0;
    vec2 uv0 = uv;                                    // the pixel of the water surface itself (uv is replaced by the refracted one below)
    bool seeThrough = !isUnderwaterFog() && wdOk && depth < 1.0;
    vec3 pixelRay = worldPos / max(bedDist, EPS_4);   // the ray of this pixel, whatever the refraction finds
    vec3 waterDir = pixelRay;                         // direction of the light inside the water
    float surfDistOut = 0.0;                          // air leg: camera -> surface
    float waterPath = 0.0;                            // water leg: surface -> what is seen
    bool refrFound = false;
    vec2 refrSlide = vec2(0.0);       // uv shift of the refraction (for the chromatic aberration of the colour fetch)
    float refrBlur = 0.0;             // blur (pixels) of the colour fetch: grows with the water depth
    if (seeThrough) {
        vec3 S = waterSurfPos;
        surfDistOut = length(S);
        float straightPath = max(bedDist - surfDistOut, 0.0);
        waterPath = straightPath;
        if (pixelRay.y < -0.01) {
            // Single sample refraction (the IterationT way, no ray march): the picture under the surface slides by the tilt of the wave
            // against a flat surface (view space xy), scaled by how deep the water is (up to 1 block) and divided by the distance to
            // the surface (far water bends less). One depth fetch decides how much of that slide is allowed; the colour is read once
            // at the end by the normal shading below (everything that follows uses the pixel that was moved to).
            vec3 wn = waveNormalSoft(S.xz + WAVE_WORLD_SIGN * WorldOrigin.xz, waterTime() * REFRACT_TIME, REFRACT_SOFT);
            wn = normalize(mix(wn, vec3(0.0, 1.0, 0.0), smoothstep(WAVE_FADE_START, WAVE_FADE_END, surfDistOut)));
            vec2 tilt = (u_view * vec4(0.0, 1.0, 0.0, 0.0)).xy - (u_view * vec4(wn, 0.0)).xy;
            float surfLin = abs((u_view * vec4(S, 0.0)).z);   // linear depth of the surface (SEUS divides by it, not by the distance)
            float k = clamp01(straightPath * REFRACT_DEPTH) * REFRACT_STRENGTH / max(surfLin, REFRACT_NEAR);
            float bendEdge = smoothstep(0.0, REFRACT_EDGE, min(min(uv0.x, 1.0 - uv0.x), min(uv0.y, 1.0 - uv0.y)));
            vec2 slide = ssrNdcToUv(tilt * (2.0 * k * bendEdge * REFRACT_AMOUNT)) - ssrNdcToUv(vec2(0.0));   // keeps the y flip of this target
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
                uv = uvF;
                depth = sdF;
                worldPos = projToWorld(vec3(ssrUvToNdc(uvF), sdF), u_invViewProj);
                waterPath = max(length(worldPos - S), 0.0);
                waterDir = normalize(mix(pixelRay, refract(pixelRay, wn, 1.0 / WATER_IOR), wR * REFRACT_AMOUNT));
                refrFound = true;
                refrSlide = (uvF - uv0) * 1.0;
                refrBlur = REFRACT_BLUR * (1.0 - exp(-waterPath * REFRACT_BLUR_DENSITY));
            }
        }
    }
    float dist = length(worldPos);
    vec3 viewDir = worldPos / max(dist, EPS_4);
    if (seeThrough) {
        // everything that happens in the AIR (haze, shafts, clouds) follows the ray of this pixel up to the surface
        dist = surfDistOut;
        viewDir = pixelRay;
    }
    vec3 ngRaw = cross(dFdx(worldPos), dFdy(worldPos));   // derivatives: uniform control flow

    // depth of this pixel below the water level (used for the light that reaches it)
    // depth of what is seen below the water level: from the real surface when the camera is outside (geometry, no sky light)
    float uwD = seeThrough ? max(surfYAbs - (worldPos.y + WAVE_WORLD_SIGN * WorldOrigin.y), 0.0) : bedDepth;
#if WATER_FULL_ALPHA
    float waterOpaque = 0.0;      // 0 = the bed shows through (extinction), 1 = open water colour only
    if (seeThrough) {
        float pathV = min(uwD / max(-pixelRay.y, WATER_PATH_MIN_SIN), WATER_PATH_MAX);
        float pathFar = WATER_FAR_RATE * max(surfDistOut - WATER_FAR_START, 0.0);
        waterPath = max(waterPath, max(pathV, pathFar));
        float rdist = FogAndDistanceControl.z > 8.0 ? FogAndDistanceControl.z : max(FogAndDistanceControl.y, 96.0);
        float hideA = min(WATER_HIDE_START, WATER_HIDE_START_FRAC * rdist);
        float hideB = max(min(WATER_HIDE_END, WATER_HIDE_END_FRAC * rdist), hideA + 1.0);
        waterOpaque = max(smoothstep(hideA, hideB, surfDistOut),
            WATER_DEPTH_OPACITY * (1.0 - exp(-0.5 * uwD)));
    }
#endif
#if UW_CAUSTICS
    // caustic coordinates + pixel footprint, in uniform control flow (derivatives)
    vec3 uwLight = DirectionalLightSourceWorldSpaceDirection.xyz;
    float uwLightLen = length(uwLight);
    vec3 uwRs = sunRayInWater(uwLight / max(uwLightLen, 1e-4));
    // Fix 88: NO parallax. The caustic coordinate is the absolute world xz of the pixel (no projection along the sun ray to a water level).
    vec2 uwCu = worldPos.xz + WAVE_WORLD_SIGN * WorldOrigin.xz;
    float uwFw = min(max(length(dFdx(uwCu)), length(dFdy(uwCu))), 2.0);
#endif

#if !UW_CAUSTICS
    vec3 uwRs = sunRayInWater(normalize(DirectionalLightSourceWorldSpaceDirection.xyz + vec3(0.0, 1e-4, 0.0)));
#endif

    initAtmosphere();
    g_uwEye = clamp(CameraLightIntensity.y, UW_EYE_MIN, 1.0);   // light at the camera: the engine value (smoothed over time by the engine), no depth guess   // light at the camera under water (SEUS eye brightness): darkens + blues the fog with depth

    // under water: does this pixel look THROUGH the surface?
    // No water level is assumed anywhere in the under-water code. What is used instead:
    //  * a ray that goes down (or flat) from a camera under water can only hit things that are under water;
    //  * a ray that goes up and hits terrain: the terrain is above the water when its own sky light is untouched
    //    (water takes sky light away, bedDepth = 0), per pixel data from the G-buffer, same as the fog depth;
    //  * a ray that goes up and hits nothing leaves the water through the surface.
    // tSurf is only the length of the leg through the water used for fog and for the wave lookup: a fixed nominal path
    // (UW_WINDOW_PATH), so nothing changes from frame to frame.
    float tSurf = UW_WINDOW_PATH / max(viewDir.y, 0.03);
    // Only open water (nothing hit) is a window to the sky. Terrain that is hit stays a normal, fogged under-water surface:
    // classifying it by sky light (a depth guess) cut every wall at the camera's horizon (viewDir.y > 0.03) into a flat fog
    // colour, a border that followed the player's height.
    bool terrainAbove = false;
    // Camera under water with a REAL surface (WaterDepth) in front of the pixel: the water leg is the true distance to it.
    bool haveSurf = wdOk;
    vec3 surfPos = waterSurfPos;
    float surfYEff = surfYAbs;
#if UW_WATERLINE_SEARCH
    // WaterDepth is probably not drawn for the surface seen from BELOW. A face that is above the water has its sky light untouched,
    // a face under the water has not: walk down the wall (world space, projected to the screen) to the first face that is wet. That is
    // the waterline of THIS wall / shore, at whatever height the water stands there. The surface crosses the view ray at that height.
    if (isUnderwaterFog() && !wdOk && depth < 1.0 && viewDir.y > 0.03 && waterDepthAt(uv) < UW_DRY_STRICT) {
        float prevD = 0.0;
        float hitD = -1.0;
        float dd = 0.5;
        for (int i = 0; i < 6; i++) {
            vec3 tgt = worldPos + vec3(0.0, -dd, 0.0);
            vec2 duv;
            if (!ssrProject(tgt, duv)) break;
            float sd = sampleDepth(s_SceneDepth, duv);
            if (sd >= 1.0) break;
            vec3 q = projToWorld(vec3(ssrUvToNdc(duv), sd), u_invViewProj);
            if (length(q - tgt) < 0.6 + dd * 0.35) {             // still the same wall / ground
                if (waterDepthAt(duv) >= UW_DRY_STRICT) { hitD = dd; break; }
                prevD = dd;
            }
            dd *= 2.0;
        }
        if (hitD > 0.0) {
            float lo = prevD;
            float hi = hitD;
            for (int j = 0; j < 3; j++) {
                float mid = 0.5 * (lo + hi);
                vec3 tgt = worldPos + vec3(0.0, -mid, 0.0);
                vec2 muv;
                bool wet = false;
                if (ssrProject(tgt, muv)) {
                    float sd = sampleDepth(s_SceneDepth, muv);
                    vec3 q = projToWorld(vec3(ssrUvToNdc(muv), sd), u_invViewProj);
                    wet = sd < 1.0 && length(q - tgt) < 0.6 + mid * 0.35 && waterDepthAt(muv) >= UW_DRY_STRICT;
                }
                if (wet) hi = mid; else lo = mid;
            }
            float yW = worldPos.y - hi - SNELL_SURFACE_DROP;   // waterline, camera relative (moved down by SNELL_SURFACE_DROP)
            float tS = yW / viewDir.y;
            if (tS > 0.3 && tS < dist - UW_THROUGH_MARGIN) {
                surfPos = viewDir * tS;
                surfYEff = yW + camAbsY;
                haveSurf = true;
            }
        }
    }
#endif
    float surfDist = haveSurf ? length(surfPos) : 0.0;
    // terrain BEHIND the surface (an island, a building above the water): seen through the surface, not part of the water body
    bool uwThroughSurface = isUnderwaterFog() && haveSurf && depth < 1.0 && dist - surfDist > UW_THROUGH_MARGIN;
#if UW_CLASSIFY_MIRAI
    // Mirai's rule, nothing else: isWaterbody = SpecularLighting.r < 1 decides the MEDIUM of the pixel.
    //   camera under water + in the water body  -> water fog over the whole distance camera -> pixel
    //   camera under water + not in the body    -> air: the scene as it is, air fog, no water fog, no refraction
    // No surface distance, no surface height, no sky light: the stop of the water fog at the surface is not computed, it is the edge of the mask.
    // (a ray that goes down can only hit things under water: always water)
    // viewDir.y > UW_DRY_MIN_Y: rays that are almost level are the far sea bed at the horizon, where the mask is the least reliable (flashing dashes there)
    uwThroughSurface = isUnderwaterFog() && depth < 1.0 && viewDir.y > UW_DRY_MIN_Y && !waterBodyNear(uv);
#endif
    // Open sky AND the terrain above the water are both seen through the surface: both go through the refracted ray below,
    // so the geometry above the waterline is bent too (it used to stay where it is, only the sky was refracted).
    // Fix 49: no refraction any more. The window is only the OPEN SKY seen from below; terrain / buildings above the water are drawn where they
    // are by the normal terrain path below (water fog only on the leg camera -> surface, uwThroughSurface).
    bool window = isUnderwaterFog() && viewDir.y > UW_WINDOW_MIN_Y && depth >= 1.0;
    // Geometric fact, no measurement: the water surface is in FRONT of the dry terrain this ray hits. Without this the
    // nominal path put the "surface" behind nearby terrain, the refracted ray never found it and a hard border that
    // followed the player cut the picture.
    if (depth < 1.0) tSurf = min(tSurf, dist * 0.95);
    if (isUnderwaterFog() && haveSurf) tSurf = max(surfDist, 0.5);
    if (uwThroughSurface && !haveSurf) surfDist = tSurf;   // no measured surface: the nominal water leg (already limited to in front of the terrain)

    bool windowTIR = false;     // total internal reflection: only the mirror (water pass) is seen here
    vec3 outColor;
    if (window) {
        // Open sky seen from under water = the real sky (the same sky + clouds as above the water, one evaluation, no refraction, no warp
        // fetch) inside the Snell cone. The cone edge (critical angle) is the only thing the waves still shape: it ripples with the water clock.
        vec3 winFallback = waterFogColor(viewDir);
        // Fix 91, the way Mirai does it (deferred_water.glsl): NO lookup, NO height. The wave normal of the Snell window is the normal that the water SURFACE pass
        // (water_prepass.glsl, DO_WATER_SURFACE_BUFFER_PASS) wrote at this pixel from the real mesh position: it is the surface itself, fixed in the world,
        // and it is the same normal the engine uses for everything else. The surface pass stores (wave.x, wave.y * face sign, wave.z): |y| gives the upward normal.
        // A texel that holds no surface normal (|y| small: cleared / not written) has no wave information: flat, like Mirai.
        vec3 wn = vec3(0.0, 1.0, 0.0);
        bool wnOk = false;
        {
            vec3 gn = octToNdirSnorm(texture(s_Normal, uv).rg);
            wnOk = abs(gn.y) > UW_SURF_NORMAL_MIN;
            if (wnOk) wn = normalize(vec3(gn.x, abs(gn.y), gn.z));
        }
        // distance to the surface, only for the origin of the mirror trace and its fog: the real WaterDepth point when valid, else a nominal distance (no height)
        float tWave = haveSurf ? max(length(surfPos), 0.5) : UW_MIRROR_ORIGIN_DIST;
        wn = normalize(vec3(wn.x * UW_WAVE_GAIN, wn.y, wn.z * UW_WAVE_GAIN));
        float cosI = clamp(dot(viewDir, wn), 0.0, 1.0);
        float sin2t = WATER_IOR * WATER_IOR * (1.0 - cosI * cosI);
        float windowW = 1.0 - smoothstep(SNELL_EDGE_START, 1.0, sin2t);
        if (sin2t < 1.0) {
            // calcSkyOrFogColor() returns the WATER FOG colour whenever the camera is under water: the sky of the window was fog coloured (blue) even
            // though the code below says "real sky". calcOpenSkyColor() is the sky as seen from above the water (atmosphere + sun / moon, no medium).
            outColor = calcOpenSkyColor(viewDir);
#if CLOUD_ENABLED
            outColor = applyClouds(outColor, vec3(0.0), viewDir, 1e6, gl_FragCoord.xy, SubPixelOffset.xy, CLOUD_STEPS, CLOUD_LSTEPS);
#endif
            outColor = clamp(san(outColor), vec3(0.0), vec3(SNELL_HDR_MAX));
            // The sky seen through the window is the sky: the same atmosphere + clouds as above the water, as in Mirai (a pixel that is not in the
            // water body is air). NO fog colour, no path length: only a constant light tint of the water. The transition to the water outside the cone is
            // made by windowW below (and by the Fresnel of the surface in the water pass).
            outColor *= UW_WIN_SKY_TINT;
            outColor = mix(winFallback, outColor, windowW);
        } else {
            outColor = winFallback;                            // total reflection: the water pass covers it with the mirror
            windowTIR = true;
        }
#if UW_MIRROR_FINAL
        {
            // Mirror of the surface seen from below, over the sky window / the medium: SSR of the lit scene of this frame (the same trace as the mirror
            // from above, WATER_MIRROR_FINAL), the medium (fog colour) where the ray hits nothing. Weight = Fresnel from below: ~0 inside the window,
            // 1 beyond the critical angle. The surface point is the REAL crossing of the ray (not the fixed lookup depth of the wave pattern).
            float tReal = max(tWave, 0.5);                                   // the same point the waves were looked up at
            vec3 Rn = reflect(viewDir, wn);                                  // goes down
            float fUw = waterFresnelFromBelow(max(cosI, 1e-3), WATER_IOR);
            // fades to nothing at the horizon: there the mirror and the plain fog (the pixels below, same fog colour) are one picture, no line
            float horizonK = smoothstep(UW_WINDOW_MIN_Y, UW_WINDOW_MIN_Y + 0.08, viewDir.y);
            vec3 mirrorUw = winFallback;                                     // miss = the fog colour of THIS ray, exactly what the sky / far terrain beside it shows
            vec2 hitUvU;
            float hitDistU;
            float confU = clamp(san(traceSSRWater(s_SceneDepth, s_Normal, viewDir * tReal - wn * 0.03, Rn, hitUvU, hitDistU)), 0.0, 1.0);
            if (confU > 0.0) {
                float down = uwSkyDepthAt(hitUvU);                             // water depth over the hit (its own sky light)
                vec3 hcU = max(san(textureLod(s_DiffuseLighting, hitUvU, 0.0).rgb), vec3(0.0));
#if UW_SEUS
                hcU *= uwSeusDim(down);
#else
                hcU *= waterLightAtten(down);
#endif
                hcU = applyWaterFog(hcU, tReal + clamp(san(hitDistU), 0.0, 1000.0), Rn);   // fog over the whole way: camera -> surface -> hit
                confU *= 1.0 - smoothstep(WM_HIT_FAR0, WM_HIT_FAR1, hitDistU);
                mirrorUw = mix(mirrorUw, hdrLimit(san(hcU), HDR_REFL_MAX), confU);
            }
            // bright / dark ripples of the mirror (the water pass had them): tilt of the wave against the flat surface
            mirrorUw *= mix(1.0, clamp(1.0 + (cosI - clamp01(viewDir.y)) * UW_RIPPLE, 0.6, 1.8), horizonK);
            outColor = mix(outColor, mirrorUw, clamp01(fUw) * horizonK);
        }
#endif
#if UW_SNELL_DEBUG
        // DIAGNOSTIC: green = the window normal comes from the water surface pass (G-buffer, fixed in the world), red = no surface normal was written at this texel (flat)
        // (view direction only lookup: this is the "procedural" look). Take one screenshot under water looking up and send it.
        outColor = mix(outColor, wnOk ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0), 0.35);
#endif
    } else if (depth < 1.0) {
#if UW_BLUR
        if (isUnderwaterFog() && !uwThroughSurface) refrBlur = REFRACT_BLUR * UW_BLUR_SCALE * (1.0 - exp(-dist * UW_BLUR_DENSITY));   // fix 87: only the water leg, no surface distance guess
#endif
        outColor = refractFetch(uv, refrSlide, refrBlur);

#if UW_CAUSTICS
        // from OUTSIDE the water: a pixel below the sea level that is open to the sky is a lake / sea bed seen through the surface
        // (the water pass blends over it), so it gets the same caustics. Caves below sea level have no sky light and are skipped.
        // outside the water uwD > 0 only inside the water body mask, so the mask is not read a second time
        bool uwOutsideBed = !isUnderwaterFog() && uwD > 0.15;
        if ((isUnderwaterFog() || uwOutsideBed) && !uwThroughSurface) {
            vec3 uwN = octToNdirSnorm(texture(s_Normal, uv).rg);
            float lUp = uwLightLen > 0.5 ? smoothstep(0.0, 0.1, uwLight.y / uwLightLen) : 0.0;
            float facing = smoothstep(0.0, 0.3, dot(uwN, -uwRs));          // faces turned away from the light get none
            // outside: not on the water surface itself. Camera under water: every pixel here is under water (see window), and the
            // sky light of a bed barely drops in shallow / medium water, so the depth gate switched the caustics off
            float belowSurf = isUnderwaterFog() ? 1.0 : smoothstep(0.05, 0.6, uwD);
            float reach = lUp > 0.0 ? volShadow(worldPos + uwN * 0.05) : 0.0;   // the shadow map: roofs, overhangs, trees (not needed when there is no sun)
            // ONE caustic function (baked Gerstner-Voronoise tiles, lib/water_caustics.glsl): RGB light (with the dispersion of the HTML) and the bed
            // displacement `slope` (blocks, the Gerstner slope): it is the light / shadow side of the lines and the refraction.
            float tc = waterTime();
            vec2 slope;
            vec3 c0 = waterCausticRGB(uwCu, tc, uwFw, CAUSTIC_CONTRAST, slope);
            float sunOn = lUp * reach * facing * belowSurf;
            vec3 cau = c0 * (1.0 - clamp((slope.x + slope.y) * CAUSTIC_RELIEF, -0.3, 0.3));
            cau = min(cau, vec3(CAUSTIC_MAX));
            vec2 buv;
            // The picture of the bed is bent by the waves everywhere under the surface: in shadow, behind a wall of the sun light, at night, on faces
            // turned away from the sun. Only the caustic LIGHT needs the sun (sunOn); the bend does not (it used to be multiplied by sunOn).
            if (ssrProject(worldPos + vec3(slope.x, 0.0, slope.y) * (CAUSTIC_BEND * belowSurf), buv)) {
                vec3 bp = projToWorld(vec3(ssrUvToNdc(buv), sampleDepth(s_SceneDepth, buv)), u_invViewProj);
                if (length(bp - worldPos) < 0.5 + CAUSTIC_BEND * 4.0) outColor = refractFetch(buv, refrSlide, refrBlur);
            }
            outColor *= mix(vec3(1.0), cau, UW_CAUSTIC_STRENGTH * CAUSTIC_DIRECT_SHARE * sunOn);
        }
#endif

        // light that reaches a surface under water: same attenuation the water pass applies to the bed seen from above
        if (isUnderwaterFog() && !uwThroughSurface) {
#if UW_SEUS
            outColor *= uwSeusDim(uwD);                      // SEUS: sky light of a surface falls very fast with the depth
#else
            outColor *= waterLightAtten(uwD) * waterSceneDarken(uwD, -uwRs.y, dist);
#endif
        }

        // Reflections on smooth / metal surfaces are NOT done here: like Mirai they come from DeferredIndirectSpecular
        // (SSR + sky probe, added by the engine). FINAL_PASS_MIRROR 1 brings back the old in-pass mirror.
#if FINAL_PASS_MIRROR
        // mirror reflections on smooth surfaces
        uvec4 data16 = texelFetch(s_EmissiveAmbientLinearRoughness, ivec2(
            uv * vec2(textureSize(s_EmissiveAmbientLinearRoughness, 0))), 0) & 0xFFFFu;
        float roughness = float(data16.r >> 8) / 255.0;
        float smoothness = pow(1.0 - smoothstep(SSR_ROUGH_START, SSR_ROUGH_END, roughness), SSR_SMOOTH_POWER);
        if (smoothness > 0.002 && !isUnderwaterFog() && !seeThrough) {
            vec4 data = texture(s_ColorMetalnessSubsurface, uv);
            vec3 normal = octToNdirSnorm(texture(s_Normal, uv).rg);
            vec3 f0 = mix(vec3(0.04), toLinear(data.rgb), unpackMetalness(data.a));
            float NdV = clamp01(dot(normal, -viewDir));
            vec3 fresnel = f0 + (1.0 - f0) * pow(1.0 - NdV, 5.0);
            vec3 nRefl = ssrReflectionNormal(ngRaw, normal, viewDir);
            vec3 R = reflect(viewDir, nRefl);

            // The ray march, the previous frame colour at the hit and the temporal anti ghosting are done once by the
            // ScreenSpaceReflections material. Here the reflection is only a sampler read.
#if SSR_PBR_FROM_BUFFER
            vec4 ssr = sampleSSR(s_SSRTexture, uv, texture(s_PreviousFrameAverageLuminance, vec2(0.5)).r);
#else
            // Traced right here (as before the SSR pass existed): the hit colour is the lit scene (DiffuseLighting) at the hit, fogged
            // over the distance of the reflected ray. No SSRTexture, no previous frame, so no feedback loop.
            vec4 ssr = vec4(0.0);
            {
                vec2 hitUv;
                float hitDist;
                float hitConf = clamp(san(traceSSR(s_SceneDepth, s_Normal,
                    worldPos + nRefl * (0.02 + dist * 0.002), R, hitUv, hitDist)), 0.0, 1.0);
                if (hitConf > 0.0) {
                    vec3 hc = max(san(textureLod(s_DiffuseLighting, hitUv, 0.0).rgb), vec3(0.0));
                    hc = applyAerial(hc, R, clamp(san(hitDist), 0.0, 1000.0));
                    ssr = vec4(hdrLimit(hc, HDR_REFL_MAX), hitConf * smoothness);
                }
            }
#endif
            float confidence = ssr.a;

            // rays that hit nothing see the sky, if this surface is open to it
            float skyLight = float(data16.a & 0xFFu) / 255.0;
            float skyVisible = isOverworld(FogSkyBlend.g) ? smoothstep(0.5, 1.0, skyLight) : 0.0;
            // adaptive sky mirror: a ray that missed only reflects the sky when it points up, and the less so the rougher the surface
            // (the sky is not a mirror image on a matte block, only the lobe of the roughness remains)
            skyVisible *= smoothstep(-0.02, SSR_SKY_HORIZON, R.y) * mix(0.35, 1.0, smoothness);
            vec3 skyRefl = skyVisible > 0.0 ? calcAerialColor(R) : vec3(0.0);
#if CLOUD_ENABLED
            if (skyVisible > 0.0 && confidence < 1.0) {
                skyRefl = applyClouds(skyRefl, worldPos, R, 1e6, gl_FragCoord.xy, SubPixelOffset.xy,
                    CLOUD_REFL_STEPS, CLOUD_REFL_LSTEPS);
            }
#endif
            skyRefl = hdrLimit(skyRefl, HDR_REFL_MAX);
            vec3 miss = mix(outColor, skyRefl, skyVisible);
            vec3 hitColor = san(ssr.rgb);   // already fogged: it is the previous frame colour at the hit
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

#endif

        float airDist = dist;
#if UW_OUTSIDE_FOG
        if (seeThrough) {
            // water leg: same fog function as when the camera dives, along the path the light really took
            vec3 bedColor = outColor * waterLightAtten(uwD) * waterSceneDarken(uwD, -uwRs.y, waterPath * WATER_FOG_DENSITY);
#if WATER_MIRAI_EXTINCTION
            {
                // applyWaterFog already multiplies by the pack transmittance exp(-WATER_SIGMA_T * path): add only what Mirai's
                // coefficient takes on top of it, so the total transmittance of the bed is exactly exp(-WATER_EXTINCTION_COEFFICIENTS * path)
                vec3 extMirai = WATER_EXTINCTION_COEFFICIENTS * WATER_EXTINCTION_SCALE;
                bedColor *= exp(-max(extMirai - WATER_SIGMA_T, vec3(0.0)) * (waterPath * WATER_FOG_DENSITY));
            }
#endif
            outColor = applyWaterFog(bedColor, waterPath * WATER_FOG_DENSITY, waterDir);
            outColor *= mix(WATER_CENTER_TINT, vec3(1.0), pow(1.0 - clamp01(-pixelRay.y), WATER_CENTER_POWER));
#if WATER_FULL_ALPHA
            // the same colour as water with nothing behind it (the sky branch below), so the bed and the open sea join without an edge
            outColor = mix(outColor, waterFogColor(refract(pixelRay, vec3(0.0, 1.0, 0.0), 1.0 / WATER_IOR)), waterOpaque);
#endif
#if WATER_MIRROR_FINAL
            if (wdReal) outColor = waterMirror(outColor, uv0, waterSurfPos, pixelRay, surfDistOut, surfYAbs);
#endif
        }
#endif
        if (uwThroughSurface) {
#if UW_CLASSIFY_MIRAI
            // air: the same shading as above the water (air fog over the whole distance, no water medium)
            g_airOnly = true;
            vec3 uwAirCol = applyAerial(outColor, viewDir, dist);
            g_airOnly = false;
            outColor = mix(uwAirCol, applyWaterFog(uwAirCol, surfDist, viewDir), UW_DRY_WATER_TINT);
#else
            // only the leg inside the water is fogged; the terrain beyond the surface keeps its own (air) colour
            outColor = applyWaterFog(outColor, surfDist, viewDir);
#endif
        } else {
            outColor = applyAerial(outColor, viewDir, airDist);
        }
    } else {
        outColor = calcSkyOrFogColor(viewDir);
        // seen from outside: water with nothing behind it shows the water medium (as under water), not the sky
        if (wdReal) {
            outColor = waterFogColor(refract(viewDir, vec3(0.0, 1.0, 0.0), 1.0 / WATER_IOR));
#if WATER_MIRROR_FINAL
            // Nothing lies behind this water (open sea, past the end of the terrain): it is the same surface as the water above the bed, with
            // the same Fresnel weight. It used to get the bare water colour, so the mirror only existed over the terrain under the water.
            outColor = waterMirror(outColor, uv0, waterSurfPos, viewDir, length(waterSurfPos), surfYAbs);
#endif
            outColor = applyAerial(outColor, viewDir, length(waterSurfPos));   // haze of the air leg, as for the water over a bed
        }
    }

#if CLOUD_ENABLED
    if (isOverworld(FogSkyBlend.g) && !isUnderwaterFog()) {
        outColor = applyClouds(outColor, vec3(0.0), viewDir, depth < 1.0 ? dist : 1e6,
            gl_FragCoord.xy, SubPixelOffset.xy, CLOUD_STEPS, CLOUD_LSTEPS);
    }
#endif

#if VOL_ENABLED
    // Volumetric rays (air haze or dense blue water, one march, see lib/volumetric_rays.glsl), jittered per frame for the TAA.
    // Mirai: the volume is sampled where (!isWaterbody ^^ camera under water): under water only inside the water body. Air pixels (land above the
    // water) get no water shafts; the sky seen through the window gets them over a fixed length (UW_RAY_SKY_LEN), the shafts themselves come from the
    // sun through the shadow map (volShadow), not from a water height.
    if (isOverworld(FogSkyBlend.g) && (UW_RAY_IN_TIR != 0 || !windowTIR) && !(isUnderwaterFog() && uwThroughSurface)) {
        bool uwRay = isUnderwaterFog();
        float cloudVis = 1.0;   // clouds in front of the pixel hide the haze / shafts behind them
#if CLOUD_ENABLED
        if (!uwRay) cloudVis = mix(VOL_CLOUD_VIEW_MIN, 1.0, gCloudViewT);
#endif
        float rayLen = depth < 1.0 ? dist : (uwRay ? VOL_UW_MAX_DIST : VOL_MAX_DIST);
        outColor += volSceneRays(viewDir, rayLen, depth < 1.0 ? dist : 1e6, v_absorbColor, cloudVis,
            gl_FragCoord.xy, SubPixelOffset);
    }
#endif

    outColor = preExposeLighting(outColor,
        texture(s_PreviousFrameAverageLuminance, vec2(0.5)).r);

    outColor = san(outColor);   // NaN / Inf guard, per channel
    fragData0 = vec4(outColor, 1.0);
#if UW_DETECT_DEBUG
    {
        vec2 f = v_texcoord0;
        float vals[4] = float[4](FogAndDistanceControl.x, FogAndDistanceControl.y, FogAndDistanceControl.z, FogAndDistanceControl.w);
        for (int k = 0; k < 4; k++) {
            if (f.y > 0.03 + 0.045 * float(k) && f.y < 0.03 + 0.045 * float(k) + 0.035 && f.x > 0.03 && f.x < 0.33) {
                float frac = clamp((log2(max(vals[k], 1e-5)) / 3.3219 + 5.0) / 8.0, 0.0, 1.0);
                bool on = (f.x - 0.03) / 0.3 < frac;
                fragData0.rgb = on ? (vals[k] < UW_DETECT_START_MAX ? vec3(0.0, 1.0, 0.0) : vec3(1.0)) : vec3(0.1);
            }
        }
        // kotak: 1 isUnderwaterFog, 2 WaterDepth valid (setelah pemeriksaan), 3 mask badan air di tengah layar, 4 FogColor
        if (f.x > 0.35 && f.x < 0.40) {
            if (f.y > 0.03 && f.y < 0.075) fragData0.rgb = isUnderwaterFog() ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
            else if (f.y > 0.08 && f.y < 0.125) fragData0.rgb = wdOk ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
            else if (f.y > 0.13 && f.y < 0.175) fragData0.rgb = waterBodyAt(vec2(0.5)) ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
            else if (f.y > 0.18 && f.y < 0.225) fragData0.rgb = FogColor.rgb;
        }
    }
#endif
#if UW_SURF_DEBUG
    if (uwThroughSurface) fragData0.rgb = mix(fragData0.rgb, vec3(0.0, 1.0, 0.0), 0.5);
    else if (window) fragData0.rgb = mix(fragData0.rgb, wdOk ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.0, 1.0), 0.5);
#endif
#if WATER_BED_DEBUG
    {
        vec3 dbg = fragData0.rgb;
        if (seeThrough) {
            dbg = preExposeLighting(vec3(0.0, exp(-0.2 * waterPath), 0.0), texture(s_PreviousFrameAverageLuminance, vec2(0.5)).r);
        } else if (!isUnderwaterFog() && waterBodyAt(uv0)) {
            dbg = preExposeLighting(vec3(1.0, 0.0, 1.0), texture(s_PreviousFrameAverageLuminance, vec2(0.5)).r);
        }
        fragData0.rgb = dbg;
    }
#endif
#if REFRACT_DEBUG
    if (seeThrough) fragData0.rgb = mix(fragData0.rgb, refrFound ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.0, 1.0), 0.6);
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
