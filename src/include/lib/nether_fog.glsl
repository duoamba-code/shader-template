#ifndef NETHER_FOG_INCLUDED
#define NETHER_FOG_INCLUDED

// Kabut Nether per bioma. Shader tidak tahu nama bioma, jadi bioma dikenali dari FogColor yang dikirim game,
// yaitu "air > fog_color" di pack/fogs/*.json. KUNCI di bawah harus sama dengan warna di file itu.
// Yang diatur untuk tampilan: WARNA, TEBAL (makin besar makin pekat), PIJAR (cahaya lava dari bawah).

#define NETHER_FOG_BRIGHT 0.6    // terang kabut (semua bioma)
#define NETHER_GLOW 0.8          // pijar lava (semua bioma)
#define NETHER_FOG_START 8.0     // blok tanpa kabut di dekat kamera
#define NETHER_FOG_DEBUG 0       // 1 = kabut diganti warna penanda bioma yang terdeteksi

#define NF_RGB(r, g, b) (vec3(r, g, b) / 255.0)

// ---- Nether Wastes (kunci #4A1A0C) ----
#define NF_WASTES_COLOR NF_RGB(74.0, 26.0, 12.0)
#define NF_WASTES_DENSITY 0.0136
#define NF_WASTES_GLOW 1.0
// ---- Crimson Forest (kunci #4C0B14) ----
#define NF_CRIMSON_COLOR NF_RGB(82.0, 10.0, 18.0)
#define NF_CRIMSON_DENSITY 0.0150
#define NF_CRIMSON_GLOW 0.7
// ---- Warped Forest (kunci #0B3628, kehijauan) ----
#define NF_WARPED_COLOR NF_RGB(10.0, 58.0, 42.0)
#define NF_WARPED_DENSITY 0.0143
#define NF_WARPED_GLOW 0.35
// ---- Soul Sand Valley (kunci #16343F) ----
#define NF_SOUL_COLOR NF_RGB(22.0, 56.0, 68.0)
#define NF_SOUL_DENSITY 0.0165
#define NF_SOUL_GLOW 0.4
// ---- Basalt Deltas (kunci #4B4650) ----
#define NF_BASALT_COLOR NF_RGB(78.0, 72.0, 82.0)
#define NF_BASALT_DENSITY 0.0210
#define NF_BASALT_GLOW 0.6

// bobot tajam di dekat warna kunci; di perbatasan bioma game mencampur FogColor, jadi hasilnya ikut bercampur halus
void netherBiome(vec3 fog, vec3 key, vec3 color, float density, float glow, vec3 mark,
    inout vec3 sumColor, inout vec2 sumParam, inout float total) {
    vec3 d = fog - key;
    float w = 1.0 / (dot(d, d) + 0.0004);
    w *= w;
#if NETHER_FOG_DEBUG
    color = mark;
#endif
    sumColor += color * w;
    sumParam += vec2(density, glow) * w;
    total += w;
}

vec3 netherFog(vec3 color, vec3 fogColor, vec3 dir, float dist) {
    vec3 fog = max(fogColor, vec3(0.0));
    // cadangan untuk warna yang tidak dikenal (pack lain): pakai FogColor apa adanya
    float total = 1.0 / (0.12 * 0.12 * 0.12 * 0.12);
    vec3 sumColor = fog * total;
    vec2 sumParam = vec2(0.016, 0.8) * total;
    netherBiome(fog, NF_RGB(74.0, 26.0, 12.0), NF_WASTES_COLOR, NF_WASTES_DENSITY, NF_WASTES_GLOW, vec3(1.0, 0.5, 0.0), sumColor, sumParam, total);
    netherBiome(fog, NF_RGB(76.0, 11.0, 20.0), NF_CRIMSON_COLOR, NF_CRIMSON_DENSITY, NF_CRIMSON_GLOW, vec3(1.0, 0.0, 0.0), sumColor, sumParam, total);
    netherBiome(fog, NF_RGB(11.0, 54.0, 40.0), NF_WARPED_COLOR, NF_WARPED_DENSITY, NF_WARPED_GLOW, vec3(0.0, 1.0, 0.0), sumColor, sumParam, total);
    netherBiome(fog, NF_RGB(22.0, 52.0, 63.0), NF_SOUL_COLOR, NF_SOUL_DENSITY, NF_SOUL_GLOW, vec3(0.0, 0.5, 1.0), sumColor, sumParam, total);
    netherBiome(fog, NF_RGB(75.0, 70.0, 80.0), NF_BASALT_COLOR, NF_BASALT_DENSITY, NF_BASALT_GLOW, vec3(1.0), sumColor, sumParam, total);

    vec3 fogLin = pow(sumColor / total, vec3(2.2)) * NETHER_FOG_BRIGHT;
    vec2 param = sumParam / total;   // x = tebal, y = pijar
    vec3 glow = fogLin * vec3(1.6, 0.9, 0.5) * (NETHER_GLOW * param.y * smoothstep(0.15, -0.7, dir.y));
    float f = min(1.0 - exp(-max(dist - NETHER_FOG_START, 0.0) * param.x), 0.96);
    return mix(color, fogLin + glow, f);
}
#endif
