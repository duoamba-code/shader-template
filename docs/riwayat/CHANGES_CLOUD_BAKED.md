# Baked cumulus clouds

`lib/clouds.glsl` now reads the finished cloud field from the caustics texture instead of computing it per sample.

## What is baked
`tools/bake_clouds.py` evaluates the same maths as the old `clBody()` (warp, coverage, profile, Worley body)
once, offline, and writes two layers of `pack/textures/rand.png`:

| layer | content | note |
|---|---|---|
| 4 | density, 16 bit (R = high byte, G = low byte) | 16 slices of 128 px, 4 per row |
| 6 | sun light, 16 bit (same packing) | transmittance towards a fixed sun direction |

Layers 0, 1, 2, 3, 5, 7 are untouched (4 and 6 held caustic patterns that no shader reads).

## Why it no longer posterizes
* 16 bit per value (65 536 levels instead of 256).
* The filtering is done in the shader from exact texels (`texelFetch`): bilinear in XZ with wrap, linear in height
  between slices. It does not depend on how the engine binds the texture, and the two bytes are never interpolated
  separately. Do not read these layers with hardware filtering.
* Decoding rounds to the nearest byte, so a low precision fetch cannot shift the value.

## Run time
* density: 8 texel reads per sample (was ~5 Worley lookups = 40 reads plus the warp)
* light: 8 texel reads (was a 3 step march with ~3 Worley lookups each)
* `CLOUD_BK_EROSION 1` keeps the animated edge erosion (2 Worley lookups, only where there is cloud)

## Limits (by design of a bake)
* The shape is frozen at `CLOUD_BK_TIME`. Wind drift and the edge erosion still move; the slow shape morph does not.
* The baked light is for one sun direction (`CLOUD_BK_SUN_EL / AZ`). `CLOUD_BK_LIGHT 0` marches the light through
  the baked density instead (3 steps x 8 reads), which follows the real sun.
* Rain coverage (`gWet`) no longer widens the clouds, only the light shafts see it.
* The slice size is 128 px for 16384 cloud units (= 64 blocks per texel), so the base shape is soft.

## Re-baking
```
python tools/bake_clouds.py                      # uses the numbers in clouds.glsl
python tools/bake_clouds.py --sun-el 40 --sun-az 120 --time 300 --check
```
Run it again after changing CLOUD_THICK, CLOUD_COVERAGE, CLOUD_SOFT, CLOUD_WARP, CL_S, CLOUD_EVO*, CLOUD_DENSITY or
CLOUD_EXT. `CLOUD_BAKED 0` brings the old per sample path back (needs no baked layers).
