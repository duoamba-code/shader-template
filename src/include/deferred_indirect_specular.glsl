#include "lib/bgfx_uniforms.glsl"

// DeferredIndirectSpecular, structured exactly like Mirai: the only reader of the engine's SSRTexture, SSR + sky probe (IBL) are combined
// per pixel with the BRDF LUT, and the engine adds the result to the lit scene. What differs from Mirai is how SSRTexture is made
// (the ScreenSpaceReflections material, screen_space_reflection.glsl: own march + temporal resolve).
// Changes for this pack (everything else is Mirai):
//   * no OVERWORLD_PRE_EXPOSURE_MUL scheme here: the lighting of this pack is not scaled by it.
//   * no atmosphere scatter colour for the water surface seen from below (this pack's DeferredWater pass draws the medium).

#define SSR_RIPPLE_SHIFT 0.025   // geser pantulan oleh riak (bagian layar); 0 = mati
#define SSR_RIPPLE_NORMAL 0.35   // kemiringan normal pantulan oleh riak
#define INDIRECT_SSR_GATE 1     // 1 = Mirai: SSR only when SSRParameters.r > 0 (engine flag). 0 = always read SSRTexture (this pack's SSR pass runs regardless)
#define INDIRECT_SSR_WEIGHT 1   // 1 = like the original: SSR weight = confidence * SSRParameters.y
#define INDIRECT_WATER_ABOVE 1  // 1 = Mirai (probe + SSR on the water surface seen from above, as in fix 89); 0 = not reflected here
#define INDIRECT_WATER_COMPOSED 1   // fix 104: water surface from above: F * (SSR or analytic sky), no probe, no boost (DeferredWater already made the body transparent by 1 - F)
#define UW_SSR_GAIN 2.5               // fix 109: SSR weight in the mirror of the water surface seen from BELOW (fix 108 lowered it to 1.0 + a distance fade: that made the mirror vanish
                                      // towards the horizon, the opposite of the Fresnel; reverted)
#define UW_RIPPLE_FOG 0.35           // fix 113: how much of the ripple shading is applied to the plain medium colour (1 = all, as fix 111: dark streaks over the whole mirror; 0 = only on the SSR reflection)
#define UW_SSR_HAZE 1.0              // fix 111: extra water haze on the SSR hit seen from below, in units of the camera -> surface distance (0 = none, 1 = that distance again, 2 = twice)
#define UW_SSR_FOG 0.0               // fix 109: 0 = no distance fade (fix 108 used 0.08)
#define UW_SSR_GRAZE 2.0             // fix 109: the SSR weight grows towards grazing angles like the Fresnel does: weight * (1 + (1 - elevation of the ray) * this). At the horizon x3, looking up x1.
#define INDIRECT_SSR_ALPHA_GAIN 2.5   // fix 105: the confidence of the SSR is thin (edge fade x ray fade x facing); water surface only: alpha * gain, so a hit is not beaten by the sky
#define INDIRECT_ANALYTIC_SKY 1 // fix 102: 1 = the sky of every reflection (water, PBR blocks) is the pack's own atmosphere in the reflected direction, in the overworld.
                                // The sky probe of this pack (sky_probe_deferred_shading.glsl) is a single flat colour, so the default reflection had no gradient, no horizon, no sun glow. 0 = old probe
#define INDIRECT_DEBUG 0        // 2 = shows the SSR image alone (ssr.rgb * ssr.a, no Fresnel): bright where the SSR pass found a hit.
                                // 1 = shows R: SSRParameters.r > 0, G: IBLParameters.r > 0, B: confidence of SSRTexture (added to the scene: if nothing shows, the output of this pass is not used)
#define INDIRECT_UW_START_MAX 0.05   // fog start (blocks) below which the camera is under water: the same value as UW_DETECT_START_MAX (lib/fog.glsl); Mirai's 1e-4 is too small here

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
#if DO_INDIRECT_SPECULAR_SHADING_PASS
layout(location = 1) out vec2 v_projPos;
#endif

void main() {
    v_texcoord0 = a_texcoord0;
#if DO_INDIRECT_SPECULAR_SHADING_PASS
    v_projPos = a_position.xy * 2.0 - 1.0;
#endif
    gl_Position = vec4(a_position.xy * 2.0 - 1.0, a_position.z, 1.0);
}
#endif
#endif //SHADER_STAGE__VERTEX

///////////////////////////////////////////////////////////
// FRAGMENT SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__FRAGMENT
#define RAIN_RIPPLE_TEXTURE 1
#if FALLBACK_PASS
out vec4 fragColor;
void main() {
    fragColor = vec4(0.0);
}
#endif //FALLBACK_PASS

#if DO_INDIRECT_SPECULAR_SHADING_PASS
uniform vec4 ConvolutionType;
uniform vec4 IBLParameters;
uniform vec4 LastSpecularIBLIdx;
uniform vec4 FogAndDistanceControl;
uniform vec4 SSRParameters;
uniform vec4 ViewportScale;
uniform vec4 FogSkyBlend;

uniform vec4 SunDir;
uniform vec4 SunColor;
#define SUNCOLOR_DECLARED 1   // rain_wet.glsl tidak mendeklarasikan ulang
#define WATER_EYE_UNIFORM 1

#define SKY_REFL_ATLAS 1     // 0 = kalau pantulan langit hitam di game (rand.png tidak ter-bind di pass ini)
#if SKY_REFL_ATLAS
uniform vec4 FogColor;               // dibutuhkan fog.glsl
uniform vec4 RenderChunkFogAlpha;
#endif
SAMPLER2D(s_ColorMetalnessSubsurface);
SAMPLER2D(s_Normal);
SAMPLER2D(s_PreviousFrameAverageLuminance);
SAMPLER2D(s_SceneDepth);
SAMPLER2D(s_SSRTexture);
USAMPLER2D(s_EmissiveAmbientLinearRoughness);

#define ATMOS_TEXTURE 1
#include "lib/materials.glsl"
#include "lib/rain_wet.glsl"
#include "lib/ibl.glsl"
#include "lib/space_transf.glsl"
#include "lib/water.glsl"
#if SKY_REFL_ATLAS
#include "lib/sky_view.glsl"
#include "lib/pbr.glsl"
#include "lib/clouds.glsl"
#endif

layout(location = 0) in vec2 v_texcoord0;
layout(location = 1) in vec2 v_projPos;

out vec4 fragColor;

// The SSR buffer is smaller than the screen: plain bilinear smears the reflection over every depth edge (blocky, noisy, haloed at
// the borders of objects). Each of the 4 texels is weighted by bilinear x similarity of its DEPTH to the depth of this pixel, and by its
// confidence (a texel with no hit adds nothing instead of pulling the colour towards black).
#define INDIRECT_SSR_UPSAMPLE 1
#define INDIRECT_WATER_BOOST 2.0   // = 1 / (1 - WATER_SURFACE_ALPHA); the water pass alpha goes up to WATER_ALPHA_MAX (0.65), then 2.9 is exact
float roughAtPassUv(vec2 tuv) {
    ivec2 size = textureSize(s_EmissiveAmbientLinearRoughness, 0);
    ivec2 p = clamp(ivec2(tuv / ViewportScale.xy * vec2(size)), ivec2(0), size - 1);
    return float((texelFetch(s_EmissiveAmbientLinearRoughness, p, 0).r & 0xFFFFu) >> 8) / 255.0;
}

// denoise spasial GI: jendela 3x3 texel SSR yang GESER (pas dengan pola 9 arah di pass SSR: selalu semua arah), berbobot depth + normal, hanya texel GI.
// fix 225: jarak antar tap 1 texel (dulu 1.5: melompati pola, 9 arah tidak lengkap) dan bobot tengah lebih besar (tent).
vec4 fetchSSPT(vec2 uv, vec3 posC, vec3 nC) {
    vec2 sz = vec2(textureSize(s_SSRTexture, 0));
    // fix 251: kotak selebar TEPAT 3 texel yang bergeser kontinu (4x4 dengan tepi pecahan). Pola sinar GI berulang tiap 3 texel;
    // bobot tent + jendela yang melompat menyisakan pola anyaman (belang) dan tepi bertangga.
    vec2 gp = uv * ViewportScale.xy * sz - 0.5;
    vec2 gf = fract(gp);
    vec2 base = (floor(gp) + 0.5) / sz;
    vec4 acc = vec4(0.0);
    float wsum = 0.0;
    vec4 accF = vec4(0.0);   // cadangan tanpa uji normal, untuk sambungan blok / tepi
    float wF = 0.0;
    vec2 lm = vec2(0.0);     // momen luminansi inti, untuk mengukur noise
    for (int j = -1; j <= 2; j++) {
        for (int i = -1; i <= 2; i++) {
            vec2 tuv = base + vec2(float(i), float(j)) / sz;
            if (roughAtPassUv(tuv) < SSPT_ROUGH_MIN) continue;
            float d = sampleDepth(s_SceneDepth, tuv / ViewportScale.xy);
            vec2 off = (tuv / ViewportScale.xy - uv) * 2.0;
#if !TRANSPILE_TARGET__GLSL
            off.y = -off.y;
#endif
            vec3 posT = projToWorld(vec3(v_projPos + off, d), u_invViewProj);
            float box = (i == -1 ? 1.0 - gf.x : (i == 2 ? gf.x : 1.0)) * (j == -1 ? 1.0 - gf.y : (j == 2 ? gf.y : 1.0));
            float w = box * exp(-abs(dot(posT - posC, nC)) / (0.04 + 0.004 * length(posC)));
            vec3 nT = octToNdirSnorm(texture(s_Normal, tuv / ViewportScale.xy).rg);
            vec4 t = texture(s_SSRTexture, tuv);
            t = vec4(max(san(t.rgb), vec3(0.0)), clamp(san(t.a), 0.0, 1.0));
            accF += t * w;
            wF += w;
            w *= pow(max(dot(nC, nT), 0.0), 8.0);
            acc += t * w;
            wsum += w;
            float l = luminance(t.rgb);
            lm += vec2(l, l * l) * w;
        }
    }
    vec2 mom = lm / max(wsum, 1e-4);
    float noisy = clamp(sqrt(max(mom.y - mom.x * mom.x, 0.0)) / (mom.x + 0.02), 0.0, 1.0);
    float ringW = mix(0.2, 0.8, noisy);   // fix 252: daerah tenang tetap tajam, daerah berisik diblur lebih kuat
    // fix 247: cincin lebar (spiral 12 tap, 3..10 texel) supaya GI menyebar halus; tetap dijaga bidang + normal
    for (int k = 0; k < 12; k++) {
        float r = mix(3.0, SSPT_SPREAD, sqrt((float(k) + 0.5) / 12.0));
        float ang = float(k) * 2.39996323;
        vec2 tuv = base + floor(vec2(cos(ang), sin(ang)) * r + 0.5) / sz;
        vec2 suv = tuv / ViewportScale.xy;
        if (any(lessThan(suv, vec2(0.0))) || any(greaterThan(suv, vec2(1.0)))) continue;
        if (roughAtPassUv(tuv) < SSPT_ROUGH_MIN) continue;
        vec2 off = (suv - uv) * 2.0;
#if !TRANSPILE_TARGET__GLSL
        off.y = -off.y;
#endif
        vec3 posT = projToWorld(vec3(v_projPos + off, sampleDepth(s_SceneDepth, suv)), u_invViewProj);
        float w = exp(-abs(dot(posT - posC, nC)) / (0.04 + 0.004 * length(posC)))
            * exp(-length(posT - posC) / 2.5)   // tidak menyebar melewati jarak dunia yang jauh
            * pow(max(dot(nC, octToNdirSnorm(texture(s_Normal, suv).rg)), 0.0), 16.0);
        w *= ringW;
        vec4 v = texture(s_SSRTexture, tuv);
        acc += vec4(max(san(v.rgb), vec3(0.0)), clamp(san(v.a), 0.0, 1.0)) * w;
        wsum += w;
    }
    // fix 251: kalau hampir semua sampel ditolak (sambungan blok), lebur halus ke cadangan, bukan jatuh hitam
    if (wF > 1e-4) {
        acc += accF / wF * 0.15;
        wsum += 0.15;
    }
    if (wsum <= 1e-4) return vec4(0.0);
    return acc / wsum;
}

vec4 fetchSSRUpsampled(vec2 uv, float depthC, float slope) {
    vec2 suv = uv * ViewportScale.xy;
    vec2 sz = vec2(textureSize(s_SSRTexture, 0));
    vec2 p = suv * sz - 0.5;
    vec2 f = fract(p);
    vec2 base = (floor(p) + 0.5) / sz;
    vec2 px = 1.0 / sz;
    float tol = slope * 4.0 + 1e-6;                                 // texels are about 2 pixels away (plus the slope of the surface)
    vec4 acc = vec4(0.0);    // rgb * a * w, a * w
    float wAll = 0.0;
    for (int j = 0; j < 2; j++) {
        for (int i = 0; i < 2; i++) {
            vec2 tuv = base + vec2(float(i), float(j)) * px;
            vec4 s = texture(s_SSRTexture, tuv);
            float wb = (i == 0 ? 1.0 - f.x : f.x) * (j == 0 ? 1.0 - f.y : f.y);
            float d = sampleDepth(s_SceneDepth, tuv / ViewportScale.xy);
            float wd = exp(-abs(d - depthC) / tol);
            float w = wb * wd + 1e-5;
            float a = clamp(san(s.a), 0.0, 1.0);
#if SSPT_ENABLED
            if (roughAtPassUv(tuv) >= SSPT_ROUGH_MIN) a = 0.0;   // a di texel GI = visibilitas, bukan confidence
#endif
            acc += vec4(max(san(s.rgb), vec3(0.0)) * a, a) * w;
            wAll += w;
        }
    }
    if (acc.a < 1e-5) return vec4(0.0);
    return vec4(acc.rgb / acc.a, acc.a / wAll);
}

// fix 102: sky radiance for a reflection ray. Rough surfaces look at a direction pulled towards the normal (a cheap blur of a smooth sky).
// Below the horizon the sky is the horizon colour, fading darker (a reflected ground).
// gradasi horizon -> zenit + pendar matahari dari tabel konstanta (sky_data.glsl)
vec3 fallbackReflSky(vec3 d) {
    vec3 irr = skyIrradiance(gLig) * (INV_PI * SKY_BRIGHT);
    float h = 1.0 - clamp(d.y, 0.0, 1.0);
    vec3 sky = mix(irr * vec3(0.7, 0.85, 1.15), irr * 1.5, h * h * h);
    float mu = max(dot(d, gLig), 0.0);
    sky += skySunTrans(gLig) * (pow(mu, 8.0) * 0.6 * SKY_BRIGHT);
    return atmRain(sky, gWet);
}

vec3 analyticReflSky(vec3 R, vec3 normal, float roughness) {
    vec3 d = normalize(mix(R, normal, roughness * roughness));
    float below = smoothstep(0.05, -0.30, d.y);
    d.y = max(d.y, 0.0);
#if SKY_REFL_ATLAS
    // engine belum tentu mem-bind rand.png di pass ini: kalau tidak, pakai langit cadangan tanpa tekstur
    ivec3 ts = textureSize(s_CausticsTexture, 0);
    bool atlasOk = ts.x == 512 && ts.y == 512 && ts.z >= 4;
    vec3 sky = atlasOk ? calcSkyColor(d) : fallbackReflSky(d);
#else
    vec3 sky = skyIrradiance(gLig) * (INV_PI * SKY_BRIGHT);
#endif
    sky = mix(sky, rainFogColor(d), gWet);
    return hdrLimit(sky, HDR_REFL_MAX) * mix(1.0, 0.35, below);
}

// ---- fix 265: awan di pantulan logam / permukaan licin. Hanya piksel yang memang terlihat memantulkan ----
#define METAL_CLOUDS 1           // 0 = mati
#define METAL_CLOUD_STEPS 12     // langkah awan (air memakai 16)
#define METAL_CLOUD_LSTEPS 1
#define METAL_CLOUD_ROUGH 0.55   // lebih kasar dari ini: tanpa awan (awannya sudah tidak terbaca)
#define METAL_CLOUD_F0 0.20      // hanya logam (dan genangan); blok biasa dilewati

vec3 metalReflClouds(vec3 sky, vec3 pos, vec3 R, vec3 normal, float roughness) {
    vec3 d = normalize(mix(R, normal, roughness * roughness));
    float w = smoothstep(0.02, 0.15, d.y) * (1.0 - smoothstep(METAL_CLOUD_ROUGH - 0.2, METAL_CLOUD_ROUGH, roughness));
#if CLOUD_ENABLED && SKY_REFL_ATLAS
    if (w > 0.0) {
        float rain = gWet;
        gFase = rain;
        gWet = 0.0;   // sama dengan pass layar: awan dihitung cerah, hujan lewat teduh()
        vec3 c = applyClouds(sky, pos, d, 1e6, gl_FragCoord.xy, vec2(0.0), METAL_CLOUD_STEPS, METAL_CLOUD_LSTEPS);
        gWet = rain;
        sky = mix(sky, hdrLimit(mix(c, rainFogColor(d), rain), HDR_REFL_MAX), w);
    }
#endif
    return sky;
}

void main() {
    float depth = sampleDepth(s_SceneDepth, v_texcoord0);
    float depthSlope = abs(dFdx(depth)) + abs(dFdy(depth));   // uniform control flow (derivatives): how much the depth changes from pixel to pixel here
    vec3 outColor = vec3(0.0);
    vec3 ssptAdd = vec3(0.0);

    if (depth < 1.0) {
        vec3 projPos = vec3(v_projPos, depth);
        vec3 worldPos = projToWorld(projPos, u_invViewProj);
        vec3 worldDir = normalize(worldPos);

        uvec4 data16 = texelFetch(s_EmissiveAmbientLinearRoughness,
            ivec2(gl_FragCoord.xy), 0) & 0xFFFFu;
        float skyLightmap = float(data16.a & 0xFFu) / 255.0;
        float roughness = float(data16.r >> 8) / 255.0;

        vec4 data = texture(s_ColorMetalnessSubsurface, v_texcoord0);
        float metalness = unpackMetalness(data.a);
        vec3 albedo = toLinear(data.rgb);

        bool isWaterSurface = all(lessThan(data, vec4(EPS_4)));

        vec3 f0 = mix(DEFAULT_F0, albedo, metalness);

        vec3 normal = octToNdirSnorm(texture(s_Normal, v_texcoord0).rg);
        float roughRaw = roughness;
        albedo = toLinear(data.rgb);
        f0 = mix(DEFAULT_F0, albedo, metalness);
        setupAtmosphere(SunDir.xyz, 1.0 - clamp(SunColor.r, 0.0, 1.0), 0.0);
        // fix 220: G-buffer sudah basah dari prepass; genangan dikenali dari roughness kecil saat hujan
        float puddleK = isWaterSurface ? 0.0 : gWet * wetSkyGate(skyLightmap) * (1.0 - smoothstep(0.08, 0.20, roughness))
            * smoothstep(0.7, 0.95, normal.y) * (1.0 - metalness);
        f0 = mix(f0, max(f0, vec3(WET_PUDDLE_F0)), puddleK);

        float exposure = san(texture(s_PreviousFrameAverageLuminance, vec2(0.5)).r);

        // fix 251: riak hujan (s_RippleTexture) menggeser pembacaan SSR dan normal pantulan, di air dan genangan
        vec2 ssrUv = v_texcoord0;
        float ssrDepth = depth;
        if (textureSize(s_RippleTexture, 0).x >= 1024 && gWet > 0.0 && FogAndDistanceControl.r >= INDIRECT_UW_START_MAX) {
            float flatUp = smoothstep(0.8, 0.98, abs(normal.y));
            float wetAmt = isWaterSurface ? 1.0 : 1.0 - smoothstep(0.08, 0.20, roughness);
            float amt = gWet * wetSkyGate(skyLightmap) * flatUp * wetAmt * exp(-length(worldPos) * 0.04);
            if (amt > 0.01) {
                vec2 rip = rainRippleTex(worldPos.xz - WorldOrigin.xz, Time.x) * amt;
                vec2 tilt = (u_view * vec4(rip.x, 0.0, rip.y, 0.0)).xy;
#if !TRANSPILE_TARGET__GLSL
                tilt.y = -tilt.y;
#endif
                vec2 shift = clamp(tilt * SSR_RIPPLE_SHIFT / (1.0 + length(worldPos) * 0.1), vec2(-0.03), vec2(0.03));
                ssrUv = clamp(v_texcoord0 + shift, vec2(0.002), vec2(0.998));
                ssrDepth = sampleDepth(s_SceneDepth, ssrUv);
                if (ssrDepth >= 1.0) { ssrUv = v_texcoord0; ssrDepth = depth; }
                normal = normalize(normal + vec3(rip.x, 0.0, rip.y) * SSR_RIPPLE_NORMAL);
            }
        }

        vec4 ssr = vec4(0.0);
        if (INDIRECT_SSR_GATE == 0 || SSRParameters.r != 0.0) {
            // the original reads SSRTexture at uv * ViewportScale.xy (the SSR buffer is laid out in the scaled viewport) and weights it by SSRParameters.y
#if INDIRECT_SSR_UPSAMPLE
            ssr = fetchSSRUpsampled(ssrUv, ssrDepth, depthSlope);
#else
            ssr = texture(s_SSRTexture, ssrUv * ViewportScale.xy);
#endif
            // the SSR pass writes a plain colour; never let a bad texel (NaN, negative) reach the lighting
            ssr = vec4(max(san(ssr.rgb), vec3(0.0)), clamp(san(ssr.a), 0.0, 1.0));
            ssr.rgb = unExposeLighting(ssr.rgb, exposure);
            ssr.a *= (INDIRECT_SSR_WEIGHT == 1 && SSRParameters.y > 0.0) ? SSRParameters.y : 1.0;
        }

#if SSPT_ENABLED
        // fix 225: GI untuk SEMUA piksel non-air, tidak hanya yang roughness >= SSPT_ROUGH_MIN. Tekstur PBR punya roughness yang bervariasi per piksel; dulu GI
        // hanya menyala di piksel yang cukup kasar = bercak berbentuk peta roughness tekstur. Sekarang piksel yang lebih halus meminjam GI dari texel GI di sekitarnya
        // (penyaring bilateral), jadi GI halus di seluruh permukaan. Texel yang menjadi GI (roughness >= MIN) tidak punya SSR.
        if (!isWaterSurface) {
            if (roughness >= SSPT_ROUGH_MIN) ssr = vec4(0.0);
            // fix 229: blok bukan logam yang agak kasar tidak dipaksa memantulkan gambar layar
            if ((INDIRECT_SSR_GATE == 0 || SSRParameters.r != 0.0) && FogAndDistanceControl.r >= INDIRECT_UW_START_MAX) {
                vec4 gi = fetchSSPT(v_texcoord0, worldPos, normal);
                float fade = 1.0 - smoothstep(SSPT_MAX_VIEW * 0.75, SSPT_MAX_VIEW, length(worldPos));
                vec3 diffuse = albedo * (1.0 - metalness);
                vec3 aD, aS;
                calcBaseLighting(SunDir.xyz, SunDir.xyz, SunColor.r, aD, aS);
                float aoVan = vanillaAOTerm(float(data16.a >> 8) / 255.0);
                // fix 236: krem memantul ke krem jangan jadi merah: warna sumber diredam dulu, warna penerima tidak dikalikan penuh
                vec3 giRad = unExposeLighting(gi.rgb, exposure);
                giRad = max(mix(vec3(luminance(giRad)), giRad, SSPT_GI_SATURATION), vec3(0.0));
                vec3 giTint = mix(vec3(luminance(diffuse)), diffuse, SSPT_GI_RECEIVER_TINT);
                vec3 giAdd = giRad * giTint * (SSPT_GI_STRENGTH * fade);
                // fix 227: tidak dibatasi ambient langit lagi (di tempat teduh / dalam ruangan batas itu hampir nol = GI hilang)
                ssptAdd = giAdd / (1.0 + luminance(giAdd) / SSPT_GI_LIMIT);
                // fix 230: sky bounce = bagian hemisfer yang sinarnya tidak mengenai apa pun (gi.a), jadi tertutup benda ikut berkurang
                float open = mix(1.0, clamp(gi.a, 0.0, 1.0), fade);
                ssptAdd += calcSkyBounce(aS, skyLightmap, normal) * diffuse * (open * aoVan * aoVan * AMBIENT_LIGHT_MULTIPLIER)
                    * smoothstep(0.65, 0.95, skyLightmap);   // fix 233: sinar yang keluar layar bukan berarti melihat langit (bocor di gua)
                ssptAdd *= 1.0 - atmEdge(worldPos, FogAndDistanceControl.z);
#if SSPT_DEBUG == 1
                ssptAdd = unExposeLighting(gi.rgb, exposure);
#elif SSPT_DEBUG == 2
                ssptAdd = vec3(gi.a);
#endif
            }
        }
#endif

        if (FogAndDistanceControl.r < INDIRECT_UW_START_MAX) {
            // Mirai, under water: only the water surface seen from below reflects (total internal reflection), SSR only, strongest beyond the
            // critical angle and close to the camera. (Mirai adds a tiny scatter colour here; the water pass already draws the medium colour.)
#if UW_MIRROR_IN_SPECULAR
            if (isWaterSurface) {
                float dW = length(worldPos);
                float a = min(waterSurfaceAlpha(normal, worldDir, dW), UW_ALPHA_CAP);
                // fix 107, the old shader (fix 83): mirror = the water medium in the MIRRORED direction, replaced by the SSR hit with its confidence, then ripples
                // (tilt of the wave against the flat surface). The surface is blended: dst * (1 - a) in DeferredWater, mirror * a here.
                vec3 wn = dot(normal, worldDir) > 0.0 ? -normal : normal;
                // fix 111: the surface must melt into the water, not darken it.
                // (1) where the SSR hits nothing the mirror is the medium of the pixel's OWN direction: the same colour as the fog of everything else on this ray.
                //     fix 110 used the fog colour of the MIRRORED direction (looking down: darker, UW_FOG_DOWN_MIN) = a dark band wherever the camera looked up at the surface.
                // (2) the SSR colour is the previous frame at the hit: dark sea bed, fogged only from the camera to the hit. The mirror path is longer (camera -> surface -> hit),
                //     so it gets the haze of the water between the camera and the surface as well: close = the reflection, far = the fog colour (no dark patches).
                vec3 fogV = waterFogColor(worldDir);
                vec3 refl = fogV;
                float ssrW = clamp(ssr.a * UW_SSR_GAIN * (1.0 + (1.0 - clamp(worldDir.y, 0.0, 1.0)) * UW_SSR_GRAZE), 0.0, 1.0) * exp(-dW * UW_SSR_FOG);
                vec3 tHaze = waterTransmittance(dW * UW_SSR_HAZE * WATER_VIS_SCALE);
                vec3 hitHazed = ssr.rgb * tHaze + fogV * (vec3(1.0) - tHaze);
                float nDotVw = max(dot(wn, -worldDir), 1e-3);
                float ripple = clamp(1.0 + (nDotVw - clamp(worldDir.y, 0.0, 1.0)) * UW_RIPPLE, 0.6, 1.8);
                refl = mix(refl * mix(1.0, ripple, UW_RIPPLE_FOG), hitHazed * ripple, ssrW);
                outColor = refl * a;
#if UW_SURF_DEBUG == 1
                outColor = vec3(a);
#elif UW_SURF_DEBUG == 2
                outColor = vec3(ssr.a);
#elif UW_SURF_DEBUG == 3
                outColor = vec3(ssrW);
#elif UW_SURF_DEBUG == 4
                outColor = refl;                 // the mirror colour as it would be at alpha 1 (SSR mixed in, ripples applied)
#elif UW_SURF_DEBUG == 5
                outColor = ssr.rgb * step(0.004, ssr.a);   // the raw SSR colour where the SSR pass found a hit
#endif
            }
#else
            if (isWaterSurface) {
                outColor = ssr.rgb * (ssr.a
                    * smoothstep(0.8, 0.0, dot(normal, refract(worldDir, -normal, 1.333)))
                    * exp(-length(worldPos) * 0.15));
            }
#endif
        } else {
            // Mirai, above water: EVERY surface, the water surface included (its G-buffer data: albedo 0, roughness 0, the wave normal):
            // sky probe + SSR, weighted by the BRDF LUT Fresnel inside indirectSpecular(). The waves of water_prepass.glsl show up here.
            float occluder = max(linearstep(0.85, 1.0, skyLightmap), puddleK);
            // the water surface seen from above: its sky + cloud reflection is drawn by DeferredWater (the earlier shader's code), not here
            if (isWaterSurface && INDIRECT_WATER_COMPOSED == 1) {
                // order: DeferredWater (alpha A = F + (1 - F) * alpha) -> SSR -> this pass, added. Reflection = SSR where it hit, otherwise the sky of the pack.
                vec3 wn = dot(normal, worldDir) > 0.0 ? -normal : normal;   // fix 106: face the camera
                vec3 wR = reflect(worldDir, wn);
                gWaterDist = length(worldPos);
                float wF = waterReflFresnel(wn, worldDir);
                float wVis = waterReflVis(wR, skyLightmap);
                vec3 wSky = analyticReflSky(wR, wn, 0.0) * wVis;
                float wSSR = clamp(ssr.a * INDIRECT_SSR_ALPHA_GAIN, 0.0, 1.0);
                outColor = wF * mix(wSky, ssr.rgb, wSSR);
                // fix 190: kilau matahari digambar DeferredWater (di sana ada shadow map)
                outColor *= 1.0 - atmEdge(worldPos, FogAndDistanceControl.z);
            } else
            if (!(isWaterSurface && INDIRECT_WATER_ABOVE == 0)) {
            bool analyticSky = INDIRECT_ANALYTIC_SKY == 1 && isOverworld(FogSkyBlend.g);
            vec3 reflSky = analyticSky ? analyticReflSky(reflect(worldDir, normal), normal, roughness) : vec3(0.0);
#if METAL_CLOUDS
            if (analyticSky && !isWaterSurface && occluder > 0.01 && ssr.a < 0.98
                && max(f0.r, max(f0.g, f0.b)) > METAL_CLOUD_F0 * (1.0 - puddleK)) {
                reflSky = metalReflClouds(reflSky, worldPos, reflect(worldDir, normal), normal, roughness);
            }
#endif
            outColor = indirectSpecular(
                IBLParameters,
                ssr,
                f0,
                worldDir,
                normal,
                ConvolutionType.r,
                LastSpecularIBLIdx.r,
                roughness,
                occluder,
                reflSky,
                analyticSky
            );
            // fix 165: tanah basah (bukan genangan, bukan logam) = Schlick dengan batas atas
            float filmK = gWetFilm * (1.0 - metalness);
            if (analyticSky && filmK > 0.0) {
                float nv = clamp(dot(normal, -worldDir), 0.12, 1.0);   // fix 208: tanpa tepi Fresnel terang di sudut sangat landai
                float fw = WET_FILM_F0 + (WET_FILM_F_MAX - WET_FILM_F0) * pow(1.0 - nv, 5.0);
                vec3 env = mix(reflSky, ssr.rgb, ssr.a) * occluder;
                outColor = mix(outColor, env * fw, filmK);
            }
            // fix 188: bagian ini digambar pass akhir (SSR + awan). Hanya dikurangi kalau pass itu memang jalan.
// fix 189: pantulan lingkungan di celah / sudut teduh dibatasi AO (tidak bocor)
            if (!isWaterSurface) {
                float specAO = vanillaAOTerm(float(data16.a >> 8) / 255.0);
                // fix 268: peredam hanya untuk bagian langit; hit SSR tampil penuh seperti Mirai
                outColor *= mix(specularOcclusion(clamp(dot(normal, -worldDir), 0.0, 1.0), specAO, roughness), 1.0, ssr.a);
                // fix 229: lapisan pantulan langit pucat di blok kering bukan logam diredam
                if (gWetPuddle <= 0.0) outColor *= mix(1.0, 0.35, smoothstep(0.2, 0.5, roughness) * (1.0 - metalness) * (1.0 - ssr.a));
            }
            }
            // DeferredWater then draws over the frame with alpha 0.5 .. 0.65: dst * (1 - alpha). The reflection written here (probe + SSR) is part of dst
            // and came out at 35 .. 50 %, "covered" by the water colour. Put back what the water pass takes away.
            if (isWaterSurface && INDIRECT_WATER_COMPOSED == 0) outColor *= INDIRECT_WATER_BOOST;
        }

#if INDIRECT_DEBUG == 1
        outColor = vec3(SSRParameters.r > 0.0 ? 1.0 : 0.0, IBLParameters.r > 0.0 ? 1.0 : 0.0, ssr.a);
#elif INDIRECT_DEBUG == 2
        outColor = ssr.rgb * ssr.a;
#endif
        outColor = preExposeLighting(max(san(outColor.rgb), vec3(0.0)), exposure);   // fix 189: tanpa NaN
        outColor += preExposeLighting(san(ssptAdd), exposure);
    }

    fragColor = vec4(outColor, 1.0);
}
#endif //DO_INDIRECT_SPECULAR_SHADING_PASS

#if DO_INDIRECT_SPECULAR_UPSCALE_PASS
SAMPLER2D(s_SpecularLighting);
SAMPLER2D(s_SceneDepth);

layout(location = 0) in vec2 v_texcoord0;
out vec4 fragColor;

void main() {
    fragColor = vec4(0.0);
    if (texture(s_SceneDepth, v_texcoord0).r < 1.0)
        fragColor.rgb = texture(s_SpecularLighting, v_texcoord0).rgb;
}
#endif //DO_INDIRECT_SPECULAR_UPSCALE_PASS
#endif //SHADER_STAGE__FRAGMENT
