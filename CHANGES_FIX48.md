# Fix 48: SSR in ScreenSpaceReflections, temporal anti ghosting, shading passes only read a sampler

Same structure as Mirai: the reflection is traced and resolved in the `ScreenSpaceReflections` material,
the passes that apply it just read `s_SSRTexture`.

## Files
- `include/screen_space_reflection.glsl`   rewritten (was: all passes output nothing)
- `include/lib/ssr_sample.glsl`            NEW: `sampleSSR()`, the only thing the shading passes call
- `include/lib/ssr.glsl`                   unchanged code (march + helpers), now used by the SSR material only
- `include/deferred_mixed_resolution.glsl` SurfaceRadiance: `traceSSR` + `s_DiffuseLighting` + `applyAerial` -> `sampleSSR`
- `include/deferred_water.glsl`            water above / below: `traceSSR` + `shadeHit` + `applyAerial` -> `sampleSSR` (`shadeHit` removed)
- `materials/ScreenSpaceReflections/material.json + buffers/`  NEW: declares the 7 vanilla buffers + `WaterDepth`
- `materials/DeferredMixedResolutionSurfaceRadiance`, `materials/DeferredWater`: buffer `SSRTexture` added (slot 11 / 9)

## Passes of ScreenSpaceReflections
1. `SSRRayMarch`: `traceSSR` (screen space march + binary refine, same tunables in lib/ssr.glsl) from the G-buffer surface,
   or from the real water surface where `WaterDepth` is valid (wave normal, facing the camera). Output: hit uv, distance, confidence.
2. `SSRFillGaps`: pass through (the march has no noise).
3. `SSRGetReflectedColor`: colour = previous frame (`RasterColor`) at the reprojected hit point, then the temporal resolve.

## Temporal anti ghosting (pass 3)
- History is reprojected like the prepass motion vectors (`u_prevViewProj`, `u_prevWorldPosOffset`). On smooth surfaces it follows
  the MIRROR image (virtual point behind the surface at surface distance + hit distance), not the surface (`SSR_TEMPORAL_MIRROR`).
- Colour history is clipped (not clamped) into the mean +- `SSR_TEMPORAL_GAMMA` sigma box of the 3x3 neighbourhood, in tonemapped space.
- History confidence is capped by the neighbourhood maximum and decays x`SSR_MISS_DECAY` on a pixel whose ray hit nothing.
- Blend weight of the new frame rises with screen motion, and to 1 where the history had to be clipped a lot
  (`SSR_CLIP_REJECT_START/END`): the image changed, the history is not trusted.
- Output is premultiplied (colour * confidence, confidence), so bilinear reads at the edge of a reflection do not darken it.

## Notes
- The reflected colour is the previous frame, so it already has fog / haze / water fog: the shading passes no longer call `applyAerial`.
- Not compiled here (no Lazurite / Albite in the sandbox). Test order: build, then water from above, then a polished block, then the camera under water.
- Underwater, `WaterDepth` not valid (`!wdOk`): no mirror trace any more (the old trace started at the terrain behind the surface).
- Tunables: `SSR_TEMPORAL*` at the top of `screen_space_reflection.glsl`. `SSR_TEMPORAL 0` = no accumulation, to check the raw result.

## Fix 48b
- Build error "vertex shader writes v_texcoord0 but the fragment shader doesn't declare it or unused" (SSRFillGaps): the pass read
  `gl_FragCoord` instead of `v_texcoord0`, so the varying was removed. It reads `v_texcoord0` now.
