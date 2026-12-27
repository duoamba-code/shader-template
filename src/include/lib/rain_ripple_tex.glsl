#ifndef RAIN_RIPPLE_TEX_INCLUDED
#define RAIN_RIPPLE_TEX_INCLUDED
// Riak hujan dari textures/rain_ripple (s_RippleTexture, seperti Mirai): atlas 4x8, 32 frame 256x256.
// Pass yang punya buffer RippleTexture harus #define RAIN_RIPPLE_TEXTURE sebelum include.
#define RIPPLE_FPS 40.0
#define RIPPLE_TILE 2.5      // blok per satu petak flipbook (besar = cincin lebih besar)
#define RIPPLE_GAIN 1.7      // tekstur maksimum 0.58 -> sekitar 1.0

#ifdef RAIN_RIPPLE_TEXTURE
SAMPLER2D(s_RippleTexture);

vec2 rippleFetch(vec2 uv, float frame) {
    int i = int(mod(frame, 32.0));
    float halfTexel = 0.5 / 256.0;
    vec2 f = clamp(fract(uv), halfTexel, 1.0 - halfTexel);   // tidak bocor ke frame sebelah
    vec2 auv = (vec2(float(i & 3), float(i >> 2)) + f) / vec2(4.0, 8.0);
    return (textureLod(s_RippleTexture, auv, 0.0).rg * 255.0 - 128.0) / 127.0;
}
#endif

// kemiringan normal (x, z): 2 kali baca tekstur
vec2 rainRippleTex(vec2 xz, float t) {
#ifdef RAIN_RIPPLE_TEXTURE
    vec2 uv = xz / RIPPLE_TILE;
    float frame = t * RIPPLE_FPS;
    vec2 a = rippleFetch(uv, frame);
    vec2 b = rippleFetch(uv.yx * 0.77 + vec2(0.37, 0.61), frame + 15.0).yx;
    return (a + b) * RIPPLE_GAIN;
#else
    return vec2(0.0);
#endif
}
#endif
