# Vibrant Visuals Shader Template

A stripped-down starting point for Minecraft: Bedrock material shaders (RenderDragon / Vibrant Visuals).
It keeps the full pass structure and the engine plumbing (G-buffer packing, shadow cascade sampling,
PBR texture decoding, light packing) and replaces every visual effect with the simplest vanilla-like result.

Derived from [Mirai](https://github.com/bambosan/mirai) by bambosan (MIT, see `LICENSE`), used as a
template with the author's permission after removing the author's own features.

## What the template renders

- Lambert sun/moon light with the game's shadow map
- Sky ambient + block light + vanilla AO, emissive
- Standard distance fog from the game's fog parameters, flat fog-colored sky
- Textured sun, moon and stars; vanilla weather
- Gamma encode only (no tonemapper, no exposure adaptation)

## What was removed

Atmospheric scattering, cumulus/cirrus/end clouds, cloud shadows, air/morning/rain fog, volumetric light
(froxel passes are empty compute), caustics, water waves, rain ripples, rain wetness, GGX specular, IBL,
screen space reflections (all passes output nothing), bloom blend, AgX tonemapper, Purkinje, auto exposure,
water extinction, and the custom biome/fog/lighting/atmosphere/water pack data and textures.

## Where to start

- `src/include/lib/lighting.glsl`   sun/moon + sky ambient colors (placeholder)
- `src/include/lib/fog.glsl`        fog
- `src/include/lib/ambient.glsl`, `lib/direct_light.glsl`, `lib/forward_shading.glsl`  shading
- `src/include/deferred_mixed_resolution.glsl`  deferred lighting + sky
- `src/include/deferred_water.glsl`, `water_prepass.glsl`  water
- `src/include/color_post_processing.glsl`  output

## Build

```bash
python build.py android    # or windows, ios
```

Use another Lazurite release with `LAZURITE_SPEC="lazurite==X.Y.Z" python build.py android`.
`src/vanilla/*.material.json` are exported vanilla materials; if your Lazurite expects a newer
material format, re-export them with that Lazurite version.

This template was edited without access to the compiler, so the first build may need small fixes.
