#ifndef CLOUDS_INCLUDED
#define CLOUDS_INCLUDED

// Cumulus built at run time from the baked 3D Worley volume (layer CLOUD_LAYER of textures/rand.png).
// Needs common.glsl, atmosphere.glsl (setupAtmosphere already called).

#include "cloud_shape.glsl"

// Beams in the haze: 6 points along the view ray look towards the light and check the cloud coverage there.
float cloudShafts(vec3 rd, vec3 ld, vec2 fragCoord, vec2 jitter, float maxDist) {
    float c = max(dot(rd, ld), 0.0);
    float glow = c * c * c * c;
    glow = max(glow - 0.05, 0.0) / 0.95;    // jauh dari matahari: tidak dihitung, tanpa garis batas
    if (CLOUD_SHAFT_STRENGTH <= 0.0 || glow <= 0.0 || ld.y < 0.01) return 0.0;
    // Sampel dibentang dari kamera sampai titik sinar pandang MENEMBUS lapisan awan. Diproyeksikan ke arah matahari,
    // ujung-ujungnya = bayangan awan di kamera dan awan yang terlihat di piksel ini, jadi berkas sejajar dengan celahnya.
    float planeY = CLOUD_THICK * CLOUD_SHAFT_PLANE;
    float below = planeY - clLocal(vec3(0.0)).y;            // unit awan dari kamera ke bidang
    if (below <= 0.0) return 0.0;                           // kamera di atas lapisan
    float tPlane = rd.y > 1e-3 ? below / (rd.y * CLOUD_UNITS) : CLOUD_SHAFT_MAXDIST;
    float tEnd = min(min(tPlane, maxDist), CLOUD_SHAFT_MAXDIST);
    float seg = tEnd / 6.0;
    float lit = 0.0;
    for (int i = 0; i < 6; i++) {
        // sampel tetap (tanpa noise per frame): tidak berkedip
        vec3 p = clLocal(rd * (seg * (float(i) + 0.5)));
        float cover = 0.0;
        for (int k = 0; k < 2; k++) {   // dua ketinggian dalam lapisan, sepanjang arah matahari
            float h = CLOUD_THICK * (k == 0 ? CLOUD_SHAFT_PLANE : 0.5);
            vec3 q = p + ld * (max(h - p.y, 0.0) / max(ld.y, 0.05));
            cover = max(cover, clBody(q + clWarp(q), q.y / CLOUD_THICK, CLOUD_SOFT + 0.25, 0.0) / CLOUD_DENSITY * 2.0);
        }
        lit += 1.0 - clamp(cover, 0.0, 1.0);
    }
    float nearFade = smoothstep(0.0, 500.0, tEnd) * smoothstep(0.01, 0.10, ld.y);          // benda dekat menutup hampir seluruh berkas
    float horizon = smoothstep(0.0, 0.12, below / CLOUD_THICK);
    return glow * lit / 6.0 * nearFade * horizon * CLOUD_SHAFT_STRENGTH;
}

// fix 288: porsi jalur pandang yang kena matahari (1 = tidak ada awan yang membayangi). Sampel sama dengan cloudShafts.
float cloudAirLit(vec3 rd, vec3 ld) {
    float planeY = CLOUD_THICK * CLOUD_SHAFT_PLANE;
    float below = planeY - clLocal(vec3(0.0)).y;
    if (below <= 0.0 || ld.y < 0.01) return 1.0;
    float tPlane = rd.y > 1e-3 ? below / (rd.y * CLOUD_UNITS) : CLOUD_SHAFT_MAXDIST;
    float seg = min(tPlane, CLOUD_SHAFT_MAXDIST) / 6.0;
    float lit = 0.0;
    for (int i = 0; i < 6; i++) {
        vec3 p = clLocal(rd * (seg * (float(i) + 0.5)));
        vec3 q = p + ld * (max(planeY - p.y, 0.0) / max(ld.y, 0.05));
        float cover = clBody(q + clWarp(q), q.y / CLOUD_THICK, CLOUD_SOFT + 0.25, 0.0) / CLOUD_DENSITY * 2.0;
        lit += 1.0 - clamp(cover, 0.0, 1.0);
    }
    return mix(1.0, lit / 6.0, smoothstep(0.01, 0.10, ld.y));
}

// Mie matahari yang ada di dalam `back`: awan menutupnya MUTLAK, hanya tepi tipis yang meneruskan (subsurface)
vec3 gCloudBackMie = vec3(0.0);
#define CLOUD_MIE_SSS 0.6          // pendar tembus di tepi tipis (0 = mati); inti awan tebal selalu 0
#define CLOUD_LIGHT_MIN_W 0.01     // sampel dengan andil di bawah ini memakai pencahayaan murah

// How much of what lies behind stays visible through the clouds of the last applyClouds() ray (1 = no cloud).
float gCloudViewT = 1.0;

// Composites the clouds over `back`. origin = ray start in blocks relative to the camera. tScene = distance to the surface in blocks (huge for sky).
vec3 applyClouds(vec3 back, vec3 origin, vec3 rd, float tScene, vec2 fragCoord, vec2 jitter,
    int steps, int lsteps) {
    gCloudViewT = 1.0;
    vec3 ro = clLocal(origin);

    float ry = abs(rd.y) < 1e-4 ? 1e-4 : rd.y;
    float a = -ro.y / ry;
    float b = (CLOUD_THICK - ro.y) / ry;
    float t0 = max(min(a, b), 0.0);
    float t1 = min(min(max(a, b), CLOUD_MAXDIST), tScene * CLOUD_UNITS);
    if (t1 <= t0 + 1.0) return back;

    bool moon = gLig.y < 0.0;
    vec3 ld = moon ? -gLig : gLig;
    vec3 amb = max(skyIrradiance(gLig) * CLOUD_SKY_AMBIENT, CLOUD_AMBIENT_NIGHT);
    amb = mix(amb, vec3(luminance(amb)), 0.7 * gWet) * CLOUD_AMBIENT * mix(1.0, CLOUD_RAIN_AMBIENT, gWet);
    vec3 sunT = skySunTrans(ld);
    vec3 sunCol = sunT * (CLOUD_SUN * smoothstep(0.0, 0.1, ld.y))
        * (moon ? ATM_MOON_TINT * 0.05 : vec3(1.0)) * rainSunTrans(gWet);   // fix 164: sama dengan cahaya langsung di tanah
    vec3 bounced = min(mix(amb, back, 0.5), vec3(1.2));   // back can hold the sun disc

    float c = dot(rd, ld);
    float phase = mix(0.96 / (12.566 * pow(1.04 + 0.4 * c, 1.5)),
                      0.36 / (12.566 * pow(1.64 - 1.6 * c, 1.5)), 0.7);

    // sunrise / sunset: warna matahari hanya kuat di area Mie sekitar matahari
    float lowSun = 1.0 - smoothstep(CLOUD_LOW_Y0, CLOUD_LOW_Y1, ld.y);
    float mieArea = smoothstep(-0.1, 1.0, c);
    mieArea *= mieArea;
    float sunWeight = mix(0.3, mix(CLOUD_LOW_AWAY, CLOUD_LOW_NEAR, mieArea), lowSun)
        + min(CLOUD_FORWARD * phase, CLOUD_PHASE_MAX);

    float rnd = clBlue(fragCoord, jitter);
    vec3 sum = vec3(0.0);
    float trans = 1.0;
    float dSum = 0.0;
    float minStep = CLOUD_STEP_MIN * float(CLOUD_STEPS) / float(steps);
    float t = t0;
    float wT0 = -1e6, wT1 = -1e6;
    vec3 w0 = vec3(0.0), w1 = vec3(0.0);

    float fineUntil = t0;   // jangan melompat lagi sebelum titik ini
    float skip = 1.0;

    for (int i = 0; i < steps; i++) {
        if (t >= t1) break;
        // fine near the camera, coarser far away; never stops short of t1
        float dt = max(max(minStep, t * CLOUD_STEP_GROW), (t1 - t) / float(steps - i));
        float stride = min(dt * skip, t1 - t);
        float ts = t + stride * fract(rnd + float(i) * 0.618034);   // tiap langkah beda fase: tanpa pita
        vec3 p = ro + rd * ts;
        float hf = p.y / CLOUD_THICK;
        gClFbm = 0.5;
        gClBump = 0.0;
        if (ts > wT1) {
            float span = max(600.0, ts * 0.15);
            if (ts > wT1 + span) { wT0 = ts; w0 = clWarp(p); } else { wT0 = wT1; w0 = w1; }
            wT1 = wT0 + span;
            w1 = clWarp(ro + rd * wT1);
        }
        vec3 warp = mix(w0, w1, clamp((ts - wT0) / (wT1 - wT0), 0.0, 1.0));
        float soft = CLOUD_SOFT + min(dt * 0.00025, 0.08);
        float dens = clBody(p + warp, hf, soft, 1.0 - smoothstep(4000.0, 7500.0, ts));
        float tex = clamp(1.0 + (CLOUD_TEXTURE * (gClFbm - 0.5) * 3.0 + CLOUD_BILLOW_SHADE * gClBump) * (1.0 - CLOUD_RAIN_SMOOTH * gWet), 0.45, 1.5);
        // lompatan mengenai kolom berawan: jangan maju, ulangi interval ini dengan langkah halus
        if (skip > 1.0 && !gClEmpty) {
            fineUntil = t + stride;
            skip = 1.0;
            continue;
        }
        t += stride;
        skip = (gClEmpty && t >= fineUntil) ? CLOUD_EMPTY_SKIP : 1.0;
        if (dens <= 0.001) continue;

        // ---- shading halus (dari simulasi HTML): 6 sampel cahaya, hamburan ganda 6 oktaf, AO ke atas ----
        float od = 0.0, lt = 0.0, direct = 0.0;
        float sl = 30.0, dist = 0.0;
        float j0 = fract(rnd + float(i) * 0.754878);
        float st = exp(-dens * CLOUD_EXT * stride);
        bool minor = (1.0 - st) * trans < CLOUD_LIGHT_MIN_W;
        int ls = trans < CLOUD_LIGHT_CHEAP_T || minor ? 2 : 6;
        for (int n = 0; n < ls; n++) {
            vec3 lp = p + ld * (dist + sl * j0);
            float h = lp.y / CLOUD_THICK;
            if (h > 1.0) break;
            od += clBody(lp + warp, h, soft + 0.1, 0.0) * CLOUD_EXT * sl;
            dist += sl; sl *= 2.0;
        }
        od *= CLOUD_SHADOW * CLOUD_SHADOW_DARK;
        float base = sunWeight - min(CLOUD_FORWARD * phase, CLOUD_PHASE_MAX);
        float ow = 1.0, ok = 1.0;
        for (int n = 0; n < 6; n++) {
            float g = ok / (1.0 + od * 0.08);   // makin dalam, fase makin merata
            float ph = mix(atmHG(c, -0.35 * g), atmHG(c, 0.7 * g), 0.7);
            float Tr = 1.0 / (1.0 + od * ok);
            float mie = min(CLOUD_MIE * atmHG(c, CLOUD_MIE_G * g), CLOUD_MIE_MAX);   // fix 282: makin dalam, makin merata
            direct += ow * Tr * (base + min(CLOUD_FORWARD * ph, CLOUD_PHASE_MAX) + mie);
            lt += ow * Tr;
            ow *= 0.5; ok *= 0.5;
        }
        direct *= 0.83; lt *= 0.83;
        float upD = minor ? dens : clBody(p + warp + vec3(0.0, 110.0, 0.0), (p.y + 110.0) / CLOUD_THICK, soft + 0.1, 0.0);
        float ao = 0.3 + 0.7 * exp(-upD * CLOUD_EXT * 300.0);
        // ambient puncak mengikuti matahari: terang hanya bila titik ini kena sinar DAN matahari cukup tinggi
        float sunLit = clamp01(lt / 1.63);
        float topK = mix(CLOUD_TOP_SHADED, 1.0, sunLit) * mix(CLOUD_TOP_LOW_SUN, 1.0, smoothstep(0.0, 0.45, gLig.y));
        float ambK = mix(CLOUD_AMB_BOTTOM, mix(CLOUD_AMB_BOTTOM, CLOUD_AMB_TOP, topK), smoothstep(0.0, 0.7, hf));

        // awan tebal: alasnya hanya menerima sedikit cahaya yang merembes; puncak dan tepi tetap terang
        float tebal = smoothstep(0.12, 0.65, uFase);
        float alas = 1.0 - smoothstep(0.02, 0.45, hf);
        direct *= (1.0 - 0.55 * tebal * alas) * (1.0 - 0.6 * teduh() * (1.0 - smoothstep(0.1, 0.55, hf)));
        // ketebalan lapisan tidak seragam: bagian tebal gelap, bagian tipis lebih tembus cahaya
        float tekstur = 1.0;
        if (teduh() > 0.0) {   // hanya hujan; saat cerah hasilnya selalu 1
            vec3 bp = (p + warp) / CLOUD_UKURAN;
            float bercak = clWor(vec3(bp.x / 620.0, 0.83, bp.z / 620.0)).r * 0.65
                         + clWor(bp / 170.0).g * 0.35;
            tekstur = mix(1.0, 0.35 + 1.5 * smoothstep(0.35, 0.85, bercak), teduh() * (1.0 - smoothstep(0.2, 0.6, hf)));
        }
        direct *= tekstur; ambK *= tekstur;
        ambK *= (1.0 - 0.35 * tebal * alas) * (1.0 - 0.3 * teduh());
        vec3 rad = direct * sunCol + ambK * amb * ao * 0.85
            + bounced * clamp01(1.0 - lt) * CLOUD_BOUNCE * dens * 1.5;
        rad *= vec3(0.95, 0.97, 1.0) * tex;
        float w = (1.0 - st) * trans;
        sum += rad * w;
        dSum += ts * w;
        trans *= st;
        if (trans < 0.06) break;
    }

    float opacity = 1.0 - clamp01((trans - 0.06) / 0.94);
    trans = 1.0 - opacity;
    if (opacity <= 0.001) return back;
    float dC = dSum / opacity;
    // putih ditekan halus, lalu sedikit warna langit di belakangnya supaya awan menyatu
    float cloudLum = luminance(sum) / opacity;
    if (cloudLum > CLOUD_WHITE_KNEE) {
        float over = cloudLum - CLOUD_WHITE_KNEE;
        sum *= (CLOUD_WHITE_KNEE + over / (1.0 + over / CLOUD_WHITE_KNEE)) / cloudLum;
    }
    vec3 mieB = min(gCloudBackMie, back);   // fix 288: dikeluarkan dulu, jadi pudar jarak pun tidak membawanya ke depan awan
    back -= mieB;
    sum = mix(sum, min(back, vec3(1.5)) * opacity, CLOUD_SKY_BLEND * smoothstep(1500.0, 7000.0, dC));
    float fade = max(1.0 - exp(-dC * CLOUD_AIR * (1.0 + CLOUD_AIR_RAIN * gWet)), smoothstep(0.65, 1.0, dC / CLOUD_MAXDIST));
    gCloudViewT = mix(trans, 1.0, fade);
    // The sun / moon disc and its glare are 10 - 30x brighter than the sky, so the thin cloud edges (trans 0.2 - 0.6) and the
    // distance fade still left a bright dot shining through the cloud. That bright part ("peak") is blocked much harder:
    // trans^3, and only a small share of the distance fade (clouds in front of the sun stay in front of it).
    // fix 173: pemisahan harus monoton. Dulu peak = back * smoothstep(LOW, HIGH, lum): base TURUN saat langit makin terang
    // (lum 2 -> 6 membuat base 2 -> 0), jadi muncul cincin gelap di sekitar matahari. Sekarang base jenuh halus di HIGH.
    float backLum = max(luminance(back), 1e-4);
    float knee = CLOUD_SUN_PEAK_HIGH - CLOUD_SUN_PEAK_LOW;
    float baseLum = backLum <= CLOUD_SUN_PEAK_LOW ? backLum
        : CLOUD_SUN_PEAK_LOW + knee * (1.0 - exp(-(backLum - CLOUD_SUN_PEAK_LOW) / knee));
    vec3 peak = back * (1.0 - baseLum / backLum);
    vec3 base = back - peak;
    float peakT = trans * trans * trans;
    vec3 outBase = mix(base * trans + sum, base, fade);
    vec3 outPeak = peak * mix(peakT, 1.0, fade * CLOUD_SUN_PEAK_FADE);
    #if CLOUD_DEBUG_GRID
    if (rd.y > 0.01 && ro.y < 0.0) {
        vec2 g = fract((ro.xz + rd.xz * (-ro.y / rd.y)) / (64.0 * CLOUD_UNITS));
        if (min(g.x, g.y) < 0.03) return vec3(1.0, 0.0, 0.0);
    }
#endif
    float mieT = mix(trans, 1.0, smoothstep(0.85, 1.0, fade));   // lepas hanya untuk awan yang praktis sudah hilang di horizon
    vec3 mie = mieB * (mieT + CLOUD_MIE_SSS * opacity * (1.0 - opacity));
    return (outBase + outPeak + mie) * (1.0 + (rnd - 0.5) * 0.015 * opacity);   // breaks 8 bit banding
}

#endif
