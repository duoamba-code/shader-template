# POM v2 + SSR v2

Files changed: lib/materials.glsl, renderchunk_prepass.glsl, lib/ssr.glsl,
deferred_water.glsl, deferred_mixed_resolution.glsl (only the traceSSR call).

## POM
- Tile frame from geometry (vertex passes chunk-local block position): no atlas-grid guessing,
  no blue edge lines, tileable by construction (fract wrap inside the block's own tile).
- Linear search + binary refine (exact hit, no layer banding, noise off by default).
- Grazing angles: shift is scaled down, not clamped (no smearing).
- Depth of the hit -> AO (vanillaAO) + light albedo darkening.
- RGB-normal-only textures: wide low-pass + soft saturation, shallow depth (no needles).
- Debug: POM_DEBUG_TILE 1 shows fract(block position); the gradient must restart at each block edge.

## SSR
- Screen-space march (even pixel stride, perspective-correct depth) instead of growing world steps.
- Point-sampled depth, bias against self intersection, thickness scaled by distance,
  silhouette rejection, back-face rejection with the G-buffer normal.

## v5
- POM only on the opaque prepass (no plants/leaves/crossed quads -> no tile lines); frame sanity checks.
- Hi-res POM: layers follow the shift in texels, height lookups are mip-blurred on 64x+ textures,
  wider kernel for normal-derived height, depth 0.10, max shift 0.30.
- Sky: SKY_SATURATION (common.glsl) replaces the +15% saturation boost; weaker warm sun tint.
- Godrays: colour blended towards the chroma of the local sky (GODRAY_SKY_TINT).

## v6
- POM skipped on partial faces (stairs, slab sides, walls, bars): vertex flag from in-plane fractional positions.
- NaN/Inf guards: prepass (normal, albedo, MER, AO), GGX half vector, final colour of surface + water passes.
- SSR on surfaces reflects a normal blended towards the flat face (SSR_NORMAL_SMOOTH) -> no sparkles on hi-res metals.
- Godrays: slight blue bias (GODRAY_BLUE), GODRAY_SKY_AMOUNT 0.9 so shafts continue into the sky.
