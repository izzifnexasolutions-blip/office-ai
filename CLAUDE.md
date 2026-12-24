# Pejabat AI

- Repo ini public. Jangan commit apa-apa daripada `bisnes/`, `data/`, `bahan/` atau `hasil/`.
- `public/` ialah laman di Vercel: `index.html` seluruh paparan, `templat.js` department dan staf ikut jenis company, `tetapan.json` alamat Supabase dan kunci awam (memang boleh public).
- `pc.js` berjalan di PC bos: ambil kerja dari Supabase, jalankan `claude`, hantar balik hasil. Tiada pakej tambahan.
- `supabase/migrations/` ialah pangkalan data. Setiap jadual dikunci dengan RLS ikut pemilik; PC hanya boleh guna fungsi `pc_*` dengan token sendiri.
- `pos.js` menghantar pos yang bos sudah luluskan ke Buffer. Kunci Buffer kekal di PC bos. Kalau tak pasti Buffer sudah terima, tandakan `tak-pasti` dan jangan cuba semula sendiri.
- `akaun.js` membaca sistem Akaun melalui MCP baca sahaja. Kunci kekal di `data/akaun.json` di PC bos: jangan tulis ke pangkalan data, log, prompt atau folder office. Jangan letak alamat projek Akaun dalam repo ini. Semakan angka dikira dalam kod, bukan oleh AI; jumlah dari MCP dalam sen.
- `masuk.js` menyimpan fail yang bos hantar dari telefon. Isi fail dalam jadual `fail` mesti dikosongkan sebaik sahaja PC mengambilnya.
- `rutin` hanya hidup bila bos pilih. Rutin yang terlepas dijalankan sekali sahaja, bukan sekali bagi setiap hari yang terlepas.
- Ilmu pekerja (`ilmu`) hanya aktif dengan keputusan bos: lulus hasil yang dibaiki, terima cadangan latihan, atau bos ajar sendiri. Jangan campur ilmu atau data antara company, termasuk dalam pembahagi arahan umum.
- `node uji/pc.js` menguji `pc.js` dengan pejabat dan Claude tiruan. GitHub menjalankannya di Windows dan Linux setiap kali push (`.github/workflows/uji.yml`).
