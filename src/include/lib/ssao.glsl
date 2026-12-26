#ifndef SSAO_INCLUDED
#define SSAO_INCLUDED

// SSAO sudut: jangkauan lebar, falloff halus, sampel dekat diabaikan. Hasilnya gradasi lembut di pertemuan antar blok, bukan garis tepi.
// Pola diputar 2x2 piksel; main() merata-ratakan per blok 2x2 lewat turunan (efektif +- 4x lebih halus tanpa baca depth tambahan).
float calcSSAO(vec3 P, vec3 N, vec2 uv, vec2 ndc) {
    float dist = length(P);
    float fade = 1.0 - smoothstep(40.0, 72.0, dist);
    if (fade <= 0.0 || dist < 0.6) return 1.0;

    vec2 r = 0.5 * SSAO_RADIUS * vec2(abs(u_proj[0][0]), abs(u_proj[1][1])) / dist;
    r *= min(1.0, 0.16 / max(r.y, 1e-5));

    vec2 q = mod(floor(gl_FragCoord.xy), 2.0);
    float rot = (q.x * 2.0 + q.y * 3.0 - q.x * q.y * 4.0) * 0.25;   // 0, .75, .5, .25
    float occ = 0.0;
    for (int i = 0; i < SSAO_SAMPLES; i++) {
        float k = (float(i) + 0.5) / float(SSAO_SAMPLES);
        float a = float(i) * 2.39996323 + rot * 1.5707963;
        vec2 o = vec2(cos(a), sin(a)) * r * mix(0.25, 1.0, sqrt(k));
        vec2 suv = uv + o;
        if (any(lessThan(suv, vec2(0.0))) || any(greaterThan(suv, vec2(1.0)))) continue;
        float d = sampleDepth(s_SceneDepth, suv);
        if (d >= 1.0) continue;
#if TRANSPILE_TARGET__GLSL
        vec2 sndc = ndc + o * 2.0;
#else
        vec2 sndc = ndc + vec2(o.x, -o.y) * 2.0;
#endif
        vec3 v = projToWorld(vec3(sndc, d), u_invViewProj) - P;
        float len = length(v);
        if (len < 0.08) continue;
        float range = 1.0 - smoothstep(SSAO_RADIUS * 0.4, SSAO_RADIUS * 1.3, len);
        occ += max(dot(N, v) / len - (0.15 + 0.002 * dist), 0.0) * range;
    }
    float ao = 1.0 - SSAO_STRENGTH * 2.0 * occ / float(SSAO_SAMPLES);
    return mix(1.0, clamp(ao, SSAO_MIN, 1.0), fade);
}

#endif
