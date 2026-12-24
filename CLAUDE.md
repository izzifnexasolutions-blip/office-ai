# Pejabat AI

- Repo ini public. Jangan commit apa-apa daripada `bisnes/`, `data/`, `bahan/` atau `hasil/`.
- `public/` ialah laman di Vercel: `index.html` seluruh paparan, `templat.js` department dan staf ikut jenis company, `tetapan.json` alamat Supabase dan kunci awam (memang boleh public).
- `pc.js` berjalan di PC bos: ambil kerja dari Supabase, jalankan `claude`, hantar balik hasil. Tiada pakej tambahan.
- `supabase/migrations/` ialah pangkalan data. Setiap jadual dikunci dengan RLS ikut pemilik; PC hanya boleh guna fungsi `pc_*` dengan token sendiri.
