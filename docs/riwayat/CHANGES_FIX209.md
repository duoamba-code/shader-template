# fix 209 (uji framedrop)
- POM dan awan dimatikan (lib/common.glsl). Lens flare dihapus, bloom tetap.
- Vol light hanya dari froxel. Dari atas air: froxel udara di permukaan. Menyelam: kanal g froxel (WATER_SHAFT_STRENGTH).
- Deteksi dimensi aktif: pack/atmospherics + atmosphere_identifier; kabut / langit Nether dan End terpisah.
