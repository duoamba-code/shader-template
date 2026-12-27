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

#define BLOOM_KNEE 0.35     // lebar transisi ambang (halus, tanpa potongan keras)
#define BLOOM_CORE 0.05     // pendar tambahan di sumber terang (0 = hanya halo). Terlalu besar = gambar pucat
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
    float k = w / (1.0 + 0.05 * luminance(c));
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
    vec2 h = ViewportScale.xy / ViewportScale.zw * BLOOM_RADIUS;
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
        // fix 215: glow adalah RATA-RATA yang sudah diburamkan, jadi sumber kecil (obor, lampu) nilainya rendah: ambang 0.70 membuang semuanya
        // fix 243: lapisan lembut ke seluruh gambar (tanpa ambang). Campuran, bukan tambahan: terang rata-rata tidak naik
        base = mix(base, glow, clamp(BLOOM_SOFT * amount, 0.0, 0.6));
        if (BLOOM_THRESHOLD > 0.0) glow *= smoothstep(BLOOM_THRESHOLD, BLOOM_THRESHOLD + BLOOM_KNEE, l);
        // halo hanya tumpah ke piksel yang lebih gelap dari pendarnya, jadi langit / bidang rata tidak ikut memutih
        base += (max(glow - base, vec3(0.0)) + glow * BLOOM_CORE) * (BLOOM_STRENGTH * amount * adapt);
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
