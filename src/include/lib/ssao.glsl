#ifndef SSAO_INCLUDED
#define SSAO_INCLUDED

// SSAO ringan (estimator ala Alchemy): sampel spiral, sadar kedalaman (benda jauh di depan / belakang diabaikan).
// Dipakai hanya pada ambient, jadi di bawah matahari nyaris tidak terlihat dan jelas di tempat teduh.
float calcSSAO(vec3 P, vec3 N, vec2 uv, vec2 ndc) {
    float dist = length(P);
    float fade = 1.0 - smoothstep(40.0, 72.0, dist);
    if (fade <= 0.0 || dist < 0.6) return 1.0;

    // jari-jari dunia -> jari-jari UV
    vec2 r = 0.5 * SSAO_RADIUS * vec2(abs(u_proj[0][0]), abs(u_proj[1][1])) / dist;
    r *= min(1.0, 0.09 / max(r.y, 1e-5));

    float noise = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    float occ = 0.0;
    for (int i = 0; i < SSAO_SAMPLES; i++) {
        float k = (float(i) + noise) / float(SSAO_SAMPLES);
        float a = float(i) * 2.39996323 + noise * 6.2831853;
        vec2 o = vec2(cos(a), sin(a)) * r * mix(0.12, 1.0, k);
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
        if (len < 1e-4) continue;
        float range = 1.0 - smoothstep(SSAO_RADIUS * 0.7, SSAO_RADIUS * 1.6, len);
        // bias membesar dengan jarak: kedalaman kurang presisi, bidang datar tidak boleh menggelap
        occ += max(dot(N, v) / len - (0.08 + 0.002 * dist), 0.0) * range;
    }
    float ao = 1.0 - SSAO_STRENGTH * 2.0 * occ / float(SSAO_SAMPLES);
    return mix(1.0, clamp(ao, SSAO_MIN, 1.0), fade);
}

#endif
