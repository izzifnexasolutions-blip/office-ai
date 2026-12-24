// Rekod sebenar daripada sistem Akaun melalui MCP baca sahaja. Kunci kekal di PC ini: staf hanya dapat salinan dalam bahan/akaun-sebenar/.
const fs = require('fs'), path = require('path');
const ALAMAT = /https:\/\/[^\s"'<>]+[?&]hook=mcp&company=([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})/i;
const SEGAR = +(process.env.PEJABAT_SEGAR || 10 * 60e3), BULAN = ['Jan', 'Feb', 'Mac', 'Apr', 'Mei', 'Jun', 'Jul', 'Ogos', 'Sep', 'Okt', 'Nov', 'Dis'];
class KunciTolak extends Error {}

function bacaAlamat(teks) {
  const m = String(teks).replace(/&amp;/g, '&').match(process.env.PEJABAT_UJI_AKAUN ? new RegExp(ALAMAT.source.replace('https', 'https?'), 'i') : ALAMAT);
  return m ? { url: m[0].slice(0, 500), syarikat: m[1].toLowerCase() } : null;
}
async function panggil(s, name, args = {}) {
  let r; try { r = await fetch(s.url, { method: 'POST', redirect: 'error', headers: { authorization: 'Bearer ' + s.kunci, 'content-type': 'application/json', accept: 'application/json' }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name, arguments: args } }), signal: AbortSignal.timeout(20e3) }); }
  catch (e) { throw Error('Sistem Akaun tak dapat dihubungi (' + (e.cause?.code || e.message) + ').'); }
  if (r.status === 401 || r.status === 403) throw new KunciTolak('Kunci Akaun tak diterima. Mungkin sudah dibatalkan atau dijana semula. Sambung semula dengan Sambung Akaun.');
  let j; try { j = await r.json(); } catch { throw Error(`Sistem Akaun menjawab dengan ralat ${r.status}.`); }
  if (j.error || j.result?.isError) throw Error('Sistem Akaun: ' + String(j.error?.message || j.result?.content?.[0]?.text || 'ralat').slice(0, 200));
  if (!r.ok) throw Error(`Sistem Akaun menjawab dengan ralat ${r.status}.`);
  try { return JSON.parse(j.result.content[0].text); } catch { throw Error('Jawapan sistem Akaun tak dapat dibaca.'); }
}

const sen = v => { const n = Number(v); if (!Number.isSafeInteger(n)) throw Error('Sistem Akaun beri angka yang tak sah.'); return n; };
const rm = s => (s < 0 ? '-' : '') + 'RM' + (Math.abs(s) / 100).toLocaleString('en-MY', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
const sel = s => String(s ?? '').replace(/[|\s`<>]+/g, ' ').trim().slice(0, 80);
const csv = v => { let s = String(v ?? ''); if (/^[=+\-@]/.test(s) && !/^-?\d+(\.\d+)?$/.test(s)) s = "'" + s; return /[",\r\n]/.test(s) ? '"' + s.replace(/"/g, '""') + '"' : s; };
const kl = (d = new Date()) => d.toLocaleDateString('en-CA', { timeZone: 'Asia/Kuala_Lumpur' });
const bulanSebelum = (b, n) => { const [y, m] = b.split('-').map(Number), d = new Date(Date.UTC(y, m - 1 - n, 1)); return d.toISOString().slice(0, 7); };
const akhirBulan = b => { const [y, m] = b.split('-').map(Number); return new Date(Date.UTC(y, m, 0)).toISOString().slice(0, 10); };
const namaBulan = b => BULAN[+b.slice(5) - 1] + ' ' + b.slice(0, 4);

const jumlah = (l, jenis) => l.filter(a => a.kind === jenis).reduce((n, a) => n + (jenis === 'Income' ? a.credit - a.debit : a.debit - a.credit), 0);
const cari = (l, kod) => l.find(a => a.code === kod);
const CARUMAN = { 2110: 'KWSP', 2120: 'PERKESO', 2130: 'EIS', 2140: 'PCB dan CP38' };

// Ambil semua rekod yang MCP beri: ringkasan, 7 bulan lejar, setahun setakat ini dan invois terkini.
async function ambil(s, hari = kl()) {
  const kini = hari.slice(0, 7), bulan = [6, 5, 4, 3, 2, 1, 0].map(n => bulanSebelum(kini, n));
  const ringkas = await panggil(s, 'company_summary');
  const lejar = async (from, to) => { const l = await panggil(s, 'financial_report', { from, to }); if (!Array.isArray(l)) throw Error('Laporan Akaun tak dapat dibaca.'); return l.map(a => ({ code: String(a.code), name: sel(a.name), kind: String(a.kind), debit: sen(a.debit), credit: sen(a.credit), balance: sen(a.balance) })); };
  const lap = []; for (let i = 0; i < bulan.length; i += 3) lap.push(...await Promise.all(bulan.slice(i, i + 3).map(b => lejar(b + '-01', b === kini ? hari : akhirBulan(b)))));
  const [tahun, inv] = await Promise.all([lejar(hari.slice(0, 4) + '-01-01', hari), panggil(s, 'list_invoices')]);
  return { nama: sel(ringkas.company?.name) || 'Syarikat', bil: ringkas.counts || {}, hari, bulan: bulan.map((b, i) => ({ b, l: lap[i] })), tahun,
    invois: (inv.invoices || []).map(v => ({ no: sel(v.number), tarikh: kl(new Date(v.issue_at)), jumlah: sen(v.total), status: v.status === 'Posted' ? 'Diposting' : 'Draf' })) };
}

// Semakan yang dikira oleh program, bukan oleh AI, supaya angkanya tepat.
function semakan(r) {
  const a = [], kini = r.bulan.at(-1), lepas = r.bulan.at(-2), hb = +r.hari.slice(8), umur = t => Math.round((Date.parse(r.hari) - Date.parse(t)) / 864e5);
  const beza = kini.l.reduce((n, x) => n + x.balance, 0); if (beza) a.push(`Lejar tak seimbang: beza ${rm(beza)} antara debit dan kredit.`);
  const bank = cari(kini.l, '1000'); if (bank && bank.balance < 0) a.push(`Baki "${bank.name}" negatif: ${rm(bank.balance)}. Mungkin ada terimaan yang belum direkod.`);
  const hutang = cari(kini.l, '1100'); if (hutang && hutang.balance < 0) a.push(`Baki "${hutang.name}" negatif: ${rm(hutang.balance)}. Mungkin ada bayaran pelanggan tanpa invois.`);
  for (const [k, n] of Object.entries(CARUMAN)) { const x = cari(kini.l, k); if (!x) continue;
    const lama = -x.balance - x.credit; // baki kredit yang bukan datang dari payroll bulan ini
    if (lama > 0) a.push(hb > 15 ? `${n}: ${rm(lama)} daripada bulan sebelum ini masih belum dibayar dalam lejar, sedangkan tarikh akhir 15hb sudah lepas. Semak sama ada bayaran sudah dibuat tetapi belum direkod.` : `${n}: ${rm(lama)} daripada bulan sebelum ini perlu dibayar selewatnya 15hb ${namaBulan(kini.b)}.`);
    if (x.balance > 0) a.push(`${n}: lejar tunjuk terlebih bayar ${rm(x.balance)}.`); }
  const gaji = cari(kini.l, '2100'); if (gaji && -gaji.balance - gaji.credit > 0) a.push(`Gaji bulan sebelum ini ${rm(-gaji.balance - gaji.credit)} masih belum dibayar dalam lejar.`);
  const draf = r.invois.filter(v => v.status === 'Draf' && umur(v.tarikh) > 7); if (draf.length) a.push(`${draf.length} invois masih draf lebih 7 hari, jumlah ${rm(draf.reduce((n, v) => n + v.jumlah, 0))}: ${draf.map(v => v.no).join(', ')}.`);
  if (lepas.l.every(x => !x.debit && !x.credit) && r.bulan.some(b => b.b < lepas.b && b.l.some(x => x.debit || x.credit))) a.push(`Tiada apa-apa posting untuk ${namaBulan(lepas.b)}, sedangkan bulan sebelumnya ada.`);
  const untung = jumlah(kini.l, 'Income') || jumlah(lepas.l, 'Income'); if (untung && jumlah(lepas.l, 'Income') && !jumlah(lepas.l, 'Expense')) a.push(`${namaBulan(lepas.b)} ada hasil tetapi tiada belanja direkod.`);
  for (const x of lepas.l.filter(x => x.kind === 'Expense')) { const dulu = r.bulan.slice(0, -2).map(b => cari(b.l, x.code)).map(y => y ? y.debit - y.credit : 0).filter(n => n > 0), p = dulu.reduce((n, v) => n + v, 0) / dulu.length, v = x.debit - x.credit;
    if (dulu.length >= 2 && v > p * 1.5 && v - p > 50000) a.push(`"${x.name}" ${namaBulan(lepas.b)} ialah ${rm(v)}, lebih tinggi daripada purata ${rm(Math.round(p))}.`); }
  return a;
}
function angka(r) {
  const l = r.bulan.at(-1).l, b = k => cari(l, k)?.balance ?? null, h = jumlah(l, 'Income'), e = jumlah(l, 'Expense'), g = cari(l, '5100');
  return [['Baki bank', b('1000')], ['Hasil bulan ini', h], ['Belanja bulan ini', e], ['Untung bulan ini', h - e], ['Invois belum dibayar', b('1100')], ['Gaji bulan ini', g ? g.debit - g.credit : null]].filter(x => x[1] !== null).map(([nama, n]) => ({ nama, nilai: n / 100, unit: 'RM' }));
}
function tulis(r, d) {
  const ada = r.bulan.filter((b, i) => i === r.bulan.length - 1 || b.l.some(x => x.debit || x.credit)), kini = r.bulan.at(-1), S = semakan(r), masa = new Date().toLocaleString('sv-SE', { timeZone: 'Asia/Kuala_Lumpur' }).slice(0, 16);
  fs.mkdirSync(d, { recursive: true });
  fs.writeFileSync(path.join(d, 'ringkasan.md'), `# Rekod sebenar: ${r.nama}

Diambil dari sistem Akaun pada ${masa} waktu Malaysia. Hanya jurnal yang sudah diposting dikira.

## Perkara yang program jumpa
${S.map(x => '- ' + x).join('\n') || '- Tiada masalah dijumpai dalam semakan automatik.'}

## Ikut bulan
| Bulan | Hasil | Belanja | Untung | Baki bank hujung tempoh |
|---|---:|---:|---:|---:|
${ada.map(b => { const h = jumlah(b.l, 'Income'), e = jumlah(b.l, 'Expense'); return `| ${namaBulan(b.b)}${b === kini ? ' (setakat ' + +r.hari.slice(8) + 'hb)' : ''} | ${rm(h)} | ${rm(e)} | ${rm(h - e)} | ${rm(cari(b.l, '1000')?.balance || 0)} |`; }).join('\n')}

Januari hingga kini: hasil ${rm(jumlah(r.tahun, 'Income'))}, belanja ${rm(jumlah(r.tahun, 'Expense'))}, untung ${rm(jumlah(r.tahun, 'Income') - jumlah(r.tahun, 'Expense'))}.

## Baki setiap akaun setakat ${r.hari}
| Kod | Akaun | Jenis | Debit bulan ini | Kredit bulan ini | Baki |
|---|---|---|---:|---:|---:|
${kini.l.map(a => `| ${sel(a.code)} | ${a.name} | ${sel(a.kind)} | ${rm(a.debit)} | ${rm(a.credit)} | ${a.balance ? rm(Math.abs(a.balance)) + (a.balance > 0 ? ' debit' : ' kredit') : 'RM0.00'} |`).join('\n')}

## Invois terkini (paling banyak 20)
| Nombor | Tarikh | Jumlah | Status |
|---|---|---:|---|
${r.invois.map(v => `| ${v.no} | ${v.tarikh} | ${rm(v.jumlah)} | ${v.status} |`).join('\n') || '| Tiada | | | |'}

Jumlah rekod dalam sistem: ${sel(r.bil.ac_invoices ?? '?')} invois, ${sel(r.bil.ac_journals ?? '?')} jurnal, ${sel(r.bil.ac_documents ?? '?')} dokumen.

## Apa yang tiada di sini
Nama pelanggan, status bayaran setiap invois, butiran setiap jurnal, slip gaji dan maklumat pekerja tidak diberi oleh sambungan ini. Untuk perkara itu, minta bos buka sistem Akaun atau hantar failnya.
`);
  const semua = [['bulan', 'kod', 'akaun', 'jenis', 'debit_rm', 'kredit_rm', 'baki_debit_tolak_kredit_rm'], ...ada.flatMap(b => b.l.map(a => [b.b, a.code, a.name, a.kind, (a.debit / 100).toFixed(2), (a.credit / 100).toFixed(2), (a.balance / 100).toFixed(2)]))];
  fs.writeFileSync(path.join(d, 'lejar-bulanan.csv'), semua.map(x => x.map(csv).join(',')).join('\n') + '\n');
}

// ---------- Simpanan di PC ----------
const failKunci = DATA => path.join(DATA, 'akaun.json');
const baca = DATA => { try { return JSON.parse(fs.readFileSync(failKunci(DATA), 'utf8')); } catch (e) { if (e.code === 'ENOENT') return []; throw Error('data/akaun.json rosak. Buang fail itu dan sambung semula dengan Sambung Akaun.'); } };
const simpan = (DATA, l) => { fs.mkdirSync(DATA, { recursive: true }); fs.writeFileSync(failKunci(DATA), JSON.stringify(l, null, 2), { mode: 0o600 }); };
const terakhir = new Map(), sedang = new Map();
// Segarkan salinan untuk satu office. Pulangkan keadaan setiap syarikat; kegagalan tak menghentikan kerja staf.
async function segarkan({ DATA, company, d, rpc, paksa = false, log = () => {} }) {
  const l = baca(DATA).filter(s => s.office === company.id), hasil = [];
  for (const s of l) {
    const sub = s.syarikat.slice(0, 8), ke = path.join(d, 'bahan', 'akaun-sebenar', sub), kunci = company.id + s.syarikat + s.kunci.slice(-8), lama = terakhir.get(kunci);
    if (!paksa && lama && Date.now() - lama.cuba < (lama.ralat ? 60e3 : SEGAR)) { hasil.push(lama); continue; }
    if (!sedang.has(kunci)) sedang.set(kunci, (async () => {
      const k = { nama: s.nama, sub, cuba: Date.now(), masa: lama?.masa || (fs.existsSync(path.join(ke, 'ringkasan.md')) ? fs.statSync(path.join(ke, 'ringkasan.md')).mtimeMs : null), ralat: null };
      try {
        const r = await ambil(s); tulis(r, ke); k.nama = r.nama; k.masa = Date.now();
        await rpc('pc_angka', { p_company: company.id, p_angka: angka(r).map(a => ({ ...a, nama: l.length > 1 ? `${r.nama.slice(0, 30)}: ${a.nama}` : a.nama })) }).catch(e => log(`Angka Akaun tak dapat dihantar ke pejabat: ${e.message}`));
      } catch (e) { k.ralat = e.message; if (lama?.ralat !== e.message) log(`Akaun (${s.nama}): ${e.message}`); }
      terakhir.set(kunci, k); return k;
    })().finally(() => sedang.delete(kunci)));
    hasil.push(await sedang.get(kunci));
  }
  return hasil;
}
const bilaMasa = m => new Date(m).toLocaleString('sv-SE', { timeZone: 'Asia/Kuala_Lumpur' }).slice(0, 16);
const nota = l => l.length ? `
## Rekod sebenar dari sistem Akaun
${l.map(k => k.masa ? `- **${k.nama}**: \`bahan/akaun-sebenar/${k.sub}/ringkasan.md\`, dan butiran setiap bulan dalam \`lejar-bulanan.csv\` di folder sama. Diambil ${bilaMasa(k.masa)}.${k.ralat ? ` AMARAN: kemas kini terakhir gagal (${k.ralat}). Beritahu bos salinan ini lama.` : ''}` : `- **${k.nama}**: belum dapat dibaca (${k.ralat}). Beritahu bos, dan jangan reka angka.`).join('\n')}
Baca ringkasan.md dahulu untuk apa-apa soalan tentang duit, invois, gaji atau caruman. Petik angka tepat seperti dalam fail, dan sebut tarikh ia diambil. "Perkara yang program jumpa" dikira oleh program, jadi terangkan maksudnya kepada bos dan cadangkan langkah.${l.length > 1 ? ' Setiap syarikat berasingan: jangan jumlahkan atau campurkan rekodnya kecuali bos minta.' : ''}
Bandingkan bulan dengan jadual dalam ringkasan.md. Angka "bulan ini" dalam CLAUDE.md bermula semula setiap awal bulan, jadi ia bukan penurunan.
Kau hanya boleh baca. Posting, bayaran dan invois tetap dibuat oleh bos dalam sistem Akaun.
` : '';

// ---------- Persediaan: Sambung Akaun ----------
async function pasangAkaun({ DATA, rpc, folder, tanya }) {
  let l = baca(DATA); console.log('\nSambung Akaun\n');
  if (l.length) {
    console.log('Sudah disambung:'); l.forEach((s, i) => console.log(`${i + 1}. ${s.nama}`));
    const p = await tanya('\nTekan Enter untuk tambah atau tukar kunci. Untuk putuskan, taip nombornya: ');
    if (p) { const s = l[+p - 1]; if (!s) throw Error('Nombor itu tiada dalam senarai.'); simpan(DATA, l.filter(x => x !== s)); console.log(`\n${s.nama} diputuskan dari PC ini. Batalkan juga kuncinya dalam Akaun, menu Sambungan.`); return; }
  }
  const semua = await rpc('pc_office', {}), sesuai = semua.filter(c => c.jenis === 'akaun'), pilih = sesuai.length ? sesuai : semua;
  if (!pilih.length) throw Error('Belum ada office. Buka satu dulu di laman pejabat.');
  console.log('1. Dalam sistem Akaun, pilih syarikat dan buka menu Sambungan.\n2. Di "MCP baca sahaja", salin alamat dan jana kunci MCP.\n\nKunci ini hanya boleh membaca. Ia disimpan di PC ini sahaja (data/akaun.json). Jangan hantar dalam chat.\n');
  const a = bacaAlamat(await tanya('Tampal alamat MCP, tekan Enter: ')); if (!a) throw Error('Alamat itu tak betul. Ia bermula dengan https:// dan ada hook=mcp&company= di hujung.');
  const kunci = (await tanya('Tampal kunci MCP, tekan Enter: ')).match(/ak_mcp_[0-9a-f]{64}/)?.[0]; if (!kunci) throw Error('Kunci itu tak lengkap. Ia bermula dengan ak_mcp_.');
  const s = { ...a, kunci }; console.log('\nMenyemak...'); s.nama = sel((await panggil(s, 'company_summary')).company?.name) || 'Syarikat';
  let c = pilih[0]; if (pilih.length > 1) { console.log(`\n${s.nama} untuk office mana?`); pilih.forEach((x, i) => console.log(`${i + 1}. ${x.nama}`)); c = pilih[+await tanya('Taip nombor: ') - 1]; if (!c) throw Error('Nombor itu tiada dalam senarai.'); }
  s.office = c.id; l = [...l.filter(x => x.syarikat !== s.syarikat), s]; simpan(DATA, l);
  const k = (await segarkan({ DATA, company: c, d: folder(c), rpc, paksa: true, log: console.error })).find(x => x.sub === s.syarikat.slice(0, 8));
  if (k.ralat) throw Error(k.ralat + ' Kunci sudah disimpan dan PC akan cuba lagi.');
  console.log(`\nSiap. ${s.nama} disambung ke office ${c.nama}.\nStaf akan baca rekod terkini sebelum setiap kerja. Biar Buka Pejabat hidup.`);
}
module.exports = { segarkan, nota, pasangAkaun, bacaAkaun: baca, _uji: { ambil, semakan, angka, tulis, bacaAlamat } };
