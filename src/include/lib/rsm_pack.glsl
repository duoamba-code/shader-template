#ifndef RSM_PACK_INCLUDED
#define RSM_PACK_INCLUDED

// RSM disimpan di dua kanal SpecularLighting (g, b) supaya r (penanda air) dan alpha tidak berubah:
// g = luma, b = kroma 5 + 5 bit (bilangan bulat <= 990, tepat di half float). Netral tepat netral.
vec2 rsmPack(vec3 c) {
    float y = dot(c, vec3(0.25, 0.5, 0.25));
    if (y <= 1e-6) return vec2(0.0, 495.0);
    float co = clamp((c.r - c.b) * 0.5 / (2.0 * y), -1.0, 1.0);
    float cg = clamp((-c.r + 2.0 * c.g - c.b) * 0.25 / y, -1.0, 1.0);
    return vec2(y, floor(co * 15.0 + 15.5) * 32.0 + floor(cg * 15.0 + 15.5));
}

vec3 rsmUnpack(vec2 v) {
    float a = floor((v.y + 0.5) / 32.0);
    float co = (a - 15.0) / 15.0 * 2.0 * v.x;
    float cg = (floor(v.y + 0.5) - a * 32.0 - 15.0) / 15.0 * v.x;
    return max(vec3(v.x + co - cg, v.x + cg, v.x - co - cg), vec3(0.0));
}

#endif
