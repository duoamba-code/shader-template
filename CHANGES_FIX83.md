# Fix 83 — air dan underwater ditulis ulang (belum dikompilasi)

Isi: medium fog (lib/water.glsl), Snell (rumus Mirai), vol light + caustic (lib/water_light.glsl).
Dihapus: gelombang, pantulan / mirror / SSR air, glint, refraksi, look SEUS, penggelapan kedalaman,
water_medium / water_common / water_waves / water_caustics / water_surface_y.
WATER_SNELL_TOP_ONLY 1 = jendela Snell hanya di permukaan datar.
