# Rancangan: RSM berwarna

Status: jalur A sudah diimplementasikan di fix270 (5 bit warna, 2 bit cek, 2 bit pengaman). Lihat riwayat/CHANGES_FIX270.md.

## Masalah
Shadow map hanya menyimpan kedalaman (`s_ShadowCascades`). Target warna baru tidak bisa dibuat dari shader,
jadi warna harus diselipkan ke kedalaman atau diambil dari sumber lain.

## Sudah terbukti (dari shaderd_fix38_warna)
- `gl_FragDepth` di DepthOnlyOpaque / AlphaTest membawa kode n / 16777215 (shadow map 24 bit atau float).
- MatTexture, PBRData, tint `a_color0` dan lightmap bisa dipakai di pass itu.
- Vertex shader bisa mengenali dan menyebar geometri ke cascade tertentu.

## Tahap 0: satu tes saja
Data voxel di fix38 memakai kode kecil (dekat depth 0). Warna RSM diselipkan di depth mana pun, jadi uji
bolak-balik di depth sekitar 0.5 dan 0.9: tulis kode 0..63, baca lagi, tandai merah kalau beda.
Lulus dengan 16777216.0 = float; lulus dengan 16777215.0 = D24. Kalau meleset 1, pakai 5 bit dan
simpan kode di bit 1..5 (bit 0 sebagai pengaman).

## Jalur A (utama): warna diselipkan di bit bawah kedalaman
Satu texel menyimpan satu kanal 6 bit. Kanal ditentukan posisi texel:

    ch = (x + 2*y) % 3          // setiap blok 2x2 (= satu textureGather) memuat R, G, dan B
    q  = floor(z * 262144.0) / 262144.0          // 2^18
    gl_FragDepth = q + round(col[ch] * 63.0) / 16777216.0   // 2^24

Decode: `code = int(round(d * 16777216.0)) & 63` (D24: kali 16777215.0).
Galat kedalaman <= 2^-18, kira-kira 1 mm untuk rentang ratusan blok, jauh di bawah bias bayangan.

- Warna: tekstur * tint biome (`a_color0`), disimpan dalam gamma (sqrt).
- Normal pemantul: dihitung dari kedalaman texel tetangga, tidak perlu disimpan.
- Hanya untuk proyeksi ortografis (`abs(u_proj[3][3] - 1.0) < 0.001`), supaya depth pass kamera tidak ikut berubah.
- Semua writer shadow harus ikut (terrain, billboard, texture shift, actor, single block). Yang tidak ikut
  menghasilkan warna acak.
- Pembacaan butuh `precision highp sampler2DArray`.
- Biaya: menulis gl_FragDepth mematikan early-Z di pass shadow.

## Opsi: cascade khusus RSM (cara fix38)
Satu cascade dipakai hanya untuk RSM: 12 bit atas = kedalaman, 12 bit bawah = RGB444. Uji depth tetap
memilih permukaan terdekat. Warna penuh per texel dan bayangan asli tidak disentuh, tetapi butuh
shadow config dengan cascade tambahan dan biaya gambar ekstra. Jangan berbagi layer dengan data lain.

## Jalur B (cadangan, tanpa mengubah writer): warna dari G-buffer
Titik sampel RSM (posisi dari shadow depth + CascadesShadowInvProj) diproyeksikan ke layar. Kalau depth cocok,
pakai albedo G-buffer; kalau tidak, pakai warna netral tanah.
- Kelebihan: jalan di semua format, tanpa biaya di pass shadow.
- Kekurangan: warna bergantung layar, jadi bisa berubah saat kamera menoleh.

## Pengumpulan cahaya (dipakai A dan B)
Di pass SurfaceRadiance (resolusi rendah), cascade dekat, 16 tap spiral tetap, radius ~8 blok:

    flux  = sunColor * albedo_p * luasTexel          // luas pada bidang tegak lurus matahari
    E    += flux * max(dot(n_p, -L), 0) * max(dot(n_x, L), 0) / (PI * max(r2, 1.0))
            // L = arah satuan dari penerima x ke pemantul p

Bobot tiap tap dikalikan luas cakram / jumlah tap. Tanpa temporal (tidak ghosting), hanya blur bilateral.
RSM tidak menguji oklusi: gerbang dengan skylight lightmap supaya tidak bocor ke gua / dalam ruangan.

## Urutan kerja
Tes bolak-balik -> RSM netral (tanpa warna) sampai stabil -> warna (A atau B) -> actor dan writer lain.
