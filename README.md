# Pejabat AI

Pejabat maya di komputer kau sendiri. Staf di dalamnya ialah agent Claude Code yang guna langganan Claude kau, jadi tak perlu API key.

## Pasang (sekali sahaja)

1. Pasang Node.js versi 18 ke atas: https://nodejs.org
2. Pasang Claude Code: https://code.claude.com/docs
3. Buka terminal, taip `claude`, kemudian log masuk dengan akaun Claude kau.
4. Isi `CLAUDE.md` dengan maklumat bisnes kau. Semua staf baca fail ini.

## Guna

Klik dua kali `Buka Pejabat.bat` (Windows), atau taip `node server.js --buka`.

- Klik staf, tulis tugasan, tekan **Hantar tugas**. Dia pergi ke meja dan mula kerja.
- Bila siap, dia tunggu di bilik mesyuarat. Buka **Kelulusan** untuk lulus, minta baiki atau buang.
- Hasil yang lulus disimpan dalam folder `hasil/`.
- Letak bahan rujukan (transkrip, data jualan, nota) dalam folder `bahan/`.

## Ubah

- Nama pejabat, staf, jawatan, warna dan arahan: `staf.json`, kemudian buka semula pejabat. Ada 15 meja.
- `had_serentak`: berapa staf boleh kerja serentak. Lagi tinggi, lagi cepat had Claude Pro habis.
- `gaya`: `tudung`, `songkok`, `topi`, `ikat`, `panjang`, `pendek` atau `keriting`.

## Apa staf boleh dan tak boleh buat

Boleh baca fail dalam folder ini dan cari di web. Tak boleh ubah fail, jalankan arahan, hantar mesej atau pos ke media sosial. Pejabat hanya boleh dibuka dari komputer kau sendiri.

Kalau kau buka Claude Code dalam folder ini dan suruh dia guna staf (contoh: "suruh mira tulis skrip"), staf itu akan nampak bekerja dalam pejabat juga.
