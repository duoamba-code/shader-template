#ifndef COMMON_INCLUDED
#define COMMON_INCLUDED

#define EPS_4 1e-4
#define EPS_5 1e-5
#define EPS_6 1e-6

#define PI 3.14159265359
#define HALF_PI 1.57079632679
#define INV_PI 0.31830988618

#define LUMA_REC709 vec3(0.2126, 0.7152, 0.0722)
#define MIDDLE_GRAY 0.18

#define AMBIENT_LIGHT_MULTIPLIER 1.0
#define SKY_AMBIENT_MULTIPLIER 0.6
#define BLOCK_AMBIENT_MULTIPLIER 1.0
#define EMISSIVE_MATERIAL_INTENSITY 2.5

// ---- PBR tunables -------------------------------------------------------
#define SPECULAR_INTENSITY 1.0       // multiplier for all specular (direct + ambient)
#define MIN_ROUGHNESS 0.2            // lower = sharper but flickers more with TAA
#define SPECULAR_MAX 6.0             // hard cap per light, kills TAA fireflies

// ---- Normal-map relief / lighting tunables ------------------------------
#define NORMAL_STRENGTH 1.25         // >1 exaggerates normal / height maps
#define USE_VANILLA_AO 0             // 0 = vanilla AO removed (ambient + specular occlusion)
#define DIRECT_DIFFUSE_LAMBERT 1     // 1 = true Lambert on the normal-mapped normal, 0 = soft wrap
#define RELIEF_BLOCK_STRENGTH 0.85   // how strongly bumps facing away from the light block it
#define SHADOW_LAMBERT_STRENGTH 0.55 // sky ambient inside shadow is multiplied by Lambert (0 = off)
#define SHADOW_SKY_KEEP 0.60         // share of the sky ambient that is left INSIDE shadow (0.60 = shadows 40% darker; 1 = unchanged)
#define HEMI_AMBIENT_STRENGTH 0.45   // normal-based sky ambient (replaces vanilla face shading)

// ---- Light balance / exposure / look ------------------------------------
// Scene-referred (HDR) light levels. The sun is ~10x stronger than the sky ambient, so shadows are
// genuinely darker than lit areas and the auto exposure decides how bright the picture ends up.
#define SUN_INTENSITY 3.0            // peak sun illuminance (linear, ambient is ~0.3)
#define ENGINE_AMBIENT_FLOOR 0.10    // share of AmbientLightParams.a kept as minimum ambient
#define SKY_SATURATION 0.78          // daytime sky saturation (1 = raw atmosphere, lower = less intense blue)
#define SKY_INTENSITY 1.7            // sky / aerial fog radiance (compensates the tonemap)
#define SUNMOON_DISC_INTENSITY 3.0   // sun and moon textures
#define STARS_INTENSITY 2.0

// Auto exposure (eye adaptation) from the engine's average luminance of the previous frame:
// bright sunlit view -> exposure goes down, view into shadow / dark -> exposure goes up.
#define AUTO_EXPOSURE 1
#define EXPOSURE_TARGET 0.35         // luminance that is left unchanged (higher = darker image)
#define EXPOSURE_ADAPT 0.55          // 0 = off, 1 = full normalisation
#define EXPOSURE_MIN 0.6
#define EXPOSURE_MAX 1.5

// Tonemap: Uncharted-2 (Hable) filmic curve, warm white balance.
#define TONEMAP_EXPOSURE_BIAS 2.0    // image brightness
#define TONEMAP_SATURATION 1.06
#define WARM_WHITE_BALANCE vec3(1.05, 1.0, 0.90)

// Debug: 1 = tint the ambient pass by detected dimension branch
// (overworld = none, nether = red, end = magenta). If the screen flashes red/magenta at night
// while moving, the dimension detection (FogSkyBlend.g) is the flicker source.
#define DEBUG_DIMENSION_TINT 0

// ---- Night -----------------------------------------------------------------------------------
#define ADAPT_BLOCK_BOOST 1.8         // max lift of WEAK block light (torches, lava...) where it is dark (see adaptBlockLight)
#define ADAPT_DARK_LOW 0.02           // sky light (luminance) at and below which a pixel counts as fully dark
#define ADAPT_DARK_HIGH 0.18          // sky light at and above which the pixel is lit by the sky: no lift
#define BLOCK_GLOW 2.8               // block light strength where the sky gives little light (night, caves)
#define BLOCK_GLOW_CORE 1.2          // extra glow close to the light source
#define BLOCK_GLOW_TINT vec3(1.08, 0.97, 0.84)
#define ADAPT_KNEE 0.8                // block light level above which nothing is lifted (near the torch stays as it is)
#define NIGHT_AMBIENT_FLOOR_KEEP 0.10 // share of the engine ambient floor kept at night (low = darker caves / interiors, clearer lightmap)

// 0 = day / dusk, 1 = night. From the signed sun height (the same curve calcBaseLighting uses).
float nightFromSunHeight(float h) {
    return 1.0 - smoothstep(-0.22, 0.02, h);
}

float clamp01(float x) { return clamp(x, 0.0, 1.0); }
vec3 clamp01(vec3 x) { return clamp(x, vec3(0.0), vec3(1.0)); }

// NaN / Inf scrubbers. A NaN fails both comparisons, so it becomes 0. NaN * 0 is still NaN (mix(a, NaN, 0.0) is NaN),
// so scrub a value BEFORE it is blended, not after.
float san(float x) { return (x > -1e6 && x < 1e6) ? x : 0.0; }
vec3 san(vec3 x) { return vec3(san(x.x), san(x.y), san(x.z)); }

// Vanilla AO is baked in the vertex color (corner AO + per-face shading). It is ignored unless
// USE_VANILLA_AO is 1; the hemisphere ambient replaces the per-face shading.
float vanillaAOTerm(float ao) {
#if USE_VANILLA_AO
    return ao;
#else
    return 1.0;
#endif
}

float linearstep(float edge0, float edge1, float x) {
    return clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0);
}

#define DEFAULT_F0 vec3(0.04)
#define GLASS_F0 vec3(0.07)
#define WATER_F0 vec3(0.14)
// Fix 92: 1 = the WATER pipeline (which pixel is water, the medium under water, the water surface pass, the water reflection) is Mirai, exactly:
//   final pass : isWaterbody = SpecularLighting.r < 1 (caustics pass mask); under water + waterbody = exp(-extinction * dist) + scattering; outside the mask = air fog
//   water pass : specular glint + air fog + clouds, alpha 0.5 (from below: smoothstep of the refracted normal)
//   indirect   : water surface = SSR + sky probe (above), SSR only (below), straight from the SSR texture
// No WaterDepth, no refraction, no Snell window, no surface height estimate, no mirror made by the final pass. 0 = the fix 91 pipeline (all of it is still in the files).
#define WATER_MIRAI_EXACT 1
// Fix 93: the indirect specular (SSR + probe) is ADDED to the lit scene in the final pass, BEFORE the water pass blends over it with alpha
// (0.5 from above, up to 1 from below at the Snell window / total reflection). That overlay multiplied the SSR on the water by (1 - alpha), the
// two alphas fought. DeferredIndirectSpecular now writes the water reflection divided by (1 - alpha), with exactly the alpha of the water pass
// (same formula, same pixels), so after the overlay the reflection is whole. The alpha from below is capped (WATER_UW_ALPHA_MAX) to keep the gain finite.
#define WATER_ALPHA_COMP 1          // 0 = off (SSR on water dimmed by the overlay, as in fix 92)
#define WATER_UW_ALPHA_MAX 0.9      // alpha from below never goes above this (gain 1 / (1 - 0.9) = 10 at most)
#define WATER_ABOVE_ALPHA 0.5       // alpha of the water pass seen from above
#define WATER_MIRAI_F0 vec3(0.02)
#define WATER_MIRAI_SCATTERING vec3(0.000203, 0.060810, 0.135335)

float luminance(vec3 color) {
    return dot(color, LUMA_REC709);
}

// Night amount from the colour of the sky ambient (calcBaseLighting makes it dark at night): usable by
// any shader that only has the scatter colour and no sun direction.
float nightFromScatter(vec3 scatterColor) {
    return 1.0 - smoothstep(0.05, 0.20, luminance(scatterColor));
}

// Adaptive block light (like the eye getting used to the dark): the lift depends on how dark THIS pixel is,
// not on the time of day. Daylight outdoors: no change. Night outdoors, caves, shade deep indoors: weak block
// light is lifted so the lightmap stays readable, while strong light right next to the torch is left alone
// (soft knee), so nothing blows out. scatterColor = sky ambient colour, skyLightmap = 0..1.
vec3 adaptBlockLight(vec3 blockAmbient, vec3 scatterColor, float skyLightmap) {
    float skyLum = luminance(scatterColor) * skyLightmap * skyLightmap;       // light the sky gives this pixel
    float dark = 1.0 - smoothstep(ADAPT_DARK_LOW, ADAPT_DARK_HIGH, skyLum);
    float level = max(blockAmbient.r, max(blockAmbient.g, blockAmbient.b));
    float knee = 1.0 - smoothstep(0.0, ADAPT_KNEE, level);                     // weak light lifts more
    vec3 adapted = blockAmbient * (1.0 + (ADAPT_BLOCK_BOOST - 1.0) * dark * knee);
    // lamps and torches "light up" in the dark; unchanged in daylight
    float core = clamp(level, 0.0, 1.0);
    core *= core * core;
    vec3 glow = adapted * BLOCK_GLOW_TINT * (BLOCK_GLOW + BLOCK_GLOW_CORE * core);
    return mix(adapted, glow, dark);
}

float colorAvg(vec3 color) {
    return (color.r + color.g + color.b) / 3.0;
}

vec3 saturation(vec3 color, float val) {
    return mix(vec3(luminance(color)), color, val);
}

vec3 fromLinear(vec3 color) {
    color = max(color, vec3(0.0));
    return mix(
        12.92 * color,
        pow(color, vec3(1.0 / 2.4)) * 1.055 - 0.055,
        step(0.0031308, color)
    );
}

vec3 toLinear(vec3 color) {
    color = max(color, vec3(0.0));
    return mix(
        color * 0.07739938080495356,
        pow((color + 0.055) * 0.9478672985781990521327, vec3(2.4)),
        step(0.040449936, color)
    );
}

// HDR limiter: NaN / negative -> 0, and the brightest channel is capped while keeping the hue.
// The sun peak of the atmosphere reaches ~1e5: stored in the HDR buffer one channel overflows to Inf
// (seen as cyan / coloured spots where metal or glass mirrors the sun).
#define HDR_MAX 60.0        // scene units, well above the point where the tonemap is white
#define HDR_REFL_MAX 24.0   // reflected sky / sun (lower = fewer fireflies)
vec3 hdrLimit(vec3 c, float maxValue) {
    c = vec3(c.x > 0.0 ? min(c.x, 1e6) : 0.0,
             c.y > 0.0 ? min(c.y, 1e6) : 0.0,
             c.z > 0.0 ? min(c.z, 1e6) : 0.0);
    float m = max(c.x, max(c.y, c.z));
    return m > maxValue ? c * (maxValue / m) : c;
}

// every material writes its colour through here, so the limiter covers all passes
vec3 preExposeLighting(vec3 color, float luminance) {
    return min(hdrLimit(color, HDR_MAX) * (MIDDLE_GRAY / max(luminance, 1e-4) + EPS_5), vec3(60000.0));
}

vec3 unExposeLighting(vec3 color, float luminance) {
    return color / (MIDDLE_GRAY / luminance + EPS_5);
}

float sampleDepth(sampler2D depthtex, vec2 uv) {
#if TRANSPILE_TARGET__GLSL
    return textureLod(depthtex, uv, 0.0).r * 2.0 - 1.0;
#else
    return textureLod(depthtex, uv, 0.0).r;
#endif
}

// Dimension detection.
// FogSkyBlend.g is NOT a stable dimension id: at night it briefly lands in the Nether/End
// bands for a few frames, which switches lighting to the Nether (flat, bright, no direct
// light) or End (almost black) branch -> the flicker seen in-game.
// FORCE_OVERWORLD = 1 disables the detection and always uses overworld lighting.
// Set it to 0 only if you need real Nether/End lighting (expect flicker to come back).
#define FORCE_OVERWORLD 1

#if FORCE_OVERWORLD
bool isNetherworld(float val) { return false; }
bool isEndworld(float val) { return false; }
bool isOverworld(float val) { return true; }
#else
bool isNetherworld(float val) { return val > 0.15 && val < 0.25; }
bool isEndworld(float val) { return val > 0.25 && val < 0.35; }
bool isOverworld(float val) { return !isNetherworld(val) && !isEndworld(val); }
#endif

#endif
