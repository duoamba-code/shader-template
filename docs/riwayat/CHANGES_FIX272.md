# Fix 272: pola belah ketupat di lantai datar (RSM)

Normal pemantul dihitung dengan menganggap sumbu shadow map sejajar sumbu kisi (T, B), padahal tidak,
sehingga lantai menyinari dirinya sendiri mengikuti kisi sampel. Sekarang memakai sumbu dari matriks cascade,
dan posisi pemantul diambil di pusat footprint gather.
