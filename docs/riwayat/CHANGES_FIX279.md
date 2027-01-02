# Fix 279 (belum di-compile dengan albite, belum diuji di game)
- Corong Mie di bawah horizon: jalur dan fase kini memakai arah yang sama (sky_view.glsl). Menggantikan SKY_MIE_SQUASH (fix 278).
- JANGAN memakai gPhaseRd = arah asli bersama jalur horizon: itu sumber corongnya.
