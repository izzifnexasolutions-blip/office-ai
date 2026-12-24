// Ujian pc.js tanpa internet atau akaun: pejabat tiruan, claude tiruan dan repo git setempat. Jalan di Windows, Mac dan Linux.
const http = require('http'), fs = require('fs'), os = require('os'), path = require('path'), { spawn, spawnSync } = require('child_process');
const AKAR = path.join(__dirname, '..'), WIN = process.platform === 'win32';
// folder sengaja ada ruang, macam C:\Users\Nama Penuh
const D = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'pejabat ')), 'Nama Penuh'), bin = path.join(D, 'alat claude'); fs.mkdirSync(bin, { recursive: true });
let ok = 0, bad = 0; const S = (n, v, x = '') => { v ? ok++ : bad++; console.log(v ? 'ok   ' : 'GAGAL', n, v ? '' : x); }, tidur = ms => new Promise(r => setTimeout(r, ms));
const tunggu = async (f, had = 20e3) => { for (const h = Date.now() + had; Date.now() < h;) { if (f()) return true; await tidur(100); } return false; };

fs.writeFileSync(path.join(bin, 'claude.js'), `const fs=require('fs'),a=process.argv.slice(2);
if(a[0]=='--version'){console.log('9.9.9');process.exit()}
if(a[0]=='auth'){console.log(JSON.stringify({loggedIn:!fs.existsSync(${JSON.stringify(path.join(D, 'belum-login'))})}));process.exit(0)}
let s='';process.stdin.on('data',d=>s+=d).on('end',()=>{const ag=a[a.indexOf('--agent')+1],alat=a[a.indexOf('--tools')+1],o=x=>console.log(JSON.stringify(x));
if(!fs.existsSync('.claude/agents/'+ag+'.md')){console.error('agent tiada');process.exit(4)}
fs.appendFileSync(${JSON.stringify(path.join(D, 'panggilan.log'))},JSON.stringify({ag,alat,a,cwd:process.cwd(),s,f:fs.readFileSync('.claude/agents/'+ag+'.md','utf8'),c:fs.existsSync('CLAUDE.md')?fs.readFileSync('CLAUDE.md','utf8'):''})+'\\n');
o({type:'assistant',message:{content:[{type:'tool_use',name:'WebSearch'}]}});
if(s.includes('LAMA')){fs.writeFileSync(${JSON.stringify(path.join(D, 'pid'))},String(process.pid));setTimeout(()=>{},6e5);return}
if(s.includes('ROSAK')){console.error('meletup');process.exit(3)}
const h=ag=='pembahagi'?JSON.stringify([{company:s.match(/id ([0-9a-f-]{36}):/)[1],tugas:'Buat promosi'}]):s.includes('Jawab dengan JSON sahaja')?'[{"staf":"abu","tugas":"satu"}]':'Siap: é ✓ harga RM1,000 "petikan"';
o({type:'result',is_error:false,result:h})});`);
if (WIN) fs.writeFileSync(path.join(bin, 'claude.cmd'), '@echo off\r\nnode "%~dp0claude.js" %*\r\n');
else fs.writeFileSync(path.join(bin, 'claude'), `#!/bin/sh\nexec node "${path.join(bin, 'claude.js')}" "$@"\n`, { mode: 0o755 });

// repo company: nama fail panjang, ruang dan aksara bukan ASCII
const kerja = path.join(D, 'kerja'), panjang = path.join('Folder Panjang '.repeat(3).trim(), 'dalam lagi '.repeat(4).trim(), 'fail — nota.md'), g = (...a) => { const r = spawnSync('git', a, { cwd: kerja, encoding: 'utf8' }); if (r.status) throw Error('git ' + a.join(' ') + ' ' + r.stderr); };
fs.mkdirSync(path.join(kerja, path.dirname(panjang)), { recursive: true }); for (const [f, x] of [['README.md', 'versi satu'], ['harga.sql', 'insert 1'], ['kod.ts', 'x'], ['video.mp4', 'v'], [panjang, 'nota']]) fs.writeFileSync(path.join(kerja, f), x);
g('init', '-q', '-b', 'main'); g('config', 'user.email', 'u@u'); g('config', 'user.name', 'u'); g('config', 'core.longpaths', 'true'); g('add', '-A'); g('commit', '-qm', 'a');
fs.mkdirSync(path.join(D, 'git', 'uji'), { recursive: true }); g('clone', '-q', '--bare', '-c', 'core.longpaths=true', kerja, path.join(D, 'git', 'uji', 'bahan-uji')); g('--git-dir=' + path.join(D, 'git', 'uji', 'bahan-uji'), 'config', 'uploadpack.allowFilter', 'true');

const co = { id: 'abcdef12-0000-0000-0000-000000000000', nama: 'Kedai & Co: "Uji"', jenis: 'umum', profil: { jual: 'Kuih RM5', repo: 'uji/bahan-uji' }, saluran: [], staf: [{ id: 'suri', nama: 'Suri', jawatan: 'Ketua', jabatan: 'HQ', arahan: '', ketua: true }, { id: 'abu', nama: 'Abu', jawatan: 'Kerani', jabatan: 'HQ', arahan: '' }] };
let baris = [], henti = [], umum = null, hidup = true, siap = {}, agihan = null, buat = [], claude = null, no = 0, tokenDatang = '';
const TOKEN = 'a'.repeat(64), beri = (teks, x) => { const id = ++no; baris.push({ id, jenis: 'tugas', fasa: 'rancang', staf: 'abu', teks, nota: null, hasil: null, company: co, angka: [], kerja: [], lulus: [], anak: [], ilmu: [], ...x }); return id; };
const srv = http.createServer((q, r) => { let s = ''; q.setEncoding('utf8').on('data', d => s += d).on('end', () => {
  const f = q.url.split('/').pop(), b = s ? JSON.parse(s) : {}; if (q.url.startsWith('/functions/')) return akaunTiruan(q, r, b); const J = (k, o) => { r.writeHead(k, { 'content-type': 'application/json' }); r.end(JSON.stringify(o)); }; tokenDatang = b.p_token;
  if (!hidup || b.p_token !== TOKEN) return J(400, { message: 'SAMBUNGAN_TAK_SAH' });
  if (f === 'pc_mula') return J(200, { nama: 'PC uji' });
  if (f === 'pc_ambil') { claude = b.p_claude; const n = b.p_had > 0 ? baris.splice(0, b.p_had) : []; return J(200, { tugas: n, henti: henti.filter(x => b.p_berjalan.includes(x)), umum: !!umum, fail: failMasuk.length > 0 }); }
  if (f === 'pc_umum_ambil') { const u = umum; umum = null; return J(200, u); }
  if (f === 'pc_office') return J(200, [{ id: co.id, nama: co.nama, jenis: 'akaun' }, { id: 'ffffffff-0000-0000-0000-000000000000', nama: 'Lain', jenis: 'umum' }]);
  if (f === 'pc_angka') angka = b; if (f === 'pc_fail_ambil') return J(200, failMasuk[0] || null); if (f === 'pc_fail_siap') { failMasuk = failMasuk.filter(x => x.id !== b.p_id); failSiap[b.p_id] = b; }
  if (f === 'pc_umum_siap') agihan = b; if (f === 'pc_siap') siap[b.p_id] = b; if (f === 'pc_buat') buat.push(b.p_buat);
  J(200, null); }); });
// Sistem Akaun tiruan: bentuk jawapan sama seperti MCP sebenar, jumlah dalam sen
const SYA = '11111111-2222-3333-4444-555555555555', KUNCI = 'ak_mcp_' + 'b'.repeat(64); let kunciAkaun = KUNCI, panggilanAkaun = 0, angka = null, failMasuk = [], failSiap = {};
function akaunTiruan(q, r, b) {
  const J = (k, o) => { r.writeHead(k, { 'content-type': 'application/json' }); r.end(JSON.stringify(o)); }, isi = o => J(200, { jsonrpc: '2.0', id: b.id, result: { content: [{ type: 'text', text: JSON.stringify(o) }], isError: false } }); panggilanAkaun++;
  if (q.headers.authorization !== 'Bearer ' + kunciAkaun) return J(401, { error: 'Unauthorized' });
  const { name, arguments: a } = b.params;
  if (name === 'company_summary') return isi({ company: { id: SYA, name: 'Contoh | Sdn Bhd' }, counts: { ac_documents: 1, ac_invoices: 2, ac_journals: 9 } });
  if (name === 'list_invoices') return isi({ company: SYA, invoices: [{ number: 'INV-2', issue_at: new Date(Date.now() - 20 * 864e5).toISOString(), total: 123456, status: 'Draft' }], amount_unit: 'sen' });
  isi([['1000', 'Bank dan tunai', 'Asset', 500000, 123405, 376595], ['2110', 'KWSP belum bayar', 'Liability', 0, 10000, -35000], ['4000', 'Hasil jualan', 'Income', 0, 500000, -500000], ['5000', 'Belanja operasi', 'Expense', 158405, 0, 158405]].map(([code, name, kind, debit, credit, balance]) => ({ code, name, kind, debit, credit, balance })));
}
const hidupkah = pid => { try { process.kill(pid, 0); return true; } catch { return false; } };

srv.listen(0, '127.0.0.1', async () => {
  fs.writeFileSync(path.join(D, 'tetapan.json'), JSON.stringify({ url: 'http://127.0.0.1:' + srv.address().port, kunci: 'x' }));
  const kunciPath = Object.keys(process.env).find(k => k.toUpperCase() === 'PATH'), data = path.join(D, 'data');
  const env = { ...process.env, [kunciPath]: bin + path.delimiter + process.env[kunciPath], PEJABAT_DATA: data, PEJABAT_BISNES: path.join(D, 'bisnes'), PEJABAT_TETAPAN: path.join(D, 'tetapan.json'), PEJABAT_GIT: 'file://' + (WIN ? '/' : '') + path.join(D, 'git').replace(/\\/g, '/'), PEJABAT_SELANG: '200', PEJABAT_PORT: '4588', PEJABAT_UJI_AKAUN: '1', PEJABAT_SEGAR: '0' };
  const mula = (bat = 'Buka Pejabat.bat', pilihan = []) => { const p = WIN ? spawn('cmd', ['/d', '/s', '/c', '""' + path.join(AKAR, bat) + '""'], { env, windowsVerbatimArguments: true }) : spawn('node', [path.join(AKAR, 'pc.js'), ...pilihan], { env }); p.o = ''; for (const s of [p.stdout, p.stderr]) s.setEncoding('utf8').on('data', d => p.o += d); return p; };
  fs.writeFileSync(path.join(D, 'belum-login'), '');
  if (process.argv.includes('--claude-sebenar')) {
    env[kunciPath] = process.env[kunciPath]; const p = mula(); await tunggu(() => p.o.includes('Tampal kod')); p.stdin.write(TOKEN + '\r\n');
    S('Claude Code sebenar tanpa log masuk dikesan', await tunggu(() => p.o.includes('BELUM LOG MASUK'), 90e3), p.o); hidup = false; await tunggu(() => p.o.includes('sudah diputuskan')); p.stdin.end('\r\n');
    console.log(`${ok} lulus, ${bad} gagal`); process.exit(bad ? 1 : 0);
  }
  let p = mula(); const log = () => fs.existsSync(path.join(D, 'panggilan.log')) ? fs.readFileSync(path.join(D, 'panggilan.log'), 'utf8').trim().split('\n').map(JSON.parse) : [];
  try {
    S('minta kod sambungan', await tunggu(() => p.o.includes('Tampal kod')), p.o); if (bad) process.exit(1); p.stdin.write('  ' + TOKEN + ' \r\n');
    S('kod diterima dan disimpan', await tunggu(() => p.o.includes('PC uji disambung')) && JSON.parse(fs.readFileSync(path.join(data, 'sambungan.json'), 'utf8')).token === TOKEN, p.o);
    S('belum log masuk: diberitahu, tugas menunggu', await tunggu(() => claude === false) && p.o.includes('BELUM LOG MASUK'), p.o);
    fs.unlinkSync(path.join(D, 'belum-login')); S('lepas log masuk, terus sedia sendiri', await tunggu(() => claude === true), p.o);
    let a = beri('Tulis iklan "murah" & cepat %PATH% é'); S('tugas siap', await tunggu(() => siap[a]?.p_ok), JSON.stringify(siap[a]) + p.o); S('hasil tak rosak', siap[a]?.p_hasil === 'Siap: é ✓ harga RM1,000 "petikan"', siap[a]?.p_hasil);
    let k = log().at(-1) || {}; S('teks sampai penuh kepada Claude', k.s?.includes('Tulis iklan "murah" & cepat %PATH% é'), k.s); S('alat baca sahaja', k.alat === 'Read,Glob,Grep,WebSearch,WebFetch' && k.a.includes('--strict-mcp-config'), JSON.stringify(k.a)); S('langkah dihantar', buat.includes('cari di web'));
    const cd = fs.readdirSync(path.join(D, 'bisnes')).map(x => path.join(D, 'bisnes', x))[0], rd = path.join(cd, 'bahan', 'git-bahan-uji'), ada = f => fs.existsSync(path.join(rd, f));
    S('repo: dokumen, data dan kod disalin', ada('README.md') && ada('harga.sql') && ada('kod.ts') && ada(panjang)); S('repo: video tak dimuat turun', !ada('video.mp4') && fs.readFileSync(path.join(cd, 'bahan', 'git-bahan-uji-senarai-fail.txt'), 'utf8').includes('video.mp4')); S('profil sampai', k.c?.includes('Kuih RM5'));
    a = beri('Bos nak pakej', { staf: 'suri', jenis: 'arahan' }); S('ketua agih kerja', await tunggu(() => siap[a]) && siap[a].p_rancangan?.[0]?.staf === 'abu', JSON.stringify(siap[a]));
    a = beri('ROSAK'); S('kegagalan dilaporkan', await tunggu(() => siap[a]) && !siap[a].p_ok && /meletup/.test(siap[a].p_ralat), JSON.stringify(siap[a]));
    umum = { id: 5, teks: 'promosi', company: [{ id: co.id, nama: co.nama, jenis: 'umum', jual: null, jabatan: 'HQ' }] }; S('arahan umum diagih', await tunggu(() => agihan) && agihan.p_agihan?.[0]?.company === co.id, JSON.stringify(agihan));
    a = beri('LAMA'); S('kerja panjang bermula', await tunggu(() => fs.existsSync(path.join(D, 'pid')))); const pid = +fs.readFileSync(path.join(D, 'pid'), 'utf8'); henti = [a]; S('batal: Claude betul-betul berhenti', await tunggu(() => siap[a]) && await tunggu(() => !hidupkah(pid), 5000) && /Dibatalkan/.test(siap[a].p_ralat), JSON.stringify(siap[a]));
    // Sambung Akaun: alamat dan kunci ditampal, disemak, kemudian staf nampak rekod sebenar tanpa kunci
    const alamat = `http://127.0.0.1:${srv.address().port}/functions/v1/company-ops?hook=mcp&company=${SYA}`, sambungAk = async kunci => { const q = mula('Sambung Akaun.bat', ['--akaun']); for (const [t, j] of [...(fs.existsSync(path.join(data, 'akaun.json')) ? [['taip nombornya', '']] : []), ['Tampal alamat', alamat], ['Tampal kunci', kunci]]) { await tunggu(() => q.o.includes(t)); q.stdin.write(j + '\r\n'); } await tunggu(() => /Siap\.|Tak berjaya/.test(q.o)); q.stdin.end('\r\n'); return q.o; };
    let o = await sambungAk('ak_mcp_' + 'c'.repeat(64)); S('Akaun: kunci salah ditolak', /Tak berjaya: Kunci Akaun tak diterima/.test(o) && !fs.existsSync(path.join(data, 'akaun.json')), o);
    o = await sambungAk(KUNCI); S('Akaun: disambung', /Siap\. Contoh Sdn Bhd disambung/.test(o), o); S('Akaun: angka dihantar ke pejabat', angka?.p_company === co.id && angka.p_angka.some(x => x.nama === 'Baki bank' && x.nilai === 3765.95) && angka.p_angka.some(x => x.nama === 'Untung bulan ini' && x.nilai === 3415.95), JSON.stringify(angka));
    a = beri('Baki bank berapa'); await tunggu(() => siap[a]); k = log().at(-1); const rs = path.join(cd, 'bahan', 'akaun-sebenar', SYA.slice(0, 8), 'ringkasan.md'), rt = fs.readFileSync(rs, 'utf8');
    S('Akaun: staf nampak rekod', k.c.includes('bahan/akaun-sebenar/11111111/ringkasan.md') && rt.includes('RM3,765.95') && rt.includes('INV-2'), rt); S('Akaun: semakan automatik', /KWSP: RM250\.00/.test(rt) && /1 invois masih draf/.test(rt), rt);
    const semuaFail = d => fs.readdirSync(d, { withFileTypes: true }).flatMap(x => x.isDirectory() ? x.name === '.git' ? [] : semuaFail(path.join(d, x.name)) : [path.join(d, x.name)]); S('Akaun: kunci tak sampai kepada staf', !semuaFail(cd).some(x => fs.readFileSync(x, 'utf8').includes('ak_mcp_')) && !fs.readFileSync(path.join(D, 'panggilan.log'), 'utf8').includes('ak_mcp_'));
    kunciAkaun = 'x'; a = beri('Lagi sekali'); S('Akaun: kunci dibatalkan, kerja tetap jalan dengan amaran', await tunggu(() => siap[a]?.p_ok) && log().at(-1).c.includes('AMARAN: kemas kini terakhir gagal') && p.o.includes('Kunci Akaun tak diterima'), p.o);
    // Fail dari telefon: mesti ada sebelum kerja bermula
    const comp = { id: co.id, nama: co.nama }, XL = fs.readFileSync(path.join(__dirname, 'contoh.xlsx')).toString('base64');
    failMasuk = [{ id: 7, laluan: 'bahan/masuk/2026-12-24/7-resit.txt', isi: Buffer.from('RM12 é').toString('base64'), company: comp }, { id: 8, laluan: 'bahan/masuk/2026-12-24/8-penyata.xlsx.csv', isi: XL, company: comp }, { id: 9, laluan: 'bahan/masuk/2026-12-24/9-rosak.xlsx.csv', isi: 'YWJj', company: comp }, { id: 10, laluan: '../../jahat.txt', isi: 'YWJj', company: comp }];
    a = beri('Baca resit'); await tunggu(() => siap[a]); const ms = f => fs.readFileSync(path.join(cd, 'bahan', 'masuk', '2026-12-24', f), 'utf8');
    S('fail sampai sebelum kerja', ms('7-resit.txt') === 'RM12 é' && log().at(-1).c.includes('bahan/masuk/2026-12-24/7-resit.txt') && failSiap[7].p_ralat === null); S('Excel jadi CSV', ms('8-penyata.xlsx.csv') === fs.readFileSync(path.join(__dirname, 'contoh.csv'), 'utf8').replace(/\r/g, ''), ms('8-penyata.xlsx.csv'));
    S('Excel rosak dilaporkan', /tak dapat dibaca/.test(failSiap[9]?.p_ralat), JSON.stringify(failSiap[9])); S('laluan jahat ditolak', /tak sah/.test(failSiap[10]?.p_ralat) && !fs.existsSync(path.join(D, 'jahat.txt')) && !fs.existsSync(path.join(D, 'bisnes', 'jahat.txt')));
    const p2 = mula(); S('tetingkap kedua ditolak', await tunggu(() => p2.o.includes('sudah dibuka')), p2.o); p2.stdin.end('\r\n');
    hidup = false; S('PC diputuskan: berhenti dan kod dipadam', await tunggu(() => p.o.includes('sudah diputuskan')) && await tunggu(() => !JSON.parse(fs.readFileSync(path.join(data, 'sambungan.json'), 'utf8')).token), p.o); p.stdin.end('\r\n');
  } catch (e) { S('terhenti', false, e.stack + p.o); }
  console.log(`${ok} lulus, ${bad} gagal`); process.exit(bad ? 1 : 0);
});
