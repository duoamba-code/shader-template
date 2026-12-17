#ifndef ATMOSPHERE_INCLUDED
#define ATMOSPHERE_INCLUDED

// Analytic atmosphere: sky = sun + moon scattering + stars, the Mie phase of the sun is part of it.
// atmAerialWeight() (from phaseSunZenith) drives the aerial perspective. Its Mie part is not used here,
// it lives in the volumetric light (lib/volumetric_rays.glsl).

#include "common.glsl"

#define ATM_STARS 1              // 0 = no procedural stars (if they double up with the game's stars)
#define ATM_SUN_PATH_BRIGHT 2.0  // lower = brighter atmosphere
#define ATM_MOON_BRIGHT 0.12     // night sky brightness (1.0 = the original code, looks like early morning)
#define ATM_MOON_TINT vec3(0.70, 0.85, 1.15)   // cool night colour

const vec3 atmLum = vec3(0.2125, 0.7154, 0.0721);
const vec3 atmRayleigh = vec3(0.15, 0.42, 0.99);
const float atmAirDensity = 0.057;
const float atmAirFalloff = 0.3;
const float atmAirDepth = 80.0;

// signed sun direction (y < 0 at night), rain amount (0..1) and underwater flag (0/1)
vec3 gLig;
float gWet;
float gUw;

void setupAtmosphere(vec3 sunDir, float wet, float underwater) {
    gLig = normalize(sunDir);
    gWet = clamp(wet, 0.0, 1.0);
    gUw = underwater;
}

float atmSafeSigned(float x, float e) { return abs(x) < e ? (x < 0.0 ? -e : e) : x; }

vec3 atmFixCol(vec3 x) {
    x = pow(max(x, vec3(0.0)), vec3(1.0 / 1.52));
    return 1.0 - exp2(-x);
}

float atmSmoothMin(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}
float atmSmoothMax(float a, float b, float k) { return -atmSmoothMin(-a, -b, k); }

float atmPhaseMie(float g, float c, float c2) {
    float g2 = g * g;
    float d = max(1.0 + g2 - 2.0 * g * c, 1e-5);
    return 1.5 * (1.0 - g2) * (1.0 + c2) / ((2.0 + g2) * d * sqrt(d));
}

float atmLobe(float x, float g, float k) {
    float g2 = g * g;
    float n = log2((g2 * -0.25 + 0.25) * k);
    return exp2(log2(-2.0 * g * x + 1.0 + g2) * -1.5 + n);
}
float atmPhase2Lobes(float x) { return atmLobe(x, 0.64, 0.8) + atmLobe(x, -0.4, 0.2); }

float atmRandom3(vec3 p) {
    float z = fract(sin(p.z * 91.3458) * 47453.5453);
    return fract(sin(dot(p.xy + z, vec2(12.9898, 78.233))) * 43758.5453);
}

// (exp(x) - 1) / x, stable around x = 0
float atmExpm1c(float x) {
    if (abs(x) < 0.02) return 1.0 + x * (0.5 + x * (1.0 / 6.0 + x * (1.0 / 24.0)));
    return (exp(x) - 1.0) / x;
}
vec3 atmExpm1c(vec3 x) { return vec3(atmExpm1c(x.x), atmExpm1c(x.y), atmExpm1c(x.z)); }

void atmScatter(vec3 extinction, float L, float v, float f, float D, float norm,
    out vec3 opticalDepth, out vec3 multiScatter) {
    vec3 c = extinction * atmAirDensity;
    float x = clamp(f * v * D, -80.0, 80.0);
    float g = atmExpm1c(-1000.0 * f * L);
    float u = 1.0 - 1000.0 * f * v * g;
    vec3 term1 = exp(-clamp(c * (D * atmExpm1c(x) + 1000.0 * g) * exp(-x), vec3(0.0), vec3(80.0)));
    vec3 q = clamp(c * (D * atmExpm1c(-x)), vec3(0.0), vec3(80.0));
    opticalDepth = (norm / extinction) * term1 * q * atmExpm1c(clamp(q * u, vec3(-80.0), vec3(80.0)));
    multiScatter = (1.0 - exp(-q)) / extinction;
}

vec3 atmAbsorption(vec3 direction, float depth) {
    if (direction.y < 0.0 && depth > 10.0) return vec3(0.0);
    float mie = 0.015 + gWet;
    float falloffView = atmSafeSigned(atmAirFalloff * direction.y, 1e-4);
    float e = clamp(falloffView * depth, -80.0, 80.0);
    float integral = atmAirDensity * (1.0 - exp(-e)) / falloffView;
    return exp(clamp(-(atmRayleigh + mie) * integral, vec3(-80.0), vec3(0.0)));
}

vec3 atmSunlightColor(vec3 sunDirection) {
    vec3 color = atmAbsorption(sunDirection, atmAirDepth);
    color *= clamp(sunDirection.y * 20.0, 0.0, 1.0);
    return color * exp2(-atmRayleigh * 0.2);
}

vec3 atmMoonStars(vec3 rayDirection, vec3 lightDirection) {
    vec3 starColor = vec3(dot(atmLum, atmSunlightColor(-lightDirection)));
    return starColor * step(0.997, atmRandom3(floor(rayDirection * 256.0)));
}

vec3 atmScene(vec3 rayDirection, vec3 lightDirection, float mieAmount) {
    bool uw = gUw > 0.5;
    float depth = atmAirDepth;
    float viewY = rayDirection.y;
    float viewLight = dot(rayDirection, lightDirection);
    float viewLight2 = viewLight * viewLight;

    float lightY = max(atmSmoothMax(0.01, lightDirection.y, 0.07) * mix(0.52, 0.01, gUw), 1e-4);
    viewY = pow(abs(viewY), 1.0 + clamp(-viewLight * 0.5 + 0.5, 0.0, 1.0)
        * 0.0005 / (lightY + 0.0005)) * sign(viewY);

    float floorDistance = min(depth, 1.5 / max(-rayDirection.y + 0.018, 0.018));
    float energyFade = exp(min(0.0, lightDirection.y) * 100.0);
    float falloff = max(0.025, atmAirFalloff
        - (-viewLight * 0.5 + 0.5) * max(0.0, -lightDirection.y + 0.01) * 4.0);

    if (!uw && rayDirection.y < 0.0) depth = floorDistance;
    if (uw) depth *= 0.25;

    float mie = 0.015 + gWet * 0.5;
    mie += 0.007 / (clamp(rayDirection.y, 0.0, 1.0) + (uw ? 0.7 : 0.05));
    vec3 extinction = mie + atmRayleigh;

    vec3 od;
    vec3 ms;
    atmScatter(extinction, lightY, viewY, falloff, depth, 1.25, od, ms);
    od *= energyFade;
    od *= pow(atmRayleigh, vec3(0.005 / (clamp(lightDirection.y, 0.0, 1.0) + 0.009)));
    float rainEnergy = mix(1.0, 0.25, gWet * gWet);
    od *= rainEnergy;

    float mieVisibility = smoothstep(0.0, 0.025, rayDirection.y)
        * smoothstep(0.0, 0.035, lightDirection.y);

    vec3 broad = (uw ? clamp(exp(viewY) * atmRayleigh, 0.0, 1.0) * 0.9 : od)
        * atmPhase2Lobes(viewLight2 * viewLight2) * 0.5;
    vec3 rayleigh = od * atmRayleigh * atmPhaseMie(0.0, viewLight, viewLight2);
    vec3 mieScatter = od * mie * (
        2.3 * atmPhaseMie(0.995 - gWet * 0.5, viewLight, viewLight2)
        + 0.25 * atmPhaseMie(0.9 - gWet * 0.5, viewLight, viewLight2) * mieAmount
        + 0.75 * atmPhaseMie(0.6 - gWet * 0.5, viewLight, viewLight2) * mieAmount);

    vec3 color = max(vec3(0.0), rayleigh + (broad + mieScatter) * mieVisibility);
    ms *= rainEnergy;
    color += max(vec3(0.0), ms * (atmRayleigh + mie * mieVisibility))
        * exp(atmSmoothMin(0.0, lightDirection.y, 0.03) * 200.0) * 0.05;

    color *= 8.0 / ATM_SUN_PATH_BRIGHT;
    color *= 1.0 - gWet * gWet * 0.5;
    return color;
}

vec3 atmScattering(vec3 rayDirection, vec3 lightDirection) {
    vec3 moonLight = pow(vec3(1.0, 0.4, 0.15), vec3(0.15)) * 0.0031 * PI
        * ATM_MOON_TINT * ATM_MOON_BRIGHT;
    vec3 sunLight = vec3(0.4) * INV_PI;
    vec3 result = atmScene(rayDirection, -lightDirection, 1.0) * moonLight
        + atmScene(rayDirection, lightDirection, 1.0) * sunLight;
#if ATM_STARS
    result += atmMoonStars(rayDirection, lightDirection)
        * clamp(-lightDirection.y * 10.0, 0.0, 1.0) * exp((rayDirection.y - 1.9) * 2.5);
#endif
    return result * 10.5;
}

// The atmosphere output (atmFixCol) is already a finished, tonemapped colour. The final pass tonemaps
// again (Hable), which turned white into grey. This is the inverse of that curve, so the sky colour
// comes out of the final pass the way the atmosphere made it.
#define SKY_WHITE 0.96   // brightest sky value on screen (linear)
vec3 skyToScene(vec3 display) {
    // same constants as hableCurve: A .15, B .50, C .10, D .20, E .02, F .30, white 11.2
    vec3 k = clamp(display, vec3(0.0), vec3(1.0)) * SKY_WHITE * 0.72513 + 0.066667;
    vec3 a = 0.15 * (1.0 - k);
    vec3 b = 0.50 * (0.10 - k);
    vec3 c = 0.20 * (0.02 - k * 0.30);
    vec3 x = (-b + sqrt(max(b * b - 4.0 * a * c, vec3(0.0)))) / (2.0 * a);
    return x / TONEMAP_EXPOSURE_BIAS;
}

// Linear sky radiance for a world space view direction.
vec3 calcSkyColor(vec3 dir) {
    return skyToScene(toLinear(atmFixCol(atmScattering(normalize(dir), gLig))));
}

// phaseSunZenith without its Mie term: blend weight (display space) of the haze. len = 0..1 distance.
vec3 atmAerialWeight(vec3 rayDirection, float depth, float len) {
    float viewY = rayDirection.y;
    float lightY = max(atmSmoothMax(0.01, gLig.y, 0.07) * 0.52, 1e-4);
    float viewLight = dot(rayDirection, gLig);
    float viewLight2 = viewLight * viewLight;

    float mie = 0.015 + gWet;
    mie += mix(0.0, 0.007 / (clamp(viewY, 0.0, 1.0) + 0.05), clamp(0.25 - gLig.y, 0.0, 1.0));
    float falloff = max(0.025, atmAirFalloff
        - (-viewLight * 0.5 + 0.5) * max(0.0, -gLig.y + 0.01) * 4.0);

    vec3 od;
    vec3 ms;
    atmScatter(mie + atmRayleigh, lightY, viewY, falloff, depth, 0.5, od, ms);
    od *= mix(1.0, 0.25, gWet * gWet);

    vec3 fog = od * atmPhase2Lobes(viewLight2 * viewLight2) * 0.05
        + od * atmRayleigh * atmPhaseMie(0.0, viewLight, viewLight2);
    fog = 1.0 - exp(-max(fog, vec3(0.0)));
    fog = mix(fog, 2.0 * od * atmRayleigh, clamp(exp(5.0 * -viewY - 0.2), 0.0, 1.0));
    fog = mix(vec3(0.0), max(viewY * (0.2 * viewLight2) * od, fog * 0.5), len);

    vec3 z = max(fog, vec3(0.0));
    z = mix(z, vec3(0.05), max(vec3(0.0), ms * (atmRayleigh + mie))
        * exp(atmSmoothMin(0.0, gLig.y - 0.052, 0.003) * 20.0) * len);
    return atmFixCol(z * 83.0);
}

#endif
