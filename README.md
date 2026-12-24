# Pejabat AI

Pejabat maya di komputer kau sendiri. Staf di dalamnya ialah agent Claude Code yang guna langganan Claude kau, jadi tak perlu API key.

## Pasang (sekali sahaja)

1. Pasang [Node.js](https://nodejs.org) versi 18 ke atas dan [Git](https://git-scm.com).
2. Pasang [Claude Code](https://code.claude.com/docs), buka terminal, taip `claude` dan log masuk.
3. Muat turun pejabat ini:

```
git clone https://github.com/izzifnexasolutions-blip/office-ai
```

Klik dua kali `Buka Pejabat.bat` untuk buka (atau `node server.js --buka` di Mac dan Linux). Untuk ambil versi terbaru, klik dua kali `Kemas Kini.bat`.

## Guna

1. **Tambah bisnes.** Tab Bisnes, tekan Tambah bisnes, isi apa yang dijual, pelanggan, nada bahasa dan larangan. Ulang untuk setiap bisnes.
2. **Beri tugas.** Klik staf, pilih bisnes, tulis tugasan. Pilih "Semua bisnes" untuk hantar tugasan sama kepada setiap bisnes secara berasingan.
3. **Luluskan.** Hasil siap masuk ke tab Kelulusan. Lulus, minta baiki atau buang.
4. **Tapis.** Menu di atas tunjuk satu bisnes atau semua sekali.

## Di mana data disimpan

Setiap bisnes ada folder sendiri dalam komputer kau:

```
bisnes/kek-rumah/
  profil.json   maklumat bisnes
  CLAUDE.md     dijana daripada profil, dibaca oleh staf
  bahan/        letak transkrip, data jualan, senarai harga di sini
  hasil/        kerja yang sudah diluluskan
```

Staf yang bekerja untuk satu bisnes tak boleh baca folder bisnes lain. Folder `bisnes/` dan `data/` tidak dimasukkan ke GitHub. Buat salinan sendiri kalau tukar komputer.

## Ubah staf

- Nama pejabat, staf, jawatan, warna dan arahan: `staf.json`, kemudian buka semula pejabat. Ada 15 meja.
- `had_serentak`: berapa staf boleh kerja serentak. Lagi tinggi, lagi cepat had langganan Claude habis.
- `gaya`: `tudung`, `songkok`, `topi`, `ikat`, `panjang`, `pendek` atau `keriting`.

## Apa staf boleh dan tak boleh buat

Boleh baca fail dalam folder ini dan cari di web. Tak boleh ubah fail, jalankan arahan, hantar mesej atau pos ke media sosial. Pejabat hanya boleh dibuka dari komputer kau sendiri.

Kalau kau buka Claude Code dalam folder ini dan suruh dia guna staf (contoh: "suruh mira tulis skrip"), staf itu akan nampak bekerja dalam pejabat juga.
