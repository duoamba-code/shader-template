# Fix 236 (belum dikompilasi, belum diuji di game)
- POM dihapus (kode, setelan, varying).
- Auto exposure: AE_STRENGTH 0.80 -> 0.90, meter tengah layar (AE_CENTER_WEIGHT 0.40) digabung dengan rata-rata engine.
- SSR: isian lubang 4 arah + campuran warna halus; history hanya pada lubang / tepinya (SSR_STABLE_KEEP 0.85).
- GI: SSPT_GI_SATURATION 0.65, SSPT_GI_RECEIVER_TINT 0.65, STRENGTH 2.2, SKY_BOUNCE_TINT lebih netral.
