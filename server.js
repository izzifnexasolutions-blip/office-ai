// Pejabat AI: pelayan tempatan tanpa sebarang pakej tambahan. Perlu Node 18+ dan Claude Code.
const http = require('http'), fs = require('fs'), path = require('path');
const { spawn, spawnSync } = require('child_process');

const AKAR = __dirname, PORT = +(process.env.PEJABAT_PORT || 4517), WIN = process.platform === 'win32';
const CLAUDE = process.env.CLAUDE_BIN || 'claude';
const FAIL_DATA = path.join(AKAR, 'data', 'pejabat.json');
const ALAT = 'Read,Glob,Grep,WebSearch,WebFetch'; // baca sahaja: staf tak boleh ubah fail, jalankan arahan atau hantar apa-apa
const HAD_MASA = 15 * 60e3;

const cfg = JSON.parse(fs.readFileSync(path.join(AKAR, 'staf.json'), 'utf8'));
const ids = new Set();
for (const s of cfg.staf) {
  if (!/^[a-z0-9-]{1,40}$/.test(s.id) || ids.has(s.id)) throw Error(`staf.json: id "${s.id}" mesti unik, huruf kecil, nombor atau sengkang sahaja`);
  ids.add(s.id);
}
if (cfg.model && !/^[\w.\-[\]]+$/.test(cfg.model)) throw Error('staf.json: nama model tak sah');

// staf.json ialah sumber utama. Fail agent Claude Code dijana daripadanya.
function tulisAgen(akar) {
  const dir = path.join(akar, '.claude', 'agents');
  fs.mkdirSync(dir, { recursive: true });
  for (const s of cfg.staf) fs.writeFileSync(path.join(dir, s.id + '.md'),
`---
name: ${s.id}
description: ${JSON.stringify(`${s.nama}, ${s.jawatan} (${s.jabatan}). Guna untuk kerja ${s.jawatan.toLowerCase()}.`)}
tools: ${ALAT.split(',').join(', ')}
---
<!-- Dijana daripada staf.json. Ubah di sana, bukan di sini. -->
Nama kau ${s.nama}, ${s.jawatan} di jabatan ${s.jabatan}. ${s.arahan}

Baca CLAUDE.md untuk konteks bisnes. Jawapan akhir kau terus masuk ke barisan kelulusan bos, jadi beri hasil siap dalam Markdown ringkas tanpa mukadimah.
`);
}
tulisAgen(AKAR);

// Setiap bisnes ada folder sendiri: bisnes/<id>/. Staf bekerja DI DALAM folder itu, jadi maklumat tak bercampur.
const DIR_BISNES = path.join(AKAR, 'bisnes'), bisnes = new Map();
const MEDAN = { jual: 'Apa yang dijual dan harga', pelanggan: 'Siapa pelanggan', nada: 'Nada bahasa', pautan: 'Pautan penting', larangan: 'Jangan sekali-kali buat atau janji' };
const dirBisnes = id => path.join(DIR_BISNES, id);
function pasangBisnes(p) {
  const d = dirBisnes(p.id);
  for (const f of ['bahan', 'hasil']) fs.mkdirSync(path.join(d, f), { recursive: true });
  fs.writeFileSync(path.join(d, 'CLAUDE.md'), `<!-- Dijana oleh Pejabat AI daripada profil.json. Ubah dalam pejabat, tab Bisnes. -->
# Bisnes: ${p.nama}

${Object.entries(MEDAN).map(([k, l]) => `## ${l}\n${p[k] || 'Belum diisi. Jangan teka; tandakan apa yang bos perlu isi.'}`).join('\n\n')}

# Peraturan pejabat

- Kau hanya bekerja untuk ${p.nama}. Jangan sebut atau campur maklumat bisnes lain.
- Semua hasil adalah draf untuk bos luluskan. Jangan dakwa apa-apa sudah dihantar, dipos atau dibayar.
- Jangan reka angka, testimoni, harga atau sumber. Kalau tak tahu, cakap tak tahu.
- Bahan rujukan ada dalam \`bahan/\`. Hasil yang sudah diluluskan ada dalam \`hasil/\`.
- Jawapan akhir mesti terus hasil kerja, bukan cerita tentang proses.
`);
  tulisAgen(d);
}
fs.mkdirSync(DIR_BISNES, { recursive: true });
for (const d of fs.readdirSync(DIR_BISNES, { withFileTypes: true })) {
  if (!d.isDirectory() || !/^[a-z0-9-]+$/.test(d.name)) continue;
  try { const p = { ...JSON.parse(fs.readFileSync(path.join(DIR_BISNES, d.name, 'profil.json'), 'utf8')), id: d.name }; pasangBisnes(p); bisnes.set(p.id, p); }
  catch (e) { console.error(`bisnes/${d.name} dilangkau: ${e.message}`); }
}

let data = { tugas: [], log: [], no: 0 };
try { data = JSON.parse(fs.readFileSync(FAIL_DATA, 'utf8')); } catch (e) { if (e.code !== 'ENOENT') { console.error('data/pejabat.json rosak. Betulkan atau alihkan fail itu dulu.', e.message); process.exit(1); } }
for (const t of data.tugas) if (t.status === 'kerja') { t.status = 'gagal'; t.ralat = 'Pejabat ditutup semasa kerja ini berjalan.'; }

const proses = new Map(), pendengar = new Set(), langsung = {};
const adaClaude = spawnSync(CLAUDE, ['--version'], { shell: WIN, encoding: 'utf8' }).status === 0;

const keadaan = () => ({ nama: cfg.nama, claude: adaClaude, staf: cfg.staf.map(({ arahan, ...s }) => s), bisnes: [...bisnes.values()], tugas: data.tugas.slice(-150).map(({ sesi, ...t }) => t), log: data.log.slice(-80), langsung });
function simpan() {
  fs.mkdirSync(path.dirname(FAIL_DATA), { recursive: true });
  fs.writeFileSync(FAIL_DATA + '.tmp', JSON.stringify(data, null, 1)); fs.renameSync(FAIL_DATA + '.tmp', FAIL_DATA);
}
function siar() { const m = `data: ${JSON.stringify(keadaan())}\n\n`; for (const r of pendengar) r.write(m); }
function catat(staf, teks, bisnes) { data.log.push({ masa: Date.now(), staf, teks, bisnes }); data.log = data.log.slice(-300); }
function kemas() { simpan(); siar(); }

const NAMA_ALAT = { Read: 'baca fail', Glob: 'cari fail', Grep: 'cari dalam fail', WebSearch: 'cari di web', WebFetch: 'baca laman web' };

function giliran() {
  while (proses.size < (cfg.had_serentak || 2)) {
    const sibuk = new Set([...proses.keys()].map(id => data.tugas.find(t => t.id === id)?.staf));
    const t = data.tugas.find(t => t.status === 'beratur' && !sibuk.has(t.staf));
    if (!t) return;
    jalan(t);
  }
}
function jalan(t) {
  t.status = 'kerja'; t.mula = Date.now(); t.buat = 'baru mula'; delete t.ralat;
  catat(t.staf, `mula kerja: ${t.teks}`, t.bisnes);
  const args = ['-p', '--agent', t.staf, '--output-format', 'stream-json', '--verbose', '--strict-mcp-config', '--tools', ALAT, '--allowedTools', 'WebSearch,WebFetch'];
  if (cfg.model) args.push('--model', cfg.model);
  if (t.sesi && /^[\w-]+$/.test(t.sesi)) args.push('--resume', t.sesi);
  // Teks tugasan masuk melalui stdin, tak pernah melalui baris arahan.
  const p = spawn(CLAUDE, args, { cwd: t.bisnes ? dirBisnes(t.bisnes) : AKAR, shell: WIN, detached: !WIN, env: { ...process.env, PEJABAT_AI: '1' } });
  proses.set(t.id, p);
  let baki = '', ralat = '', hasil = null, tamat = false;
  const had = setTimeout(() => { ralat = 'Melebihi had 15 minit.'; bunuh(p); }, HAD_MASA);
  p.stdin.on('error', () => {});
  p.stdin.end(t.nota ? `Bos minta dibaiki: ${t.nota}\n\nBeri semula hasil penuh yang sudah dibaiki.` : t.teks);
  p.stdout.setEncoding('utf8').on('data', d => {
    baki += d; const baris = baki.split('\n'); baki = baris.pop();
    for (const b of baris) {
      let e; try { e = JSON.parse(b); } catch { continue; }
      if (e.session_id) t.sesi = e.session_id;
      if (e.type === 'assistant') for (const c of e.message?.content || []) if (c.type === 'tool_use') { t.buat = NAMA_ALAT[c.name] || c.name; siar(); }
      if (e.type === 'result') hasil = e;
    }
  });
  p.stderr.setEncoding('utf8').on('data', d => ralat = (ralat + d).slice(-1500));
  const selesai = kod => {
    if (tamat) return; tamat = true; clearTimeout(had); proses.delete(t.id); delete t.buat; t.siap = Date.now();
    if (t.status === 'batal') {}
    else if (hasil && !hasil.is_error && hasil.result) { t.status = 'semak'; t.hasil = hasil.result; delete t.nota; catat(t.staf, `siap, tunggu bos: ${t.teks}`, t.bisnes); }
    else { t.status = 'gagal'; t.ralat = (hasil?.result || ralat || `Claude berhenti dengan kod ${kod}.`).trim(); catat(t.staf, `gagal: ${t.teks}`, t.bisnes); }
    kemas(); giliran();
  };
  p.on('error', e => { ralat = e.code === 'ENOENT' ? 'Claude Code tak dijumpai. Pasang dulu, kemudian log masuk dengan arahan: claude' : e.message; selesai(-1); });
  p.on('close', selesai);
  kemas();
}
function bunuh(p) { try { WIN ? spawn('taskkill', ['/pid', String(p.pid), '/T', '/F']) : process.kill(-p.pid, 'SIGTERM'); } catch {} }

function simpanHasil(t) {
  const d = new Date(), z = n => String(n).padStart(2, '0');
  const nama = `${d.getFullYear()}-${z(d.getMonth() + 1)}-${z(d.getDate())}-${t.staf}-${t.id}.md`;
  const dir = path.join(t.bisnes ? dirBisnes(t.bisnes) : AKAR, 'hasil');
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(path.join(dir, nama), `# ${t.teks}\n\n${t.hasil}\n`);
  return path.relative(AKAR, path.join(dir, nama)).replaceAll('\\', '/');
}

const API = {
  bisnes(b) {
    const nama = String(b.nama || '').replace(/\s+/g, ' ').trim().slice(0, 80);
    if (!nama) throw Error('Tulis nama bisnes dulu.');
    let id = b.id;
    if (id ? !bisnes.has(id) : false) throw Error('Bisnes ini tak dijumpai.');
    if (!id) {
      const asas = nama.normalize('NFKD').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 40) || 'bisnes';
      id = /^(con|prn|aux|nul|com\d|lpt\d)$/.test(asas) ? asas + '-1' : asas; // nama terlarang di Windows
      for (let i = 2; bisnes.has(id) || fs.existsSync(dirBisnes(id)); i++) id = `${asas}-${i}`;
    }
    const p = { ...bisnes.get(id), id, nama, warna: /^#[0-9a-f]{6}$/i.test(b.warna) ? b.warna : '#c92f28' };
    for (const k in MEDAN) p[k] = String(b[k] || '').trim().slice(0, 4000);
    pasangBisnes(p); fs.writeFileSync(path.join(dirBisnes(id), 'profil.json'), JSON.stringify(p, null, 2)); bisnes.set(id, p); siar();
    return { id };
  },
  arkib(b) {
    const p = bisnes.get(b.id); if (!p) throw Error('Bisnes ini tak dijumpai.');
    if (b.arkib && data.tugas.some(t => t.bisnes === p.id && ['kerja', 'beratur'].includes(t.status))) throw Error('Staf masih buat kerja untuk bisnes ini. Tunggu siap atau batalkan dulu.');
    p.arkib = !!b.arkib; fs.writeFileSync(path.join(dirBisnes(p.id), 'profil.json'), JSON.stringify(p, null, 2)); siar();
  },
  folder(b) {
    if (!bisnes.has(b.id)) throw Error('Bisnes ini tak dijumpai.');
    spawn(WIN ? 'explorer' : process.platform === 'darwin' ? 'open' : 'xdg-open', [dirBisnes(b.id)], { stdio: 'ignore' }).on('error', () => {});
  },
  tugas(b) {
    const teks = String(b.teks || '').trim().slice(0, 8000);
    if (!ids.has(b.staf) || !teks) throw Error('Pilih staf dan tulis tugasan dulu.');
    if (!bisnes.has(b.bisnes) || bisnes.get(b.bisnes).arkib) throw Error('Pilih bisnes untuk tugasan ini.');
    data.tugas.push({ id: ++data.no, staf: b.staf, bisnes: b.bisnes, teks, status: 'beratur', masa: Date.now() });
    data.tugas = data.tugas.slice(-500); kemas(); giliran();
  },
  semak(b) {
    const t = data.tugas.find(t => t.id === b.id);
    if (!t || !['semak', 'gagal'].includes(t.status)) throw Error('Kerja ini bukan lagi dalam semakan.');
    if (b.keputusan === 'lulus' && t.status === 'semak') { t.fail = simpanHasil(t); t.status = 'lulus'; catat(t.staf, `diluluskan bos: ${t.teks}`, t.bisnes); }
    else if (b.keputusan === 'baiki') { t.nota = String(b.nota || '').trim().slice(0, 4000); if (!t.nota && t.status === 'semak') throw Error('Tulis apa yang perlu dibaiki.'); t.status = 'beratur'; catat(t.staf, t.nota ? `diminta baiki: ${t.nota}` : `cuba semula: ${t.teks}`, t.bisnes); }
    else if (b.keputusan === 'buang') { t.status = 'buang'; catat(t.staf, `dibuang: ${t.teks}`, t.bisnes); }
    else throw Error('Keputusan tak sah.');
    kemas(); giliran();
  },
  batal(b) {
    const t = data.tugas.find(t => t.id === b.id && ['kerja', 'beratur'].includes(t.status));
    if (!t) throw Error('Kerja ini sudah tamat.');
    t.status = 'batal'; catat(t.staf, `dibatalkan: ${t.teks}`, t.bisnes); const p = proses.get(t.id); if (p) bunuh(p); kemas();
  },
  hook(b) {
    if (!ids.has(b.agent_type)) return;
    if (b.hook_event_name === 'SubagentStop') { delete langsung[b.agent_type]; catat(b.agent_type, 'selesai kerja dalam Claude Code'); }
    else { if (!langsung[b.agent_type]) catat(b.agent_type, 'mula kerja dalam Claude Code'); langsung[b.agent_type] = { masa: Date.now(), buat: b.tool_name ? NAMA_ALAT[b.tool_name] || String(b.tool_name).slice(0, 60) : 'baru mula' }; }
    kemas();
  }
};
setInterval(() => { let u; for (const k in langsung) if (Date.now() - langsung[k].masa > 10 * 60e3) { delete langsung[k]; u = 1; } if (u) siar(); }, 30e3).unref();
setInterval(() => { for (const r of pendengar) r.write(': hidup\n\n'); }, 20e3).unref();

const HOS = new Set([`127.0.0.1:${PORT}`, `localhost:${PORT}`]);
http.createServer((q, r) => {
  const json = (k, o) => { r.writeHead(k, { 'content-type': 'application/json; charset=utf-8' }); r.end(JSON.stringify(o)); };
  // Hanya halaman pejabat ini sendiri boleh beri arahan. Laman web lain ditolak.
  if (!HOS.has(q.headers.host) || (q.headers.origin && !HOS.has(q.headers.origin.replace('http://', '')))) return json(403, { ralat: 'Ditolak.' });
  const u = q.url.split('?')[0];
  if (q.method === 'GET' && u === '/api/keadaan') return json(200, keadaan());
  if (q.method === 'GET' && u === '/api/siaran') {
    r.writeHead(200, { 'content-type': 'text/event-stream', 'cache-control': 'no-store' });
    r.write(`data: ${JSON.stringify(keadaan())}\n\n`); pendengar.add(r); return q.on('close', () => pendengar.delete(r));
  }
  if (q.method === 'POST' && u.startsWith('/api/')) {
    const f = Object.hasOwn(API, u.slice(5)) && API[u.slice(5)];
    if (!f) return json(404, { ralat: 'Tiada.' });
    if (!/^application\/json/.test(q.headers['content-type'] || '')) return json(415, { ralat: 'JSON sahaja.' });
    let s = ''; q.setEncoding('utf8').on('data', d => { s += d; if (s.length > 1e5) q.destroy(); }).on('end', () => {
      try { json(200, { ok: true, ...f(JSON.parse(s)) }); } catch (e) { json(400, { ralat: e.message }); }
    });
    return;
  }
  if (q.method === 'GET' && (u === '/' || u === '/index.html')) { r.writeHead(200, { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-store' }); return fs.createReadStream(path.join(AKAR, 'public', 'index.html')).pipe(r); }
  json(404, { ralat: 'Tiada.' });
}).on('error', e => {
  console.error(e.code === 'EADDRINUSE' ? `Port ${PORT} sedang digunakan. Mungkin pejabat sudah dibuka: http://localhost:${PORT}` : e.message); process.exit(1);
}).listen(PORT, '127.0.0.1', () => {
  const url = `http://localhost:${PORT}`;
  console.log(`${cfg.nama} dibuka di ${url}\nClaude Code: ${adaClaude ? 'dijumpai' : 'TAK DIJUMPAI, staf belum boleh buat kerja'}\nTekan Ctrl+C untuk tutup.`);
  if (process.argv.includes('--buka')) WIN ? spawn('cmd', ['/c', 'start', '', url]) : spawn(process.platform === 'darwin' ? 'open' : 'xdg-open', [url]).on('error', () => {});
  giliran();
});
for (const s of ['SIGINT', 'SIGTERM']) process.on(s, () => { for (const p of proses.values()) bunuh(p); simpan(); process.exit(0); });
