#ifndef SSR_SAMPLE_INCLUDED
#define SSR_SAMPLE_INCLUDED

#define SSR_DEBUG 0   // 1 = show the confidence of the SSR buffer, 2 = show the reflected colour (water / smooth blocks show it directly)

// Reads the reflection buffer written by the ScreenSpaceReflections material (screen_space_reflection.glsl).
// The buffer holds colour * confidence (premultiplied, pre-exposed like the final frame) and the confidence.
// Returns the colour of what is reflected (scene referred, NOT premultiplied) in rgb and the confidence in a.
// Needs lib/common.glsl (san, hdrLimit, unExposeLighting). `exposure` = PreviousFrameAverageLuminance.
vec4 sampleSSR(sampler2D tex, vec2 uv, float exposure) {
    vec4 s = textureLod(tex, uv, 0.0);
    float a = clamp(san(s.a), 0.0, 1.0);
    if (a < 0.004) return vec4(0.0);
    vec3 c = max(san(s.rgb), vec3(0.0)) / a;
    c = hdrLimit(unExposeLighting(c, exposure), HDR_REFL_MAX);
#if SSR_DEBUG == 1
    return vec4(vec3(a), 1.0);                       // confidence as grey: where does the SSR buffer say "reflection"?
#elif SSR_DEBUG == 2
    return vec4(c / (1.0 + max(c.r, max(c.g, c.b))), 1.0);   // reflected colour as stored (tonemapped), full weight
#endif
    return vec4(c, a);
}

#endif
