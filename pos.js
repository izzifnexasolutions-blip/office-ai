// Pos media sosial melalui Buffer. Berjalan di PC bos: kunci Buffer disimpan dalam data/buffer.json dan hanya dihantar kepada Buffer.
// Hanya pos yang bos sudah luluskan di laman akan sampai ke sini.
const fs = require('fs'), path = require('path'), crypto = require('crypto');
const { spawn } = require('child_process');
const API = process.env.PEJABAT_BUFFER_API || 'https://api.buffer.com', NAIK = process.env.PEJABAT_BUFFER_NAIK || 'https://uploads.buffer.com/uploads';
const SERVIS = { tiktok: 'TikTok', instagram: 'Instagram', facebook: 'Facebook', threads: 'Threads' };
const VIDEO = /\.(mp4|mov|m4v|webm)$/i, GAMBAR = /\.(jpe?g|png|webp)$/i, MB = 1048576, SAIZ_BAHAGIAN = +(process.env.PEJABAT_BAHAGIAN || 16 * MB);
const tidur = ms => new Promise(r => setTimeout(r, ms));

// Ragu: tak pasti sama ada Buffer sudah terima. Pos seperti ini TIDAK dicuba semula sendiri, supaya tak naik dua kali.
class Ragu extends Error {}
async function tanya(kunci, query, variables) {
  let r, t;
  try { r = await fetch(API, { method: 'POST', redirect: 'error', headers: { 'content-type': 'application/json', authorization: 'Bearer ' + kunci }, body: JSON.stringify({ query, variables }), signal: AbortSignal.timeout(60e3) }); t = await r.text(); }
  catch (e) { throw new Ragu('Sambungan ke Buffer terputus: ' + e.message); }
  let j; try { j = JSON.parse(t); } catch { throw new (r.status >= 500 || r.ok ? Ragu : Error)(`Buffer beri ralat ${r.status}.`); }
  const e = j.errors?.[0], kod = e?.extensions?.code;
  if (r.status === 429 || kod === 'RATE_LIMIT_EXCEEDED') throw Object.assign(Error('Had penggunaan Buffer sudah habis buat masa ini. Cuba lagi kemudian.'), { kod: 'HAD' });
  if (r.status === 401 || /^UNAUTH/.test(kod)) throw Object.assign(Error('Kunci Buffer tak sah atau sudah tamat. Buka Sambung Buffer.bat di PC dan masukkan kunci baru.'), { kod: 'KUNCI' });
  if (e) throw Object.assign(new (r.status >= 500 || !kod || kod === 'UNEXPECTED' ? Ragu : Error)('Buffer: ' + e.message), { kod });
  if (!r.ok) throw new (r.status >= 500 ? Ragu : Error)(`Buffer beri ralat ${r.status}.`);
  return j.data;
}

async function senaraiAkaun(kunci) {
  const { account } = await tanya(kunci, '{ account { organizations { id name } } }'), semua = [];
  for (const o of account.organizations) {
    const { channels } = await tanya(kunci, 'query($o: OrganizationId!) { channels(input: { organizationId: $o }) { id name displayName service type isDisconnected isLocked isQueuePaused } }', { o: o.id });
    for (const c of channels) semua.push({ id: c.id, org: o.id, servis: c.service, nama: c.displayName || c.name, sedia: !c.isDisconnected && !c.isLocked,
      peringatan: c.service === 'instagram' && c.type === 'profile' || c.service === 'facebook' && c.type === 'group',
      nota: c.isDisconnected ? 'Terputus di Buffer' : c.isLocked ? 'Dikunci oleh pelan Buffer' : c.isQueuePaused ? 'Giliran dijeda di Buffer, pos berjadual takkan naik' : null });
  }
  return semua;
}

// ---------- Cari fail: dalam bahan/ company itu sahaja, atau dalam repo GitHub company (Git LFS) ----------
const proses = (cmd, args, { masuk, keluar, cwd, had = 30 * 60e3 } = {}) => new Promise((jadi, gagal) => {
  const p = spawn(cmd, args, { cwd, env: { ...process.env, GIT_TERMINAL_PROMPT: '0', GIT_LFS_SKIP_SMUDGE: '0' }, windowsHide: true }), t = setTimeout(() => p.kill(), had), o = []; let e = '', tulis;
  if (keluar) p.stdout.pipe(tulis = fs.createWriteStream(keluar)); else p.stdout.on('data', d => o.push(d));
  p.stderr.setEncoding('utf8').on('data', d => e = (e + d).slice(-500)); p.stdin.on('error', () => {}); p.stdin.end(masuk);
  p.on('error', x => { clearTimeout(t); gagal(Error(x.code === 'ENOENT' ? 'Git belum dipasang di PC ini.' : x.message)); });
  p.on('close', k => { clearTimeout(t); const siap = () => k ? gagal(Error(e.trim() || 'Git berhenti sebelum siap.')) : jadi(Buffer.concat(o)); tulis && !tulis.writableFinished ? tulis.on('finish', siap) : siap(); });
});
const cincang = f => new Promise((jadi, gagal) => { const h = crypto.createHash('sha256'); fs.createReadStream(f).on('data', d => h.update(d)).on('end', () => jadi(h.digest('hex'))).on('error', gagal); });
async function cariFail(d, repo, fail, tmp) {
  let f = fail.replace(/\\/g, '/').replace(/^\.?\//, '');
  if (f.split('/').includes('..') || path.isAbsolute(f) || /^[a-z]:/i.test(f) || /[\0\r\n]/.test(f)) throw Error('Laluan fail tak sah.');
  if (!VIDEO.test(f) && !GAMBAR.test(f)) throw Error('Fail mesti video atau gambar.');
  const bahan = fs.realpathSync(path.join(d, 'bahan')), awal = repo && repo.f + '/';
  f = f.replace(/^bahan\//, '');
  if (!awal || !f.startsWith(awal)) {
    const p = path.join(bahan, f);
    if (fs.existsSync(p)) { const s = fs.realpathSync(p); if (!s.startsWith(bahan + path.sep) || !fs.statSync(s).isFile()) throw Error('Fail itu di luar folder bahan company ini.'); return s; }
  }
  if (!repo) throw Error(`Fail "${fail}" tak dijumpai dalam folder bahan.`);
  const rel = awal && f.startsWith(awal) ? f.slice(awal.length) : f, dir = path.join(bahan, repo.f), obj = 'HEAD:' + rel;
  let saiz; try { saiz = +(await proses('git', ['-C', dir, 'cat-file', '-s', obj])).toString(); } catch { throw Error(`Fail "${fail}" tak dijumpai dalam folder bahan atau repo.`); }
  const keluar = path.join(tmp, 'fail' + path.extname(rel).toLowerCase());
  if (saiz > 1024) { await proses('git', ['-C', dir, 'cat-file', 'blob', obj], { keluar }); return keluar; }
  const penunjuk = await proses('git', ['-C', dir, 'cat-file', 'blob', obj]), m = penunjuk.toString().match(/^version https:\/\/git-lfs[\s\S]*oid sha256:([0-9a-f]{64})\s+size (\d+)/);
  if (!m) throw Error(`Fail "${fail}" dalam repo rosak atau kosong.`);
  try { await proses('git', ['-C', dir, 'lfs', 'smudge'], { masuk: penunjuk, keluar }); }
  catch (e) { throw Error(`Video tak dapat dimuat turun dari GitHub. Pastikan Git LFS dipasang dan kuota LFS masih ada. (${e.message.slice(0, 200)})`); }
  finally { fs.rmSync(path.join(dir, '.git', 'lfs', 'objects', m[1].slice(0, 2), m[1].slice(2, 4), m[1]), { force: true }); } // jangan simpan dua salinan video besar
  if (fs.statSync(keluar).size !== +m[2] || await cincang(keluar) !== m[1]) throw Error('Video dari GitHub tak lengkap. Cuba semula.');
  return keluar;
}
function senaraiVideo(d, repo) {
  const bahan = path.join(d, 'bahan'), h = [], jelajah = (p, r, dalam) => { for (const e of fs.readdirSync(p, { withFileTypes: true })) { const n = r + '/' + e.name; if (e.isDirectory() && dalam < 6 && !e.name.startsWith('git-') && !e.name.startsWith('.')) jelajah(path.join(p, e.name), n, dalam + 1); else if (e.isFile() && VIDEO.test(e.name)) h.push(n); } };
  jelajah(bahan, 'bahan', 0);
  if (repo) try { for (const l of fs.readFileSync(path.join(bahan, repo.f + '-senarai-fail.txt'), 'utf8').split('\n')) if (VIDEO.test(l)) h.push(`bahan/${repo.f}/${l}`); } catch {}
  return h.slice(0, 1000);
}

// ---------- Muat naik (protokol tus): dipecah, disambung semula kalau internet putus ----------
async function muatNaik(kunci, org, f, lapor = () => {}) {
  const saiz = fs.statSync(f).size, nama = path.basename(f), b64 = s => Buffer.from(s).toString('base64');
  if (!saiz) throw Error('Fail kosong.'); if (saiz > (VIDEO.test(f) ? 1024 : 40) * MB) throw Error('Fail terlalu besar. Had Buffer ialah 1 GB untuk video dan 40 MB untuk gambar.');
  const H = { authorization: 'Bearer ' + kunci, 'tus-resumable': '1.0.0' }, had = ms => ({ redirect: 'error', signal: AbortSignal.timeout(ms) });
  const semak = async r => { if (r.ok) return r; const t = (await r.text()).slice(0, 300); throw Object.assign(Error(r.status === 401 ? 'Kunci Buffer tak sah atau sudah tamat. Buka Sambung Buffer.bat di PC.' : r.status === 403 ? 'Kunci Buffer tiada kebenaran muat naik (assets:write). Cipta kunci baru dengan semua kebenaran.' : `Buffer tolak fail ini (${r.status}): ${t}`), { tetap: r.status < 500 && ![409, 423, 429].includes(r.status) }); };
  let url, off = 0, cuba = 0; const fd = fs.openSync(f, 'r');
  try {
    for (;;) {
      try {
        if (!url) {
          const r = await semak(await fetch(NAIK, { method: 'POST', headers: { ...H, 'upload-length': String(saiz), 'upload-metadata': `filename ${b64(nama)},organizationId ${b64(org)}` }, ...had(60e3) }));
          url = new URL(r.headers.get('location'), NAIK); if (url.origin !== new URL(NAIK).origin) throw Object.assign(Error('Buffer beri alamat muat naik yang tak dijangka.'), { tetap: true });
          off = 0;
        }
        const n = Math.min(SAIZ_BAHAGIAN, saiz - off), b = Buffer.alloc(n); fs.readSync(fd, b, 0, n, off);
        const r = await semak(await fetch(url, { method: 'PATCH', headers: { ...H, 'content-type': 'application/offset+octet-stream', 'upload-offset': String(off) }, body: b, ...had(15 * 60e3) }));
        const t = await r.text(); off += n; cuba = 0; lapor(Math.round(off / saiz * 100));
        if (off < saiz) continue;
        const a = JSON.parse(t); if (a.status !== 'ready' || !/^[\w-]{1,64}$/.test(a.id)) throw Object.assign(Error('Buffer tak dapat baca fail ini.'), { tetap: true });
        return a.id;
      } catch (e) {
        if (e.tetap || ++cuba > 6) throw e;
        await tidur(Math.min(30e3, 1000 * 2 ** cuba) * (SAIZ_BAHAGIAN < MB ? .02 : 1));
        // Tanya Buffer sampai mana; kalau semua bait dah sampai tapi jawapan hilang, mula semula. Fail yang tak dipakai dipadam Buffer sendiri.
        if (url) try { const r = await fetch(url, { method: 'HEAD', headers: H, ...had(30e3) }), o = r.headers.get('upload-offset'); if (r.ok && o !== null && +o < saiz) off = +o; else url = null; } catch {}
      }
    }
  } finally { fs.closeSync(fd); }
}

const CIPTA = 'mutation($i: CreatePostInput!) { createPost(input: $i) { __typename ... on PostActionSuccess { post { id } } ... on MutationError { message } } }';
function badanPos(p, a, aset) {
  const terus = !p.masa || Date.parse(p.masa) < Date.now() + 60e3, video = p.fail && VIDEO.test(p.fail);
  return { channelId: a.id, text: p.kapsyen, schedulingType: a.peringatan ? 'notification' : 'automatic', ...(terus ? { mode: 'shareNow' } : { mode: 'customScheduled', dueAt: new Date(p.masa).toISOString() }),
    assets: aset ? [video ? { video: { id: aset } } : { image: { id: aset } }] : [],
    ...({ tiktok: { metadata: { tiktok: { isAiGenerated: p.ai } } }, instagram: { metadata: { instagram: { type: video ? 'reel' : 'post', shouldShareToFeed: true, isAiGenerated: p.ai } } }, facebook: { metadata: { facebook: { type: 'post' } } } })[a.servis] };
}
async function cipta(kunci, badan) {
  try {
    const { createPost: r } = await tanya(kunci, CIPTA, { i: badan });
    if (r.post?.id) return { status: 'dijadual', post: r.post.id };
    return { status: ['UnexpectedError', 'RestProxyError'].includes(r.__typename) ? 'tak-pasti' : 'gagal', ralat: r.message || 'Buffer tolak pos ini.' };
  } catch (e) { return { status: e instanceof Ragu ? 'tak-pasti' : 'gagal', ralat: e.message }; }
}
async function semakPos(kunci, id) {
  try {
    const { post: p } = await tanya(kunci, 'query($i: PostId!) { post(input: { id: $i }) { status externalLink schedulingType error { message } } }', { i: id });
    if (p.status === 'sent') return { status: 'siap', pautan: p.externalLink, ralat: p.schedulingType === 'notification' ? 'Peringatan dihantar ke app Buffer. Pos dari situ.' : null };
    if (p.status === 'error') return { status: 'gagal', ralat: p.error?.message || 'Buffer gagal pos.' };
    return null;
  } catch (e) { if (e.kod === 'NOT_FOUND') return { status: 'dibatal', ralat: 'Sudah dipadam di Buffer.' }; throw e; }
}
async function padamPos(kunci, id) {
  const { deletePost: r } = await tanya(kunci, 'mutation($i: PostId!) { deletePost(input: { id: $i }) { __typename ... on DeletePostSuccess { id } ... on MutationError { message } } }', { i: id });
  if (!r.id) throw Error(r.message || 'Buffer tak dapat padam pos ini.');
}

// ---------- Gelung utama ----------
function pos({ rpc, folder, tarikRepo, DATA, jam, selang }) {
  const FAIL = path.join(DATA, 'buffer.json'), baca = () => { try { return JSON.parse(fs.readFileSync(FAIL, 'utf8')).kunci || ''; } catch { return ''; } };
  let org = new Map(), dikemas = 0, kunciLama = ''; const video = new Map();
  async function kemas(kunci) { const l = await senaraiAkaun(kunci); org = new Map(l.map(a => [a.id, a.org])); await rpc('pc_saluran', { p_senarai: l.filter(a => SERVIS[a.servis]).map(({ org, ...a }) => a) }); dikemas = Date.now(); kunciLama = kunci; return l; }
  async function kongsiVideo(c) {
    const l = video.get(c.id); if (l && Date.now() - l.masa < 30 * 60e3) return;
    const d = folder(c); let repo = null; try { repo = await tarikRepo(c, d); } catch (e) { console.error(`${jam()}  ${c.nama}: ${e.message.slice(0, 160)}`); }
    const s = senaraiVideo(d, repo), t = JSON.stringify(s); if (t !== l?.t) await rpc('pc_video', { p_company: c.id, p_senarai: s }); video.set(c.id, { masa: Date.now(), t });
  }
  async function hantar(kunci, p) {
    const tanda = (s, h) => rpc('pc_pos_saluran', { p_id: p.id, p_saluran: s, p_hasil: h }), kata = `${p.company.nama}, pos ${p.id}`;
    const pasti = async (s, h) => { for (let i = 0; ; i++) try { return await tanda(s, h); } catch (e) { if (i > 8) throw e; await tidur(Math.min(30e3, 1000 * 2 ** i)); } }; // keputusan Buffer mesti sampai ke pejabat
    let ralat = null, tmp;
    try {
      if (p.padam) { for (const [s, h] of Object.entries(p.hasil)) if (h.status === 'dijadual') { const kini = await semakPos(kunci, h.post); if (!kini) await padamPos(kunci, h.post); await pasti(s, kini || { status: 'dibatal' }); } console.log(`${jam()}  ${kata}: dibatalkan di Buffer`); }
      else {
        const akaun = p.akaun.filter(a => !p.hasil[a.id]), aset = new Map(); if (akaun.length < p.saluran.filter(s => !p.hasil[s]).length) throw Error('Ada akaun yang sudah tiada dalam office ini.');
        if (akaun.some(a => !org.has(a.id))) await kemas(kunci);
        if (akaun.some(a => !org.has(a.id))) throw Error('Akaun ini tak dijumpai di Buffer.');
        if (p.fail) {
          console.log(`${jam()}  ${kata}: sediakan ${p.fail}`); fs.mkdirSync(path.join(DATA, 'sementara'), { recursive: true }); tmp = fs.mkdtempSync(path.join(DATA, 'sementara', 'pos-'));
          const d = folder(p.company), f = await cariFail(d, await tarikRepo(p.company, d), p.fail, tmp); let lepas = -20;
          for (const o of new Set(akaun.map(a => org.get(a.id)))) aset.set(o, await muatNaik(kunci, o, f, n => { if (n - lepas >= 20 || n === 100) { lepas = n; console.log(`${jam()}  ${kata}: muat naik ${n}%`); } }));
        }
        for (const a of akaun) {
          if (!await tanda(a.id, { status: 'hantar' })) { console.log(`${jam()}  ${kata}: dibatalkan sebelum dihantar`); return; }
          const h = await cipta(kunci, badanPos(p, a, aset.get(org.get(a.id)))); await pasti(a.id, h);
          console.log(`${jam()}  ${kata}: ${SERVIS[a.servis]} ${h.status}${h.ralat ? ', ' + h.ralat : ''}`);
        }
      }
    } catch (e) { ralat = e.message; console.error(`${jam()}  ${kata}: ${ralat}`); }
    finally { if (tmp) fs.rmSync(tmp, { recursive: true, force: true }); }
    for (let i = 0; i < 10; i++) try { await rpc('pc_pos_tamat', { p_id: p.id, p_ralat: ralat }); break; } catch { await tidur(3000); }
  }
  async function pusing() {
    const kunci = baca(); if (!kunci) return;
    if (kunci !== kunciLama || Date.now() - dikemas > 6 * 36e5) { try { await kemas(kunci); } catch (e) { dikemas = Date.now() - 6 * 36e5 + 10 * 60e3; kunciLama = kunci; console.error(`${jam()}  ${e.message}`); } }
    for (;;) {
      const r = await rpc('pc_pos_ambil', {});
      for (const s of r.semak) try { const h = await semakPos(kunci, s.post); if (h) await rpc('pc_pos_saluran', { p_id: s.id, p_saluran: s.saluran, p_hasil: h }); } catch (e) { console.error(`${jam()}  Semak pos ${s.id}: ${e.message}`); }
      if (!r.pos) { for (const c of r.company) await kongsiVideo(c); return; }
      await hantar(kunci, r.pos);
    }
  }
  (async () => { fs.rmSync(path.join(DATA, 'sementara'), { recursive: true, force: true }); for (;;) { try { await pusing(); } catch (e) { if (!/fetch failed|timeout|^5\d\d/i.test(e.message)) console.error(`${jam()}  Pos: ${e.message}`); } await tidur(selang); } })();
}
// Dipanggil oleh Sambung Buffer.bat
async function sambungBuffer(kunci) {
  const akaun = await senaraiAkaun(kunci), org = akaun[0]?.org;
  // Permintaan tanpa nama fail: Buffer tolak sebelum simpan apa-apa, tapi 403 beritahu kunci tiada kebenaran muat naik.
  let naik = true; if (org) try { naik = (await fetch(NAIK, { method: 'POST', redirect: 'error', headers: { authorization: 'Bearer ' + kunci, 'tus-resumable': '1.0.0', 'upload-length': '1' }, signal: AbortSignal.timeout(30e3) })).status !== 403; } catch {}
  return { akaun, naik };
}
module.exports = { pos, sambungBuffer, SERVIS, _uji: { cariFail, muatNaik, badanPos, senaraiVideo } };
