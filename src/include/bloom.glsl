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
#endif
SAMPLER2D(s_BlurPyramidTexture);

#include "lib/common.glsl"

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
// uvn = koordinat layar 0..1. Hanya yang jauh lebih terang dari abu tengah (HDR pra-eksposur) yang memantul di lensa.
vec3 flareSource(vec2 uvn) {
    if (any(lessThan(uvn, vec2(0.0))) || any(greaterThan(uvn, vec2(1.0)))) return vec3(0.0);
    vec4 t = bloomTap(uvn * ViewportScale.xy);
    vec3 c = bloomSafe(t.rgb) / max(san(t.a), 1.0);
    float l = luminance(c);
    float edge = smoothstep(0.0, 0.15, min(min(uvn.x, 1.0 - uvn.x), min(uvn.y, 1.0 - uvn.y)));
    return c * (max(l - FLARE_THRESHOLD, 0.0) / max(l, 1e-4)) * edge;
}

// dispersi lensa: tiap panjang gelombang dibiaskan sedikit berbeda (merah paling luar)
vec3 flareDisperse(vec2 p, float k) {
    return vec3(
        flareSource(0.5 + p * (k * (1.0 + FLARE_DISPERSION))).r,
        flareSource(0.5 + p * k).g,
        flareSource(0.5 + p * (k * (1.0 - FLARE_DISPERSION))).b);
}

vec3 lensFlare(vec2 uvn) {
    vec2 p = uvn - 0.5;
    float aspect = (ViewportScale.z * ViewportScale.x) / max(ViewportScale.w * ViewportScale.y, 1.0);
    // ghost: pantulan antar elemen lensa, segaris dengan sumber dan pusat layar
    vec3 f = flareDisperse(p, -0.55) * 0.50
           + flareDisperse(p, -1.35) * 0.30
           + flareDisperse(p, -2.60) * 0.15
           + flareDisperse(p,  0.45) * 0.20;
    // halo: cincin tipis
    vec2 q = p * vec2(aspect, 1.0);
    float r = length(q);
    if (r > 1e-4) {
        vec2 h = (q / r) * 0.42 / vec2(aspect, 1.0);
        float ring = 1.0 - smoothstep(0.0, 0.22, abs(r - 0.42));
        f += flareSource(uvn - h) * ring * 0.25;
    }
    f *= 1.0 - smoothstep(0.35, 0.75, length(p));   // memudar ke sudut layar
    return f / (1.0 + luminance(f));                // sumber sangat terang tetap samar
}
#endif

void main() {
    vec4 b = bloomUp();
#if BLOOM_BLEND_PASS
    vec3 base = max(san(texture(s_HDRi, v_texcoord0).rgb), vec3(0.0));
#if BLOOM_ENABLED
    vec3 glow = b.rgb / max(b.a, 1.0);
    // hanya limpahan ke tempat yang lebih gelap: gambar tidak memutih / tidak jadi terang merata
    base += max(glow - base, vec3(0.0)) * BLOOM_STRENGTH;
#endif
#if FLARE_ENABLED
    base += bloomSafe(lensFlare(v_texcoord0 / max(ViewportScale.xy, vec2(1e-4)))) * FLARE_STRENGTH;
#endif
    fragColor = vec4(base, 1.0);
#else
    fragColor = b;
#endif
}
#endif
#endif
