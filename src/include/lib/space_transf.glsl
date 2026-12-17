#ifndef SPACE_TRANSFORMS_INCLUDED
#define SPACE_TRANSFORMS_INCLUDED

vec3 projToWorld(vec3 projPos, mat4 invViewProj) {
    vec4 worldPos = invViewProj * vec4(projPos, 1.0);
    return worldPos.xyz / worldPos.w;
}

#endif
