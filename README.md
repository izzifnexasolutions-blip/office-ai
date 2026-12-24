# Pejabat AI

Satu company, satu office. Setiap office ada department, staf AI, kerja, angka dan report sendiri, dan maklumatnya tak bercampur. Buka dari telefon atau PC di <https://office-ai-livid.vercel.app>.

Staf ialah agent Claude Code yang guna langganan Claude kau di PC kau sendiri, jadi tak perlu API key. PC mesti hidup supaya staf boleh bekerja.

## Sambung PC (sekali sahaja)

1. Pasang [Node.js](https://nodejs.org) versi 18 ke atas dan [Git](https://git-scm.com).
2. Pasang [Claude Code](https://code.claude.com/docs), buka terminal, taip `claude` dan log masuk.
3. Muat turun pejabat ini:

```
git clone https://github.com/izzifnexasolutions-blip/office-ai
```

4. Di laman pejabat, buka HQ, tab "PC dan akaun", tekan "Sambung PC baru" dan salin kod.
5. Klik dua kali `Buka Pejabat.bat` (atau `node pc.js` di Mac dan Linux), tampal kod, tekan Enter. Biar tetingkap itu terbuka.

Untuk ambil versi terbaru, klik dua kali `Kemas Kini.bat`.

## Guna

1. **Tambah company.** Pilih jenisnya. Office baru terbuka dengan department yang sesuai.
2. **Masuk office.** Report terus keluar. Report baru ditulis sekali sehari bila kau masuk, atau bila kau tekan "Report baru".
3. **Minta apa sahaja.** Tulis di kotak bawah. Ketua office pilih staf, gabungkan hasil mereka dan hantar kepada kau.
4. **Luluskan.** Lulus, minta baiki atau buang.
5. **Isi angka dan maklumat company** dalam tab Urus. Report hanya guna angka yang kau masukkan sendiri.
6. **Sambung repo GitHub (pilihan).** Isi `nama-akaun/nama-repo` dalam tab Urus. PC salin fail teks repo itu ke `bahan/` dan staf baca dari situ. Video, gambar dan audio tidak dimuat turun. Repo private perlu Git di PC itu sudah log masuk GitHub.

## Fail di PC

```
bisnes/nama-company-1a2b3c4d/
  bahan/   letak senarai stok, data jualan, transkrip di sini
  hasil/   kerja yang sudah diluluskan
```

Folder `bisnes/` dan `data/` tidak dimasukkan ke GitHub. `data/sambungan.json` ada kunci PC kau, jangan kongsi. Dalam fail yang sama kau boleh letak `"had_serentak": 3` untuk ubah berapa staf boleh kerja serentak (asal 2, paling banyak 4).

## Apa staf boleh dan tak boleh buat

Boleh baca fail dalam folder company itu dan cari di web. Tak boleh ubah fail, jalankan arahan, hantar mesej atau pos ke media sosial.
