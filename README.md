# Pejabat AI

Satu company, satu office. Setiap office ada department, staf AI, kerja, angka dan report sendiri, dan maklumatnya tak bercampur. Buka dari telefon atau PC di <https://office-ai-livid.vercel.app>.

Staf ialah agent Claude Code yang guna langganan Claude kau di PC kau sendiri, jadi tak perlu API key. PC mesti hidup supaya staf boleh bekerja.

## Masuk

Pejabat dibuka dengan satu passkey, tanpa emel atau kata laluan. Pejabat jana passkey itu sekali semasa pendaftaran. Setiap peranti kekal masuk sehingga kau tekan Log keluar. Kalau passkey hilang, buat yang baru di HQ, tab "PC dan akaun", dari peranti yang masih masuk.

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
5. **Isi angka dan maklumat company** dalam tab Urus. Report hanya guna angka yang kau masukkan sendiri atau yang masuk dari sistem Akaun.
6. **Sambung repo GitHub (pilihan).** Isi `nama-akaun/nama-repo` dalam tab Urus. PC salin dokumen, data dan kod repo itu ke `bahan/` dan staf baca dari situ. Video, gambar dan audio tidak dimuat turun. Repo private perlu Git di PC itu sudah log masuk GitHub.

7. **Hantar fail.** Tekan "Fail" di kotak bawah untuk hantar gambar resit, PDF, Excel (.xlsx), CSV atau TXT dari telefon, sampai 6 MB sefail. PC simpan fail itu dalam `bisnes/<company>/bahan/masuk/`, kemudian isinya dipadam dari pejabat.

## Kerja rutin

Dalam office, buka Staf, "Kerja rutin". Pilih kerja, siapa buat, dan setiap hari, minggu atau bulan. Staf mula sendiri selepas 7 pagi waktu Malaysia dan hasilnya masuk ke Lulus. Office Akaun ada 7 cadangan siap, contohnya semakan mingguan, senarai caruman sebelum 15hb dan senarai semak tutup bulan. Tiada rutin yang hidup sebelum kau pilih. Kalau PC tak hidup, rutin yang terlepas dibuat sekali sahaja bila PC hidup semula. Setiap rutin guna had langganan Claude kau.

## Rekod sebenar dari sistem Akaun

1. Dalam sistem Akaun, pilih syarikat, buka menu Sambungan, dan di "MCP baca sahaja" salin alamat serta jana kunci.
2. Di PC, klik dua kali `Sambung Akaun.bat` (atau `node pc.js --akaun`) dan tampal kedua-duanya. Ulang untuk setiap syarikat.

Sebelum setiap kerja, PC ambil rekod terkini dan simpan salinan dalam `bisnes/<company>/bahan/akaun-sebenar/`: hasil, belanja, untung dan baki setiap akaun untuk 7 bulan, serta 20 invois terkini. Program juga semak sendiri perkara seperti caruman yang lepas tarikh, invois yang lama jadi draf dan belanja yang melonjak. Angka penting masuk ke Report setiap jam selagi PC hidup.

Sambungan ini hanya membaca. Ia tak beri nama pelanggan, slip gaji atau maklumat pekerja, dan staf tak boleh posting atau membayar. Kunci disimpan di PC sahaja, dalam `data/akaun.json`, dan tak diberi kepada staf AI. Untuk putuskan, buka `Sambung Akaun.bat` sekali lagi dan batalkan kunci itu dalam Akaun.

## Arahan umum

Di HQ, tab Arahan, tulis satu arahan sekali sahaja. Sistem pilih office yang sesuai, ketua office itu gerakkan pekerjanya, dan hasil masuk ke tab Lulus. Kau juga boleh pilih office sendiri. Pembahagi hanya nampak nama, jenis, barang jualan dan department setiap office. Maklumat satu company tidak dihantar kepada company lain.

## Upgrade: pekerja makin pandai

Setiap pekerja ada senarai ilmu sendiri yang dibaca sebelum setiap kerja. Ilmu datang dari tiga tempat:

- **Teguran kau.** Bila kau tekan "Minta baiki", pekerja tulis apa yang patut diingat. Ia disimpan hanya selepas kau luluskan hasil yang dibaiki.
- **Latihan.** Pekerja semak rekod kerjanya, cari cara lebih baik di web, dan cadangkan paling banyak 3 perkara. Kau terima atau tolak satu-satu.
- **Kau ajar sendiri.** Tulis dalam tab Upgrade, untuk seorang pekerja atau semua.

Bila PC tak ada kerja, seorang pekerja dalam setiap office berlatih sekali sehari, kalau dia ada kerja baru sejak latihan lepas. Ini guna had langganan Claude kau, dan boleh dimatikan dalam tab Upgrade. Tahap pekerja dikira daripada ilmu yang aktif dan kerja yang kau luluskan. Model Claude itu sendiri tidak berubah; yang bertambah ialah ilmu dan contoh kerja yang dia ikut. Ilmu satu office tidak digunakan oleh office lain.

## Pos ke TikTok, Instagram, Facebook dan Threads

Pos dihantar melalui [Buffer](https://buffer.com). Staf sediakan video, kapsyen dan masa sebagai draf. Tiada apa yang naik sebelum kau tekan "Luluskan dan pos".

1. Buka akaun Buffer dan sambung akaun sosial kau di sana.
2. Cipta API key di <https://publish.buffer.com/settings/api> dengan semua kebenaran untuk account, posts dan assets.
3. Di PC, klik dua kali `Sambung Buffer.bat` (atau `node pc.js --buffer`) dan tampal kunci itu. Kunci disimpan di PC sahaja, dalam `data/buffer.json`.
4. Di HQ, tab "PC dan akaun", pilih office untuk setiap akaun. Satu akaun untuk satu office sahaja.
5. Dalam office, buka tab Pos, atau minta ketua: "jadualkan video terbaru ke TikTok malam ini".

PC mesti hidup semasa video dimuat naik ke Buffer. Selepas pos masuk jadual Buffer, PC boleh ditutup. Video dalam repo GitHub diambil bila perlu sahaja dan salinannya dipadam selepas dihantar; untuk repo yang guna Git LFS, Git LFS mesti ada di PC. Kalau sambungan putus tepat semasa pos dihantar, pejabat berhenti dan minta kau semak akaun itu dulu, supaya pos tak naik dua kali.

## Fail di PC

```
bisnes/nama-company-1a2b3c4d/
  bahan/   letak senarai stok, data jualan, transkrip di sini
  hasil/   kerja yang sudah diluluskan
```

Folder `bisnes/` dan `data/` tidak dimasukkan ke GitHub. `data/sambungan.json` ada kunci PC kau dan `data/buffer.json` ada kunci Buffer kau, jangan kongsi. Dalam fail yang sama kau boleh letak `"had_serentak": 3` untuk ubah berapa staf boleh kerja serentak (asal 2, paling banyak 4).

## Apa staf boleh dan tak boleh buat

Boleh baca fail dalam folder company itu dan cari di web. Tak boleh ubah fail, jalankan arahan, hantar mesej atau pos sendiri. Untuk media sosial, staf hanya boleh sediakan draf.
