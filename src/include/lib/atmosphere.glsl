#ifndef ATMOSPHERE_INCLUDED
#define ATMOSPHERE_INCLUDED

// Atmosphere ported from Kirin v18 (Langit Balance).
// The sky math is copied unchanged. Only these things differ from the original:
//   * the original Mie glow around the sun is replaced by calcSunMoonGlow() at the end of this file: a round,
//     bright Mie phase (Henyey-Greenstein) disc + glow for the sun AND the moon. The textured sun/moon quad
//     (SunMoonForwardPBR) no longer draws anything, this is the only sun/moon you see.
//   * the legacy FogColor/FogAndDistanceControl heuristics (underwater, rain) are
//     replaced by the globals gUw / gWet, filled in by setupAtmosphere()
//   * smoothstep(0.9998, 0.9998, x) (undefined when both edges are equal) -> step()
// Output of atmSkyColor() is display-referred like in the original (it was tonemapped with
// atmAces() before being shown), so calcSkyColor() converts the result to linear.

#include "common.glsl"

const vec3 atmLum = vec3(0.2125, 0.7154, 0.0721);
const float atmRPi = 1.0 / 3.14159265;
const vec3 atmK930 = vec3(0.4, 0.4, 0.4) * (1.0 / 3.14159265);
const vec3 atmK935 = vec3(0.4, 0.5, 0.7) * 0.02;

// signed sun direction (y < 0 at night), the sun/moon direction that is above the horizon,
// rain amount (0..1) and underwater flag (0/1)
vec3 gLig;
vec3 gLightCycle;
float gWet;
float gUw;

void setupAtmosphere(vec3 sunDir, float wet, float underwater) {
    gLig = normalize(sunDir);
    gLightCycle = gLig.y < 0.0 ? -gLig : gLig;
    gWet = clamp(wet, 0.0, 1.0);
    gUw = underwater;
}

float atmRand(float k_564) { return fract(sin(k_564 * (91.3458)) * 47453.5453); }
float atmRand(vec2 k_565) { return fract(sin(dot(k_565.xy, vec2(12.9898, 78.233))) * 43758.5453); }
float atmRand(vec3 k_566) { return atmRand(k_566.xy + atmRand(k_566.z)); }
float atmSmoothMin(float k_597, float k_598, float k_599){
    float k_600 = clamp(0.5 + 0.5 * (k_598 - k_597) / k_599, 0.0, 1.0);
    return mix(k_598, k_597, k_600) - k_599 * k_600 * (1.0 - k_600);}
float atmSmoothMax(float k_601, float k_602, float k_603){
    return -atmSmoothMin(-k_601, -k_602, k_603);}
vec3 atmAces(vec3 x) {
    const float k_1001 = 2.51;
    const float k_1002 = 0.09;
    const float k_1003 = 2.43;
    const float k_1004 = 0.59;
    const float k_1005 = 0.14;
    return clamp((x * (k_1001 * x + k_1002)) / (x * (k_1003 * x + k_1004) + k_1005), 0.0, 1.0);}
vec3 atmDesaturate(vec3 color, float factor) {
    vec3 k_1010 = atmLum;
    vec3 k_1011 = vec3(dot(k_1010, color));
    return mix(color, k_1011, factor); }
float atmPhaseHG(float k_615,const float k_620){
    float k_625=k_620*k_620;
    return 0.25*atmRPi*(1.0-k_625)*pow(1.0+k_625-2.0*k_620*k_615,-1.5);}
vec3 atmSunTransmittance(vec3 k_880){
if(k_880.y <= 0.0) return vec3(0.0);
    float k_861 = 80.0;
    float k_862 = k_861;
    float k_863 = k_880.y;
    vec3 k_864 = pow(vec3(0.15, 0.42, 0.99), vec3(1.0));;
    float k_865 = 0.5 + gWet * 0.1;
    float k_866 = 0.0257;
    float k_867 = 0.3;
    k_865 += gWet * 0.5;
    float k_868 = k_867 * k_863;
    vec3 k_869 = exp((-k_865 - k_864) * (k_866 / (k_868) - k_866 / (exp(k_868 * k_862) * (k_868))));
    if (k_880.y < 0.0 && k_861 > 10.0) {
        k_869 *= 0.0; }
    vec3 k_881 = atmDesaturate(k_869, mix(0.0, 1.0, clamp(gWet, 0.0, 1.0)));
    k_881 *= clamp(k_880.y * 40.0, 0.0, 1.0);
    return k_881 * exp2(-pow(vec3(0.15, 0.42, 0.99), vec3(1.0)) * 0.2);}
vec3 atmRadiance(vec3 k_913, vec3 k_920, float k_925){
  const float k_887 = 0.1;
  const float k_888 = 0.5;
  const float k_907 = 0.0357;
  const float k_900 = 80.0;
   float k_893 = k_925;
  vec3 k_891 = k_913;
  vec3 k_892 = k_920;
  float k_895 = dot(k_891, k_892);
  vec3 k_896 = normalize(k_891 + k_892);
  float k_897 = dot(k_891, k_896);
  float k_886 = dot(k_891.yyy, vec3(0.20));
  float k_889 = (k_886 + k_887) / (k_887 + 1.0);
  vec3 k_899 = vec3(0.0, 0.0, 0.0);
  float k_901 = k_891.y - 0.05;
  float k_902 = k_892.y;
   k_902 = atmSmoothMax(0.01, k_902, 0.07) * 0.2;
   float f_982 = min(k_900, mix(3.5, 9.5, gUw) / (-k_913.y + 0.08));
  float k_904 = exp(min(0.0, k_892.y) * 5.0);
  vec3 k_905 = atmDesaturate(pow(mix(vec3(0.15, 0.42, 0.99), vec3(0.15, 0.42, 0.99), clamp(pow(exp(-gLig.y),5.0), 0.0, 1.0)), vec3(1.0)), mix(0.0, 0.48, clamp(gWet, 0.0, 1.0)));
  float k_906 = 0.5 + gWet * 0.1;
  float k_908 = 0.3 - (-k_895 * 0.5 + 0.5) * max(0.0, -k_892.y + 0.01) * 4.0;
   float k_909 = (k_902 + (-1.0 + exp(-1000.0 * k_908 * k_902)) * k_901);
   vec3 k_910 = (k_906 + k_905);
   float k_911 = (k_908 * k_901);
   float k_912 = 1.0 / k_911;
  vec3 k_913a = (k_910 * k_909);
   vec3 k_914 = vec3(mix(0.5, 0.25, gUw)) / k_913a;
  vec3 k_915 = (k_910 * k_907);
  vec3 k_916 = (exp((k_915 * (-1.0 + k_909 / k_902)) * k_912) * k_902) * k_914 - (exp((k_915 * (-1.0 + k_909 / (exp(k_911 * k_900) * k_902))) * k_912) * k_902 ) * k_914;
  k_916 *= k_904;
    k_916 *= pow(pow(vec3(0.15, 0.42, 0.99), vec3(1.0)), vec3(0.005 / (clamp(k_892.y, 0.0, 1.0) + 0.009)));
  float k_917 = mix(1.0, 0.25, gWet * gWet);
  vec3 ab_918 = k_916 * k_906, ab_919 = k_916 * k_905;
  k_899 = max(vec3(0.0), 2.8 * ab_919 * 1.0 + (ab_918 * step(0.9998, k_897))*2e2);
  float k_918 = k_900;
  vec3 k_919 = 1.0 / k_910 - 1.0 / (exp(((-1.0 + exp(k_911 * k_918)) * k_910 * k_907) / (exp(k_911 * k_918) * (k_911))) * k_910);
    k_910 *= k_917;
    if ((gUw > 0.5)) {
    k_899 = max(0.18, exp(k_901)) * k_899 * vec3(0.6, 0.8, 0.99) * 0.7 + k_915 * k_905 * smoothstep(0.0, k_888, k_889) * smoothstep(k_888 * 2.0, k_888, k_889); }
    k_899 *= 3.0;
    vec3 _Atmosphere_920 = k_899;
    return _Atmosphere_920;}
vec3 atmSkyColor(vec3 k_913, vec3 k_920, float k_925){
   vec3 k_884 = vec3(dot(atmLum, atmSunTransmittance(-k_920)));
    float k_885 = step(0.995, atmRand(floor(k_913*1e3)));
    vec3 k_905 = atmDesaturate(pow(mix(vec3(0.15, 0.42, 0.99), vec3(0.15, 0.42, 0.99), clamp(pow(exp(-gLig.y),5.0), 0.0, 1.0)), vec3(1.0)), mix(0.0, 0.48, clamp(gWet, 0.0, 1.0)));
  float k_906 = 0.05 + gWet * 0.1;
  vec3 k_910 = (k_906 + k_905);
    vec3 moonStarLig = mix(vec3(0), k_884, k_885);
    vec3 atmo = atmRadiance(k_913, gLightCycle, k_925);
   atmo = mix(atmo * atmK930, atmo * atmK935, clamp((-gLig.y * 5e1)+1.0, 0.0, 1.0));
   atmo += k_910*0.035;
    vec3 k_940 = ((clamp(-k_920.y * 10.0, 0.0, 1.0) * exp((k_913.y - 1.9) * 2.5)) * moonStarLig + atmo);
     k_940 *= 5.5;
    return k_940; }

vec3 atmNoNaN(vec3 v) {
    return (v.x == v.x && v.y == v.y && v.z == v.z) ? v : vec3(0.0);
}

// ---------------------------------------------------------------------------------------------
// Own night sky (replaces the blue night of the original atmosphere, incl. its procedural stars;
// the stars come from the engine's star pass). A very dark, neutral-violet gradient: near black
// overhead, a faint soft glow at the horizon (light pollution / airglow). The moon glow comes
// from calcSunMoonGlow().
// ---------------------------------------------------------------------------------------------
#define NIGHT_SKY_ZENITH  vec3(0.0050, 0.0050, 0.0080)
#define NIGHT_SKY_HORIZON vec3(0.0300, 0.0290, 0.0380)
#define NIGHT_SKY_HORIZON_POWER 2.2   // higher = the glow hugs the horizon

vec3 calcNightSky(vec3 dir) {
    float up = clamp(dir.y, 0.0, 1.0);
    float h = pow(1.0 - up, NIGHT_SKY_HORIZON_POWER);
    vec3 c = mix(NIGHT_SKY_ZENITH, NIGHT_SKY_HORIZON, h);
    // a little more of the glow on the side where the moon is
    float towardMoon = clamp(dot(dir, -gLig), 0.0, 1.0);
    c *= 1.0 + 0.6 * towardMoon * towardMoon * h;
    // rain: a lighter, greyer sky
    c = mix(c, vec3(dot(c, atmLum)) * 1.6, 0.6 * gWet);
    return c;
}

// Linear sky radiance for a world space view direction.
vec3 calcSkyColor(vec3 dir) {
    dir = normalize(dir);
    // atmRadiance() is 0/0 exactly at dir.y == 0.05; stay clear of it
    if (abs(dir.y - 0.05) < 0.002) {
        dir.y = dir.y < 0.05 ? 0.048 : 0.052;
        dir = normalize(dir);
    }
    vec3 col = atmSkyColor(dir, gLig, 3.0);
    col = atmAces(max(atmNoNaN(col), vec3(0.0)));
    vec3 lin = toLinear(col);

    // Grade: clean bright haze at the horizon and a warm tint on the sun side. Tints only, no
    // mixing towards grey/beige, so sky and fog keep their colour through the final tonemap.
    float day = smoothstep(0.0, 0.35, gLightCycle.y) * (1.0 - gUw) * (1.0 - 0.6 * gWet);
    float horizon = pow(1.0 - clamp(dir.y, 0.0, 1.0), 3.0);
    float towardSun = pow(clamp(dot(dir, gLig), 0.0, 1.0), 4.0);
    float l = dot(lin, atmLum);
    lin = mix(lin, vec3(0.90, 0.99, 1.14) * l * 1.12, horizon * 0.35 * day);
    lin *= mix(vec3(1.0), vec3(1.22, 1.03, 0.78), towardSun * 0.45 * (1.0 - gUw) * (1.0 - gWet));
    // the raw atmosphere is very saturated blue: pull it back by day (was a +15% boost)
    lin = max(mix(vec3(dot(lin, atmLum)), lin, mix(1.0, SKY_SATURATION, day)), vec3(0.0));

    // Night: the blue atmosphere result is thrown away and replaced by our own sky.
    lin = mix(lin, calcNightSky(dir), nightFromSunHeight(gLig.y));

    return lin * SKY_INTENSITY;
}

// ---------------------------------------------------------------------------------------------
// Sun / moon: Mie phase glow (replaces the sun & moon textures and the screen space god rays glow)
//
//   result = colour * ( round disc  +  tight Mie lobe (bright core)  +  wide Mie lobe (halo) )
//
// The lobes are Henyey-Greenstein shapes normalised to 1 at the centre (see atmMieShape), so the
// *_INTENSITY values are the peak radiance of each part in scene-referred linear light (the sky is ~1,
// the sun light is SUN_INTENSITY). Values above ~4 feed the bloom pass.
// ---------------------------------------------------------------------------------------------
// Sun: white-hot soft disc + warm glare in several lobes (inner glow, mid glare, wide veil). The glare lobes use
// a SATURATED sun colour on purpose: the filmic tonemap works per channel and washes everything towards
// grey / white, so a "sun coloured" value only stays orange / peach after it if it starts out strongly orange.
#define SUN_DISC_RADIUS 0.030          // radians (0.030 ~ 1.7 deg): the white-hot core
#define SUN_DISC_EDGE 0.55             // 0 = hard edge, 1 = soft limb
#define SUN_DISC_INTENSITY 16.0        // blown out to white after the tonemap
#define SUN_DISC_WHITE 0.55            // 0 = disc in the glare colour, 1 = pure white
#define SUN_INNER_INTENSITY 3.4        // inner glow: exponential tail right around the disc
#define SUN_INNER_WIDTH 0.060          // radians
#define SUN_MID_INTENSITY 1.15         // mid glare: soft lobe that carries the colour
#define SUN_MID_WIDTH 0.17             // radians
#define SUN_WIDE_INTENSITY 0.42        // wide veil that tints the whole sky around the sun
#define SUN_WIDE_WIDTH 0.60            // radians
#define SUN_GLARE_LOW_BOOST 1.0        // low sun (sunset): glare gets this much stronger ...
#define SUN_GLARE_LOW_SPREAD 0.7       // ... and this much wider (reference: big peach glow at the horizon)
#define SUN_GLARE_TINT vec3(1.00, 0.70, 0.42)   // base tint of the glare, multiplied with the atmosphere colour
#define MOON_DISC_RADIUS 0.028
#define MOON_DISC_INTENSITY 3.5
#define MOON_MIE_CORE_G 0.965
#define MOON_MIE_CORE_INTENSITY 0.55
#define MOON_MIE_HALO_G 0.800
#define MOON_MIE_HALO_INTENSITY 0.06
#define MOON_GLOW_COLOR vec3(0.62, 0.74, 1.00)

// Henyey-Greenstein divided by its own peak: 1 at c = 1 (looking straight at the light), 0..1 elsewhere.
// c = dot(view direction, direction to the light).
float atmMieShape(float c, float g) {
    float k = (1.0 - g) * (1.0 - g);
    return pow(k / max(1.0 + g * g - 2.0 * g * c, 1e-6), 1.5);
}

// Needs setupAtmosphere() (gLig, gWet). core = 1: disc + core + halo (sky pixels),
// core = 0: only the wide halo (haze over terrain and reflections).
vec3 calcSunMoonGlow(vec3 dir, float core) {
    dir = normalize(dir);
    float rain = 1.0 - 0.85 * gWet;
    vec3 result = vec3(0.0);

    // ---- sun ----
    float cs = dot(dir, gLig);
    if (cs > 0.0) {
        // glare colour: the atmosphere transmittance of the sun (orange when low), pushed to a saturated warm
        // tone so it survives the per channel tonemap. Evaluated at a minimum elevation so it stays orange
        // (not black) while the sun sits on the horizon.
        vec3 tr = atmSunTransmittance(normalize(vec3(gLig.x, max(gLig.y, 0.03), gLig.z)));
        float mx = max(tr.r, max(tr.g, tr.b));
        vec3 tint = tr / max(mx, 1e-3);
        vec3 col = pow(tint, vec3(1.3)) * SUN_GLARE_TINT;
        col /= max(max(col.r, col.g), max(col.b, 1e-3));
        col = max(col, vec3(0.0, 0.26, 0.08));

        float ang = acos(clamp(cs, -1.0, 1.0));                 // angle to the sun centre (radians)
        float lowSun = 1.0 - smoothstep(0.0, 0.40, gLig.y);     // 1 near the horizon
        float boost = 1.0 + SUN_GLARE_LOW_BOOST * lowSun;
        float spread = 1.0 + SUN_GLARE_LOW_SPREAD * lowSun;

        float horizon = smoothstep(-0.03, 0.03, dir.y);         // the disc is cut by the horizon
        float haloMask = smoothstep(-0.12, 0.10, dir.y);
        float sunUp = smoothstep(-0.10, 0.0, gLig.y);           // sun below the horizon: no glow

        // soft disc: flat white-hot centre, limb fades over SUN_DISC_EDGE of the radius
        float disc = 1.0 - smoothstep(SUN_DISC_RADIUS * (1.0 - SUN_DISC_EDGE), SUN_DISC_RADIUS * 1.15, ang);
        vec3 discCol = mix(col, vec3(1.0), SUN_DISC_WHITE);

        float inner = exp(-ang / (SUN_INNER_WIDTH * spread));
        float xm = ang / (SUN_MID_WIDTH * spread);
        float mid = pow(1.0 / (1.0 + xm * xm), 1.5);
        float xw = ang / (SUN_WIDE_WIDTH * spread);
        float wide = 1.0 / (1.0 + xw * xw);

        vec3 coreSum = discCol * disc * SUN_DISC_INTENSITY * horizon
            + col * inner * SUN_INNER_INTENSITY * mix(horizon, 1.0, 0.5);
        // core = 0 (haze over terrain / reflections): only the broad lobes, the disc is never in the haze
        vec3 broad = col * (mid * SUN_MID_INTENSITY * mix(0.45, 1.0, core) + wide * SUN_WIDE_INTENSITY) * boost;
        result += (coreSum * core * rain + broad * mix(1.0, rain, 0.5) * haloMask) * sunUp;
    }

    // ---- moon (always opposite to the sun, hidden in daylight) ----
    vec3 moonDir = -gLig;
    float cm = dot(dir, moonDir);
    float moonAmt = (1.0 - smoothstep(-0.02, 0.25, gLig.y)) * smoothstep(-0.05, 0.05, moonDir.y);
    if (cm > 0.0 && moonAmt > 0.0) {
        float x = 2.0 * (1.0 - cm) / (MOON_DISC_RADIUS * MOON_DISC_RADIUS);
        float disc = 1.0 - smoothstep(0.55, 1.0, x);
        float horizon = smoothstep(-0.03, 0.03, dir.y);
        float haloMask = smoothstep(-0.12, 0.10, dir.y);
        float bright = (disc * MOON_DISC_INTENSITY + atmMieShape(cm, MOON_MIE_CORE_G) * MOON_MIE_CORE_INTENSITY)
            * horizon * core * rain;
        float halo = atmMieShape(cm, MOON_MIE_HALO_G) * MOON_MIE_HALO_INTENSITY * haloMask;
        result += MOON_GLOW_COLOR * (bright + halo) * moonAmt;
    }

    return result;
}

#endif
