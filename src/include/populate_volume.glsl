// PopulateVolume: isi froxel untuk berkas cahaya + kabut tanah. Visibilitas matahari diambil dari
// s_CascadedShadowBuffer (pass VolumetricsShadows VANILLA, sudah temporal). VolumeScattering vanilla mengintegrasinya.

// ukuran grup HARUS sama dengan vanilla per varian ThreadLimit
#if defined(THREAD_LIMIT__LIMITED_AT128) || defined(THREAD_LIMIT__LIMITED_AT_128) || defined(THREADLIMIT__LIMITEDAT128)
layout(local_size_x = 8, local_size_y = 8, local_size_z = 2) in;
#elif defined(THREAD_LIMIT__LIMITED_AT256) || defined(THREAD_LIMIT__LIMITED_AT_256) || defined(THREADLIMIT__LIMITEDAT256)
layout(local_size_x = 8, local_size_y = 8, local_size_z = 4) in;
#elif defined(THREAD_LIMIT__NATIVE) || defined(THREADLIMIT__NATIVE)
layout(local_size_x = 8, local_size_y = 8, local_size_z = 8) in;
#else
#error "PopulateVolume: nama macro ThreadLimit tidak dikenal, cek macro dari Lazurite"
#endif

uniform vec4 VolumeDimensions;
uniform vec4 VolumeNearFar;
uniform vec4 WorldOrigin;
uniform vec4 Time;
uniform vec4 DirectionalLightSourceWorldSpaceDirection;

uniform mat4 u_proj;
uniform mat4 u_invViewProj;
#include "lib/froxel_utils.glsl"

IMAGE2D_ARRAY_RO(s_CascadedShadowBuffer, r32f);
IMAGE2D_ARRAY_WO(s_ScatteringBufferOut, rgba16f);

// ---- kabut tanah -----------------------------------------------------------------------------
#define GF_DENSITY 0.022       // per blok; 0 = mati
#define GF_BASE_Y 63.0         // permukaan kabut penuh (sekitar permukaan laut)
#define GF_HEIGHT 9.0          // menipis ke atas (blok)
#define GF_SCALE 18.0          // ukuran gumpalan fbm (blok)
#define GF_NEAR 2.0            // mulai terasa (blok)
#define GF_FAR 128.0
#define GF_NOON 0.4            // kepekatan saat matahari tinggi (pagi / sore = 1)

float gfHash(vec3 p) {
    p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
    p *= 17.0;
    return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float gfNoise(vec3 x) {
    vec3 i = floor(x), f = fract(x);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(mix(gfHash(i), gfHash(i + vec3(1, 0, 0)), f.x),
                   mix(gfHash(i + vec3(0, 1, 0)), gfHash(i + vec3(1, 1, 0)), f.x), f.y),
               mix(mix(gfHash(i + vec3(0, 0, 1)), gfHash(i + vec3(1, 0, 1)), f.x),
                   mix(gfHash(i + vec3(0, 1, 1)), gfHash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float groundFog(vec3 rel, float dist) {
    vec3 wp = rel - WorldOrigin.xyz;
    float height = exp(-max(wp.y - GF_BASE_Y, 0.0) / GF_HEIGHT);
    float range = smoothstep(GF_NEAR, GF_NEAR + 8.0, dist) * (1.0 - smoothstep(GF_FAR * 0.6, GF_FAR, dist));
    if (height * range < 0.01) return 0.0;
    vec3 q = vec3(wp.x, wp.y * 2.0, wp.z) / GF_SCALE + vec3(Time.x * 0.03, 0.0, Time.x * 0.012);
    float n = 0.57 * gfNoise(q) + 0.29 * gfNoise(q * 2.03) + 0.14 * gfNoise(q * 4.01);
    float underground = smoothstep(50.0, 60.0, -WorldOrigin.y);   // kamera di gua: mati
    float low = 1.0 - smoothstep(0.05, 0.6, abs(DirectionalLightSourceWorldSpaceDirection.y));
    return GF_DENSITY * mix(GF_NOON, 1.0, low) * smoothstep(0.32, 0.72, n) * height * range * underground;
}

void main() {
    ivec3 id = ivec3(gl_GlobalInvocationID.xyz);
    if (any(greaterThanEqual(id, ivec3(VolumeDimensions.xyz)))) return;
    vec3 uvw = (vec3(id) + 0.5) / VolumeDimensions.xyz;
    vec3 rel = volumeToWorld(VolumeNearFar.xy, uvw, u_invViewProj, u_proj);
    float dist = length(rel);
    float lit = clamp(imageLoad(s_CascadedShadowBuffer, id).r, 0.0, 1.0);

    // jarak berkas: lebih panjang saat matahari rendah
    float rayDist = mix(72.0, 48.0, smoothstep(0.0, 0.3, abs(DirectionalLightSourceWorldSpaceDirection.y)));
    float dark = (1.0 - lit) * (1.0 - smoothstep(rayDist * 0.7, rayDist, dist));

    float fog = groundFog(rel, dist);
    imageStore(s_ScatteringBufferOut, id, vec4(dark, fog * lit, fog, fog));
}
