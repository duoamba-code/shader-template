# Fix 270: RSM berwarna

- Writer: pass DepthOnly RenderChunkPrepass menulis warna (tekstur + tint) ke bit bawah depth (lib/rsm_code.glsl).
  Hanya proyeksi ortografis. Writer lain (entity, single block, texture shift) tidak diubah: warnanya netral.
- Reader: lib/rsm.glsl, dipanggil di DiscreteIndirectCombinedLightingPass sebelum SSAO.
- Pengatur: RSM_STRENGTH, RSM_SPACING, RSM_HALF (2 = lebih ringan), RSM_ENABLED.
- Diuji di Mesa: encode/decode D24 dan D32F tanpa salah; adegan tiruan (tembok merah) memantul merah dan halus.
  Belum diuji di game dan belum dikompilasi dengan Lazurite.
