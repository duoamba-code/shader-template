# Fix 190 (belum dikompilasi, belum diuji di game)
Kilau matahari di air dipindah dari DeferredIndirectSpecular ke DeferredWater (ikut cara Mirai):
BRDF x shadow map x bayangan awan. Menggantikan trace layar fix 189, penghalang di luar layar sekarang ikut tertutup
(sejauh jangkauan shadow map). Pembatas skylight tetap.
