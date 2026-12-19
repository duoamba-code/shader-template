#ifndef SSR_SAMPLE_INCLUDED
#define SSR_SAMPLE_INCLUDED

// Reads the reflection buffer written by the ScreenSpaceReflections material (screen_space_reflection.glsl).
// The buffer holds colour * confidence (premultiplied, pre-exposed like the final frame) and the confidence.
// Returns the colour of what is reflected (scene referred, NOT premultiplied) in rgb and the confidence in a.
// Needs lib/common.glsl (san, hdrLimit, unExposeLighting). `exposure` = PreviousFrameAverageLuminance.
vec4 sampleSSR(sampler2D tex, vec2 uv, float exposure) {
    vec4 s = textureLod(tex, uv, 0.0);
    float a = clamp(san(s.a), 0.0, 1.0);
    if (a < 0.004) return vec4(0.0);
    vec3 c = san(s.rgb) / a;
    c = hdrLimit(unExposeLighting(c, exposure), HDR_REFL_MAX);
    return vec4(c, a);
}

#endif
