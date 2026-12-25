///////////////////////////////////////////////////////////
// Bloom: piramida "dual filter" (5 tap turun, 8 tap naik), tanpa ambang, aman NaN / Inf.
///////////////////////////////////////////////////////////
#if SHADER_STAGE__VERTEX
uniform vec4 ViewportScale;

in vec3 a_position;
in vec2 a_texcoord0;

out vec2 v_texcoord0;

void main() {
    v_texcoord0 = a_texcoord0 * ViewportScale.xy;
    gl_Position = vec4(a_position.xy * 2.0 - 1.0, 0.0, 1.0);
}
#endif

#if SHADER_STAGE__FRAGMENT
uniform vec4 ViewportScale;

#if BLOOM_BLEND_PASS
SAMPLER2D(s_HDRi);
SAMPLER2D(s_AverageLuminance);
uniform vec4 BloomParams;   // x = slider Bloom Intensity (bawaan 0.5)
#endif
SAMPLER2D(s_BlurPyramidTexture);

#include "lib/common.glsl"
#include "lib/exposure.glsl"

#define BLOOM_MAX 64.0      // batas nilai satu sampel: titik sangat terang tidak meledak jadi kotak

in vec2 v_texcoord0;
out vec4 fragColor;

// NaN / Inf -> 0, negatif -> 0, dibatasi
vec3 bloomSafe(vec3 c) {
    return clamp(san(c), vec3(0.0), vec3(BLOOM_MAX));
}

vec2 bloomUvMax() {
    return (floor(ViewportScale.zw * ViewportScale.xy) - 0.5) / ViewportScale.zw;
}

vec4 bloomTap(vec2 uv) {
    return texture(s_BlurPyramidTexture, clamp(uv, vec2(0.0), bloomUvMax()));
}

#if DF_DOWN_SAMPLE_PASS || THRESHOLDED_DOWN_SAMPLE_PASS
// rata-rata berbobot 1 / (1 + luma): satu piksel sangat terang tidak membuat bloom berkedip
void bloomAdd(vec2 uv, float w, inout vec3 sum, inout float total) {
    vec3 c = bloomSafe(bloomTap(uv).rgb);
    float k = w / (1.0 + 0.25 * luminance(c));
    sum += c * k;
    total += k;
}

void main() {
    vec2 o = 1.0 / ViewportScale.zw;
    vec3 sum = vec3(0.0);
    float total = 0.0;
    bloomAdd(v_texcoord0, 4.0, sum, total);
    bloomAdd(v_texcoord0 + vec2(-o.x, -o.y), 1.0, sum, total);
    bloomAdd(v_texcoord0 + vec2( o.x, -o.y), 1.0, sum, total);
    bloomAdd(v_texcoord0 + vec2(-o.x,  o.y), 1.0, sum, total);
    bloomAdd(v_texcoord0 + vec2( o.x,  o.y), 1.0, sum, total);
    fragColor = vec4(bloomSafe(sum / max(total, 1e-5)), 1.0);
}
#endif

#if BLOOM_BLEND_PASS || DF_UP_SAMPLE_PASS
// a ikut disaring: kalau engine MENJUMLAH level saat naik, a = jumlah level dan dipakai untuk merata-rata
vec4 bloomUp() {
    vec2 h = ViewportScale.xy / ViewportScale.zw;
    vec4 s = bloomTap(v_texcoord0 + vec2(-2.0 * h.x, 0.0))
           + bloomTap(v_texcoord0 + vec2( 2.0 * h.x, 0.0))
           + bloomTap(v_texcoord0 + vec2(0.0, -2.0 * h.y))
           + bloomTap(v_texcoord0 + vec2(0.0,  2.0 * h.y))
           + 2.0 * (bloomTap(v_texcoord0 + vec2(-h.x, -h.y))
                  + bloomTap(v_texcoord0 + vec2( h.x, -h.y))
                  + bloomTap(v_texcoord0 + vec2(-h.x,  h.y))
                  + bloomTap(v_texcoord0 + vec2( h.x,  h.y)));
    s /= 12.0;
    return vec4(bloomSafe(s.rgb), clamp(san(s.a), 0.0, 16.0));
}

#if BLOOM_BLEND_PASS && FLARE_ENABLED
// Flare TIDAK menyalin gambar: cari dulu pusat dan kekuatan sumber paling terang, lalu gambar lingkaran lembut.
// toExp = pengali dari warna pra-eksposur ke terang sesudah eksposur.
vec3 flareFind(float toExp, out vec2 pos) {
    vec3 col = vec3(0.0);
    pos = vec2(0.0);
    float total = 0.0;
    float peak = 0.0;
    for (int y = 0; y < 5; y++) {
        for (int x = 0; x < 8; x++) {
            vec2 uv = (vec2(float(x), float(y)) + 0.5) / vec2(8.0, 5.0);
            vec4 t = bloomTap(uv * ViewportScale.xy);
            vec3 c = bloomSafe(t.rgb) / max(san(t.a), 1.0);
            float e = max(luminance(c) * toExp - FLARE_THRESHOLD, 0.0);
            float w = e * e;
            pos += uv * w;
            col += c * toExp * w;
            total += w;
            peak = max(peak, e);
        }
    }
    if (total <= 1e-6) return vec3(0.0);
    pos /= total;
    col /= total;
    col /= max(max(col.r, max(col.g, col.b)), 1e-4);   // hanya warnanya
    return col * (peak / (peak + 2.0));                // naik halus, tidak pernah lewat 1
}

float flareDisc(vec2 p, vec2 centre, float radius) {
    float d = length(p - centre) / radius;
    return exp(-d * d * 2.0);                          // tepi sangat lembut, tanpa garis
}

vec3 lensFlare(vec2 uvn, float toExp) {
    vec2 src;
    vec3 col = flareFind(toExp, src);
    if (max(col.r, max(col.g, col.b)) <= 0.0) return vec3(0.0);
    vec2 asp = vec2((ViewportScale.z * ViewportScale.x) / max(ViewportScale.w * ViewportScale.y, 1.0), 1.0);
    vec2 p = (uvn - 0.5) * asp;
    vec2 s = (src - 0.5) * asp;
    vec3 f = vec3(0.9, 0.95, 1.0) * flareDisc(p, s * -0.45, 0.10) * 0.50
           + vec3(1.0, 0.85, 0.7) * flareDisc(p, s * -0.90, 0.18) * 0.30
           + vec3(0.7, 0.85, 1.0) * flareDisc(p, s * -1.50, 0.28) * 0.20
           + vec3(1.0, 0.9, 0.8) * flareDisc(p, s * 0.45, 0.06) * 0.35;
    float ring = (length(p) - 0.48) / 0.10;
    f += exp(-ring * ring) * flareDisc(p, -s, 0.60) * 0.15;
    return col * f;
}
#endif

void main() {
    vec4 b = bloomUp();
#if BLOOM_BLEND_PASS
    vec3 base = max(san(texture(s_HDRi, v_texcoord0).rgb), vec3(0.0));
    // slider game: 0 = mati total, 0.5 = bawaan, 1 = dua kali
    float amount = clamp(san(BloomParams.x), 0.0, 1.0) * 2.0;
    if (amount > 0.001) {
        float avg = san(texture(s_AverageLuminance, vec2(0.5)).r);
        // dari pra-eksposur (MIDDLE_GRAY / avg) ke terang layar (autoExposure), sama dengan tonemap
        float toExp = avg > 0.0 ? autoExposure(avg) * max(avg, 1e-4) / MIDDLE_GRAY : 1.0;
        float adapt = avg > 0.0 ? clamp(pow(BLOOM_REF_LUM / max(avg, 1e-4), BLOOM_ADAPT), 0.6, 1.6) : 1.0;
#if BLOOM_ENABLED
        vec3 glow = b.rgb / max(b.a, 1.0);
        float l = luminance(glow) * toExp;
        glow *= max(l - BLOOM_THRESHOLD, 0.0) / max(l, 1e-4);   // hanya yang terang di layar
        base += max(glow - base * 0.5, vec3(0.0)) * (BLOOM_STRENGTH * amount * adapt);
#endif
#if FLARE_ENABLED
        vec3 fl = lensFlare(v_texcoord0 / max(ViewportScale.xy, vec2(1e-4)), toExp);
        base += fl * (FLARE_STRENGTH * amount / max(toExp, 1e-4));
#endif
    }
#if BLOOM_DEBUG
    vec2 q = v_texcoord0 / max(ViewportScale.xy, vec2(1e-4));
#if TRANSPILE_TARGET__GLSL
    q.y = 1.0 - q.y;
#endif
    if (q.x < 0.3 && q.y < 0.2) {
        int k = int(q.y * 20.0);
        base = vec3(q.x / 0.3 < BloomParams[k] ? 1.0 : 0.02);
    }
#endif
    fragColor = vec4(base, 1.0);
#else
    fragColor = b;
#endif
}
#endif
#endif
