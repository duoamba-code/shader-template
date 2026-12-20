#ifndef WATER_MEDIUM_INCLUDED
#define WATER_MEDIUM_INCLUDED

// ---------------------------------------------------------------------------------------------
// Water as a participating medium (physically based fog for everything seen THROUGH water).
//
// ONE set of functions is used both when the camera is inside the water (fog.glsl: applyAerial,
// calcSkyOrFogColor, ...) and when the camera is outside and looks at the bed through the surface
// (deferred_water.glsl). Same coefficients, same in-scatter light, same formula: the fog of a
// given path length through water is identical from both sides.
//
//   transmittance   T = exp(-sigmaT * d)                      sigmaT = sigmaA + sigmaS   (Beer-Lambert)
//   in-scatter      L = Lmedium * (sigmaS / sigmaT) * (1 - T) single scattering, isotropic
//   fogged colour     = colour * T + L
//
// The game's own distance fog is NOT used under water any more.
//
// Needs gLig / gWet (setupAtmosphere) and atmSunlightColor() (atmosphere.glsl): include after it.
// ---------------------------------------------------------------------------------------------
#define WATER_SIGMA_A vec3(0.100, 0.032, 0.020)   // absorption per block (red dies first)
#define WATER_SIGMA_S vec3(0.015, 0.035, 0.050) // scattering per block (blue scatters most)
#define WATER_SIGMA_T (WATER_SIGMA_A + WATER_SIGMA_S)
#define WATER_SKY_BLOCKS 15.0      // water depth (blocks) at which the sky light reaches 0
#define WATER_SUN_PATH 0.35        // share of the vertical depth that counts for the light reaching a surface
#define WATER_MED_GAIN 0.48        // brightness of the in-scattered light (the medium radiance)
#define WATER_MED_SUN 3.0          // sun share of the light entering the water
#define WATER_MED_SKY 1.0          // sky share

float waterAvg(vec3 v) { return dot(v, vec3(1.0 / 3.0)); }

vec3 waterTransmittance(float d) {
    return exp(-WATER_SIGMA_T * max(d, 0.0));
}

// Light that reaches a surface at depth `depth` blocks below the water level (illumination, not view fog).
vec3 waterLightAtten(float depth) {
    return exp(-WATER_SIGMA_A * max(depth, 0.0) * WATER_SUN_PATH);
}

// Extra darkening of everything below the surface, from the sun: the bent sun ray travels depth / sin(elevation) blocks through the
// water before it reaches a point (low sun = long path = dark), red dies first. Used for the camera inside AND outside the water.
// The fog takes over what it hides: where the water in front of the point is already thick (fogPath) the scene is not darkened
// a second time, only as much as the fog still lets it show.
#define WATER_DARKEN_STRENGTH 0.85   // 0 = off, 1 = full
#define WATER_DARKEN_RATE 0.9        // extinction of the sun path per block (times WATER_SIGMA_T)
vec3 waterSceneDarken(float depth, float sunDown, float fogPath) {
    float path = max(depth, 0.0) / max(sunDown, 0.15);
    vec3 dark = exp(-WATER_SIGMA_T * path * WATER_DARKEN_RATE);
    dark = mix(vec3(1.0), dark, WATER_DARKEN_STRENGTH);
    float visible = waterAvg(waterTransmittance(fogPath));   // 1 = no fog in front, 0 = the fog hides the scene
    return mix(vec3(1.0), dark, visible);
}

// Radiance of the water body (what the scattering particles send to the eye), per unit (sigmaS / sigmaT).
// dir = direction the camera looks / the ray travels: the medium is a bit brighter looking up.
vec3 waterMediumLight(vec3 dir) {
    float sunUp = smoothstep(0.0, 0.25, gLig.y);
    vec3 sun = atmSunlightColor(gLig) * sunUp * (0.35 + 0.65 * max(gLig.y, 0.0)) * WATER_MED_SUN;
    vec3 sky = vec3(0.30, 0.38, 0.52) * (0.15 + 0.85 * smoothstep(-0.1, 0.3, gLig.y)) * WATER_MED_SKY;
    float rain = 1.0 - 0.5 * gWet;
    float dirK = mix(0.75, 1.15, clamp(dir.y * 0.5 + 0.5, 0.0, 1.0));
    vec3 night = vec3(0.006, 0.009, 0.016) * (1.0 - smoothstep(-0.22, 0.02, gLig.y));
    return (sun + sky) * rain * dirK * WATER_MED_GAIN + night;
}

// Colour of water seen at infinite distance (nothing behind it): what the medium alone shows.

vec3 waterFogColorPlain(vec3 dir) {
    return waterMediumLight(dir) * (WATER_SIGMA_S / WATER_SIGMA_T);
}

// In-scattered radiance along a path of d blocks.
vec3 waterInscatter(float d, vec3 dir) {
    return waterMediumLight(dir) * (WATER_SIGMA_S / WATER_SIGMA_T) * (1.0 - waterTransmittance(d));
}

// Direct light is the brightest part of a lit surface (HDR) and used to punch through the fog far away. The part of the
// colour above 1.0 (the sun) is attenuated faster than the ambient part, so the distance fog stays on top of it.
#define WATER_DIRECT_EXTRA 0.07      // extra extinction per block for the HDR (direct light) share of a colour

vec3 waterSoftenDirect(vec3 color, float d) {
    float l = max(dot(color, vec3(0.2126, 0.7152, 0.0722)), 1e-4);
    float over = max(l - 1.0, 0.0);
    float k = exp(-WATER_DIRECT_EXTRA * max(d, 0.0));
    return color * ((min(l, 1.0) + over * k) / l);
}

// ---------------------------------------------------------------------------------------------
// Camera UNDER water: the look of SEUS Renewed (WaterFog in composite2.fsh), measured relative to this pack's exposure.
//   fog colour : hue (0.05, 0.8, 1.0), darker looking down (dot(view, up) * 0.5 + 0.5), dimmed by the light at the eye
//                (SEUS: eyeBrightnessSmooth.y / 240) and shifted to blue the deeper the eye is, a glow towards the sun
//   fog amount : visibility = exp(-d * 0.05)   (SEUS: fogDensity 0.2 * 0.5 under water, over the half distance)
//   scene tint : colour * pow((0.4, 0.75, 1.0) * 0.99, d * 0.125 + 0.25), mixed to the fog colour with `visibility`
//   surfaces   : sky light of SEUS (CurveBlockLightSky, 1 - (1 - L)^0.45 cubed) for the ambient share, sqrt(L) for the sun share
// Only used while g_uwCam is true (set by initAtmosphere); seen from outside the physical medium above is used, unchanged.
// ---------------------------------------------------------------------------------------------
#define UW_SEUS 1                 // 1 = SEUS look under water, 0 = the medium above
#define UW_FOG_HUE vec3(0.05, 0.80, 1.00)
#define UW_FOG_BRIGHT 0.22        // brightness of the fog colour, times the luminance of the medium light (day / night / rain follow it). Old fog was ~0.45
#define UW_FOG_DENSITY 0.17       // visibility = exp(-d * this). 0.05 was SEUS, 0.10 fix 82; 0.17 (fix 84) = the fog starts closer: 1% visibility at 27 blocks (was 46)
#define UW_ABSORB_TINT vec3(0.396, 0.7425, 0.99)   // vec3(0.4, 0.75, 1.0) * 0.99
#define UW_ABSORB_RATE 0.125      // exponent per block of distance
#define UW_ABSORB_BASE 0.25       // exponent at zero distance
#define UW_DEPTH_TINT vec3(0.396, 0.7128, 0.99)    // vec3(0.4, 0.72, 1.0) * 0.99: the fog turns blue / dark with the depth of the eye
#define UW_EYE_BLOCKS 15.0        // blocks below the surface where the light at the eye reaches 0
#define UW_SUN_SCATTER 4.0        // glow of the fog towards the sun (SEUS: scatter * 16 * sun colour)
#define UW_SCATTER_MAX 8.0
#define UW_SUN_IOR 1.33
#define UW_DIM_STRENGTH 1.0       // 0 = surfaces under water as before, 1 = SEUS sky light curve
#define UW_DIM_SUN_SHARE 0.5      // share of the surface light that comes from the sun (sqrt(L)); the rest is sky light (SEUS curve, very dark with depth)
#define UW_DIM_MIN 0.01
#define UW_FOG_DOWN_MIN 0.45      // floor of the 'darker looking down' factor (SEUS: dir.y * 0.5 + 0.5, i.e. black straight down)
#define UW_EYE_MIN 0.30           // floor of the light at the eye (the depth is estimated per frame, lib/water_surface_y.glsl; this keeps a wrong estimate from turning the fog black)

bool g_uwCam = false;             // camera under water (set in initAtmosphere)
float g_uwEye = 1.0;              // 0..1 light at the camera (set by the pass: uwEyeLight(blocks below the surface))

float uwEyeLight(float camDepthBlocks) {
    return clamp(1.0 - max(camDepthBlocks, 0.0) / UW_EYE_BLOCKS, UW_EYE_MIN, 1.0);
}

// light on a surface `depth` blocks under the water (SEUS sky light curve): 1 at the surface, dark quickly with depth
float uwSeusDim(float depth) {
    float L = clamp(1.0 - max(depth, 0.0) / WATER_SKY_BLOCKS, 0.0, 1.0);
    float amb = pow(1.0 - pow(1.0 - L, 0.45), 3.0);
    float sun = sqrt(L);
    float d = mix(amb, sun, UW_DIM_SUN_SHARE);
    return mix(1.0, max(d, UW_DIM_MIN), UW_DIM_STRENGTH);
}

vec3 uwSeusFogColor(vec3 dir) {
    vec3 med = waterMediumLight(dir);
    float lum = dot(med, vec3(0.2126, 0.7152, 0.0722));
    float upK = max(dir.y * 0.5 + 0.5, UW_FOG_DOWN_MIN);
    vec3 col = UW_FOG_HUE * (lum * UW_FOG_BRIGHT * upK);
    // glow towards the sun: the sun ray inside the water against the view direction
    vec3 sunW = refract(-gLig, vec3(0.0, 1.0, 0.0), 1.0 / UW_SUN_IOR);
    float scat = 1.0 / (clamp(dot(sunW, dir) * 0.5 + 0.5, 0.0, 1.0) * 20.0 + 0.1);
    float sunK = smoothstep(0.0, 0.25, gLig.y) * (1.0 - 0.95 * gWet);
    col *= 1.0 + min(scat * UW_SUN_SCATTER, UW_SCATTER_MAX) * sunK;
    col *= g_uwEye;
    col *= pow(UW_DEPTH_TINT, vec3(0.2 + (1.0 - g_uwEye)));
    return col;
}

// Colour of water seen at infinite distance: the SEUS fog colour while the camera is under water, else the medium alone.
vec3 waterFogColor(vec3 dir) {
#if UW_SEUS
    if (g_uwCam) return uwSeusFogColor(dir);
#endif
    return waterFogColorPlain(dir);
}

vec3 applyWaterFog(vec3 color, float d, vec3 dir) {
    color = waterSoftenDirect(color, d);
#if UW_SEUS
    if (g_uwCam) {
        float dd = max(d, 0.0);
        float vis = exp(-dd * UW_FOG_DENSITY);
        vec3 tint = pow(UW_ABSORB_TINT, vec3(dd * UW_ABSORB_RATE + UW_ABSORB_BASE));
        return mix(uwSeusFogColor(dir), color * tint, vis);
    }
#endif
    return color * waterTransmittance(d) + waterInscatter(d, dir);
}

// Fresnel of the water surface seen FROM BELOW (water -> air), unpolarised, exact: 1.0 beyond the critical
// angle (total internal reflection). nDotV = cos of the angle to the surface normal.
float waterFresnelFromBelow(float nDotV, float ior) {
    float sin2t = ior * ior * (1.0 - nDotV * nDotV);
    if (sin2t >= 1.0) return 1.0;
    float cosT = sqrt(1.0 - sin2t);
    float rs = (ior * nDotV - cosT) / (ior * nDotV + cosT);
    float rp = (ior * cosT - nDotV) / (ior * cosT + nDotV);
    return clamp(0.5 * (rs * rs + rp * rp), 0.0, 1.0);
}

#endif
