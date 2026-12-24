-- Fail dari telefon, kerja rutin, dan angka terus daripada sistem akaun.
create table public.rutin (
  id bigint generated always as identity primary key,
  company_id uuid not null references public.company(id) on delete cascade,
  pemilik uuid not null references auth.users(id) on delete cascade,
  staf text not null check (staf ~ '^[a-z0-9-]{1,40}$'),
  teks text not null check (char_length(btrim(teks)) between 3 and 2000),
  ulang text not null check (ulang in ('hari','minggu','bulan')),
  hari int not null default 1, -- minggu: 1 Isnin hingga 7 Ahad. bulan: 1 hingga 31, bulan pendek guna hari terakhir.
  hidup boolean not null default true,
  akhir date not null, -- giliran terakhir yang sudah dijalankan
  dibuat timestamptz not null default now(),
  check (hari between 1 and case ulang when 'minggu' then 7 when 'bulan' then 31 else 1 end)
);
-- Isi fail hanya singgah di sini sampai PC mengambilnya, kemudian dipadam.
create table public.fail (
  id bigint generated always as identity primary key,
  company_id uuid not null references public.company(id) on delete cascade,
  pemilik uuid not null references auth.users(id) on delete cascade,
  nama text not null check (char_length(nama) between 1 and 200),
  laluan text not null, saiz int not null, isi text,
  status text not null default 'beratur' check (status in ('beratur','siap','gagal')),
  ralat text, masa timestamptz not null default now()
);
create index on public.rutin (pemilik); create index on public.rutin (company_id);
create index on public.fail (pemilik, status); create index on public.fail (company_id);
alter table public.tugas add column rutin_id bigint references public.rutin(id) on delete set null;
create index on public.tugas (rutin_id) where rutin_id is not null;
alter table public.angka add column dari text check (dari = 'akaun'); -- null: bos masukkan sendiri
alter table public.rutin enable row level security;
alter table public.fail enable row level security;
revoke all on public.rutin, public.fail from public, anon, authenticated;
grant select on public.rutin to authenticated;
grant select (id, company_id, pemilik, nama, laluan, saiz, status, ralat, masa) on public.fail to authenticated;
create policy milik on public.rutin for select to authenticated using (pemilik = (select auth.uid()));
create policy milik on public.fail for select to authenticated using (pemilik = (select auth.uid()));
create trigger denyut after insert or update or delete on public.rutin for each row execute function dalaman.denyut();
create trigger denyut after insert or delete or update of status on public.fail for each row execute function dalaman.denyut();

create trigger denyut_masa after update on public.angka for each row execute function dalaman.denyut();

-- ---------- Untuk halaman ----------
create function public.hantar_fail(p_company uuid, p_nama text, p_isi text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid(); n text := btrim(regexp_replace(coalesce(p_nama, ''), '[[:cntrl:]]', '', 'g')); x text; s text; v bigint; l text;
begin
  if not exists (select 1 from public.company where id = p_company and pemilik = u and not arkib) then raise exception 'Office ini tak dijumpai atau sudah ditutup.'; end if;
  x := lower(substring(n from '\.([A-Za-z0-9]{1,5})$'));
  if x is null or x not in ('pdf','jpg','jpeg','png','webp','csv','txt','xlsx') then raise exception 'Jenis fail ini tak disokong. Guna PDF, gambar, Excel (.xlsx), CSV atau TXT.'; end if;
  if coalesce(char_length(p_isi), 0) = 0 then raise exception 'Fail ini kosong.'; end if;
  if char_length(p_isi) > 8400000 then raise exception 'Fail ini terlalu besar. Paling besar 6 MB.'; end if;
  if char_length(p_isi) % 4 <> 0 or p_isi !~ '^[A-Za-z0-9+/]+={0,2}$' then raise exception 'Fail ini rosak semasa dihantar. Cuba semula.'; end if;
  if (select count(*) from public.fail where pemilik = u and status = 'beratur') >= 30 then raise exception 'Sudah ada 30 fail menunggu PC. Hidupkan PC dulu.'; end if;
  s := coalesce(nullif(btrim(left(btrim(regexp_replace(lower(regexp_replace(n, '\.[A-Za-z0-9]{1,5}$', '')), '[^a-z0-9]+', '-', 'g'), '-'), 40), '-'), ''), 'fail');
  insert into public.fail (company_id, pemilik, nama, laluan, saiz, isi) values (p_company, u, left(n, 200), '', (char_length(p_isi) * 3 / 4)::int, p_isi) returning id into v;
  l := 'bahan/masuk/' || to_char(now() at time zone 'Asia/Kuala_Lumpur', 'YYYY-MM-DD') || '/' || v || '-' || s || '.' || x || case when x = 'xlsx' then '.csv' else '' end;
  update public.fail set laluan = l where id = v;
  return jsonb_build_object('id', v, 'laluan', l);
end $$;
create function public.buang_fail(p_id bigint) returns void language plpgsql security definer set search_path = '' as $$
begin
  delete from public.fail where id = p_id and pemilik = auth.uid();
  if not found then raise exception 'Fail ini tak dijumpai.'; end if;
end $$;
-- Tarikh giliran terkini yang sudah sampai, pada atau sebelum p_kini.
create function dalaman.giliran(p_ulang text, p_hari int, p_kini date) returns date language sql immutable set search_path = '' as $$
  select case p_ulang when 'hari' then p_kini
    when 'minggu' then p_kini - ((extract(isodow from p_kini)::int - p_hari + 7) % 7)
    else (select max(d) from (select least(b + (p_hari - 1), (b + interval '1 month - 1 day')::date) d from (values (date_trunc('month', p_kini::timestamp)::date), ((date_trunc('month', p_kini::timestamp) - interval '1 month')::date)) x(b)) y where d <= p_kini) end $$;
create function dalaman.hari_ini() returns date language sql stable set search_path = '' as $$ select (now() at time zone 'Asia/Kuala_Lumpur')::date $$;
create function public.simpan_rutin(p_company uuid, p_id bigint, p_staf text, p_teks text, p_ulang text, p_hari int) returns bigint language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid(); t text := btrim(coalesce(p_teks, '')); h int := case when p_ulang = 'hari' then 1 else p_hari end; v bigint;
begin
  if not exists (select 1 from public.company where id = p_company and pemilik = u and not arkib) then raise exception 'Office ini tak dijumpai atau sudah ditutup.'; end if;
  if not dalaman.ada_staf(p_company, p_staf) then raise exception 'Staf ini tiada dalam office.'; end if;
  if char_length(t) not between 3 and 2000 then raise exception 'Tulis kerja rutin dulu, paling panjang 2,000 aksara.'; end if;
  if p_ulang is null or p_ulang not in ('hari','minggu','bulan') or h is null or h not between 1 and (case p_ulang when 'minggu' then 7 when 'bulan' then 31 else 1 end) then raise exception 'Pilih bila rutin ini jalan.'; end if;
  if p_id is null then
    if (select count(*) from public.rutin where company_id = p_company) >= 20 then raise exception 'Satu office paling banyak 20 rutin.'; end if;
    insert into public.rutin (company_id, pemilik, staf, teks, ulang, hari, akhir) values (p_company, u, p_staf, t, p_ulang, h, dalaman.hari_ini() - 1) returning id into v;
  else
    update public.rutin set staf = p_staf, teks = t, ulang = p_ulang, hari = h where id = p_id and company_id = p_company and pemilik = u returning id into v;
    if v is null then raise exception 'Rutin ini tak dijumpai.'; end if;
  end if;
  return v;
end $$;
create function dalaman.mula_rutin(r public.rutin) returns void language plpgsql security definer set search_path = '' as $$
declare k text; s text;
begin
  if exists (select 1 from public.tugas where rutin_id = r.id and status in ('beratur','kerja','tunggu')) then return; end if;
  select dalaman.ketua(staf) into k from public.company where id = r.company_id;
  s := case when dalaman.ada_staf(r.company_id, r.staf) then r.staf else k end;
  insert into public.tugas (company_id, pemilik, staf, teks, jenis, rutin_id) values (r.company_id, r.pemilik, s, r.teks, case when s = k then 'arahan' else 'tugas' end, r.id);
end $$;
create function public.urus_rutin(p_id bigint, p_buat text) returns void language plpgsql security definer set search_path = '' as $$
declare r public.rutin;
begin
  select * into r from public.rutin where id = p_id and pemilik = auth.uid() for update;
  if not found then raise exception 'Rutin ini tak dijumpai.'; end if;
  if p_buat = 'hidup' then update public.rutin set hidup = true, akhir = dalaman.hari_ini() - 1 where id = p_id;
  elsif p_buat = 'henti' then update public.rutin set hidup = false where id = p_id;
  elsif p_buat = 'buang' then delete from public.rutin where id = p_id;
  elsif p_buat = 'sekarang' then perform dalaman.mula_rutin(r);
  else raise exception 'Pilihan tak sah.'; end if;
end $$;
create or replace function public.keadaan() returns jsonb language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object(
    'no', coalesce((select no from public.denyut), 0),
    'pc', public.nadi()->'pc',
    'company', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'nama', nama, 'jenis', jenis, 'warna', warna, 'profil', profil, 'staf', staf, 'arkib', arkib, 'report', report, 'reportMasa', dalaman.ms(report_masa)) order by dibuat) from public.company), '[]'),
    'tugas', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'c', t.company_id, 'jenis', t.jenis, 'induk', t.induk, 'u', t.umum_id, 'r', t.rutin_id, 'staf', t.staf, 'teks', t.teks, 'status', t.status, 'nota', t.nota,
        'hasil', case when t.status in ('semak','gagal') then t.hasil end, 'adaHasil', t.hasil is not null, 'ralat', t.ralat, 'buat', t.buat, 'masa', dalaman.ms(t.masa), 'mula', dalaman.ms(t.mula), 'siap', dalaman.ms(t.siap)) order by t.id)
      from (select * from public.tugas where status in ('beratur','kerja','tunggu','semak','gagal') union (select * from public.tugas where status in ('siap','lulus','buang','batal') order by id desc limit 200)) t), '[]'),
    'umum', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'teks', teks, 'status', status, 'ralat', ralat, 'masa', dalaman.ms(masa)) order by id) from (select * from public.umum where status <> 'batal' order by id desc limit 20) g), '[]'),
    'ilmu', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'c', company_id, 'staf', staf, 'teks', teks, 'sebab', sebab, 'sumber', sumber, 'status', status, 'ganti', ganti, 'masa', dalaman.ms(masa)) order by id) from public.ilmu where status = 'aktif' or status = 'cadang' and sumber = 'latihan'), '[]'),
    'prestasi', coalesce((select jsonb_agg(to_jsonb(p)) from dalaman.prestasi() p), '[]'),
    'rutin', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'c', company_id, 'staf', staf, 'teks', teks, 'ulang', ulang, 'hari', hari, 'hidup', hidup, 'akhir', akhir) order by id) from public.rutin), '[]'),
    'fail', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'c', company_id, 'nama', nama, 'laluan', laluan, 'status', status, 'ralat', ralat, 'masa', dalaman.ms(masa)) order by id) from (select id, company_id, nama, laluan, status, ralat, masa from public.fail order by id desc limit 60) f), '[]'),
    'log', coalesce((select jsonb_agg(jsonb_build_object('c', company_id, 'staf', staf, 'teks', teks, 'masa', dalaman.ms(masa)) order by id) from (select * from public.log order by id desc limit 150) l), '[]'),
    'angka', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'c', company_id, 'nama', nama, 'nilai', nilai, 'unit', unit, 'dari', dari, 'masa', dalaman.ms(masa)) order by id) from (select *, row_number() over (partition by company_id, nama order by id desc) n from public.angka) a where n <= 2), '[]'),
    'saluran', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'servis', servis, 'nama', nama, 'sedia', sedia, 'peringatan', peringatan, 'nota', nota, 'c', company_id) order by servis, nama) from public.saluran), '[]'),
    'pos', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'c', p.company_id, 'staf', p.staf, 'fail', p.fail, 'kapsyen', p.kapsyen, 'saluran', p.saluran, 'mula', dalaman.ms(p.masa), 'ai', p.ai, 'status', p.status, 'hasil', p.hasil, 'ralat', p.ralat, 'masa', dalaman.ms(p.dibuat)) order by p.id)
      from (select * from public.pos where status in ('draf','beratur','naik','dijadual','gagal','padam') union (select * from public.pos where status in ('siap','batal') order by id desc limit 60)) p), '[]'))
$$;

-- ---------- Untuk PC ----------
-- Rutin yang terlepas semasa PC ditutup dijalankan sekali sahaja bila PC hidup semula. Tiada rutin bermula sebelum 7 pagi.
create function dalaman.jalan_rutin(p_pemilik uuid) returns void language plpgsql security definer set search_path = '' as $$
declare r public.rutin; k date := dalaman.hari_ini(); g date;
begin
  if extract(hour from now() at time zone 'Asia/Kuala_Lumpur') < 7 then return; end if;
  for r in select q.* from public.rutin q join public.company c on c.id = q.company_id where q.pemilik = p_pemilik and q.hidup and not c.arkib and q.akhir < k order by q.id for update of q skip locked loop
    g := dalaman.giliran(r.ulang, r.hari, k);
    if g > r.akhir then update public.rutin set akhir = k where id = r.id; perform dalaman.mula_rutin(r); end if;
  end loop;
end $$;
create function public.pc_office(p_token text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v public.pc := dalaman.sah(p_token);
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', id, 'nama', nama, 'jenis', jenis) order by dibuat) from public.company where pemilik = v.pemilik and not arkib), '[]');
end $$;
-- Angka daripada sistem akaun. Baris baru hanya bila nilainya berubah, supaya report boleh banding.
create function public.pc_angka(p_token text, p_company uuid, p_angka jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare v public.pc := dalaman.sah(p_token); a jsonb; n text; l public.angka;
begin
  if not exists (select 1 from public.company where id = p_company and pemilik = v.pemilik and not arkib) then raise exception 'Office ini tak dijumpai.'; end if;
  if jsonb_typeof(p_angka) is distinct from 'array' or jsonb_array_length(p_angka) > 60 then raise exception 'Senarai angka tak sah.'; end if;
  for a in select value from jsonb_array_elements(p_angka) loop
    n := left(btrim(coalesce(a->>'nama', '')), 60); continue when n = '' or jsonb_typeof(a->'nilai') is distinct from 'number';
    select * into l from public.angka where company_id = p_company and nama = n order by id desc limit 1;
    if found and l.nilai = (a->>'nilai')::numeric then update public.angka set masa = now(), dari = 'akaun' where id = l.id;
    else insert into public.angka (company_id, pemilik, nama, nilai, unit, dari) values (p_company, v.pemilik, n, (a->>'nilai')::numeric, left(coalesce(a->>'unit', ''), 12), 'akaun'); end if;
  end loop;
end $$;
create function public.pc_fail_ambil(p_token text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v public.pc := dalaman.sah(p_token);
begin
  return (select jsonb_build_object('id', f.id, 'laluan', f.laluan, 'isi', f.isi, 'company', jsonb_build_object('id', c.id, 'nama', c.nama)) from public.fail f join public.company c on c.id = f.company_id where f.pemilik = v.pemilik and f.status = 'beratur' order by f.id limit 1);
end $$;
create function public.pc_fail_siap(p_token text, p_id bigint, p_ralat text) returns void language plpgsql security definer set search_path = '' as $$
declare v public.pc := dalaman.sah(p_token);
begin
  update public.fail set status = case when p_ralat is null then 'siap' else 'gagal' end, ralat = left(p_ralat, 500), isi = null where id = p_id and pemilik = v.pemilik and status = 'beratur';
end $$;
create or replace function public.pc_ambil(p_token text, p_had int, p_berjalan bigint[], p_claude boolean) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v public.pc := dalaman.sah(p_token); t public.tugas; c public.company; ambil jsonb := '[]';
begin
  update public.pc set nampak = now(), claude = p_claude where id = v.id;
  if p_claude then perform dalaman.jalan_rutin(v.pemilik); end if;
  if p_had > 0 and p_claude then perform dalaman.latih_sendiri(v.pemilik); end if;
  for i in 1..least(greatest(p_had, 0), 4) loop
    select q.* into t from public.tugas q join public.company k on k.id = q.company_id
      where q.pemilik = v.pemilik and q.status = 'beratur' and not k.arkib
        and not exists (select 1 from public.tugas s where s.company_id = q.company_id and s.staf = q.staf and s.status = 'kerja')
      order by (case q.jenis when 'latihan' then 2 when 'report' then 1 else 0 end), q.id limit 1 for update of q skip locked;
    exit when not found;
    update public.tugas set status = 'kerja', mula = now(), pc_id = v.id, buat = 'baru mula', cubaan = cubaan + 1, ralat = null where id = t.id;
    select * into c from public.company where id = t.company_id;
    if t.nota is null and t.fasa = 'rancang' then insert into public.log (company_id, pemilik, staf, teks) values (t.company_id, t.pemilik, t.staf, 'mula kerja: ' || t.teks); end if;
    ambil := ambil || jsonb_build_array(jsonb_build_object(
      'id', t.id, 'jenis', t.jenis, 'fasa', t.fasa, 'staf', t.staf, 'teks', t.teks, 'nota', t.nota, 'hasil', t.hasil,
      'company', jsonb_build_object('id', c.id, 'nama', c.nama, 'jenis', c.jenis, 'profil', c.profil, 'staf', c.staf,
        'saluran', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'servis', s.servis, 'nama', s.nama)) from public.saluran s where s.company_id = c.id and s.sedia), '[]')),
      'ilmu', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'staf', staf, 'teks', teks) order by id) from public.ilmu where company_id = c.id and status = 'aktif'), '[]'),
      'rekod', case when t.jenis = 'latihan' then jsonb_build_object(
        'kerja', coalesce((select jsonb_agg(jsonb_build_object('teks', left(teks, 200), 'status', status, 'baiki', bil_baiki) order by id) from (select * from public.tugas where company_id = c.id and staf = t.staf and jenis in ('tugas','arahan','pecahan') and status in ('siap','semak','lulus','buang','gagal') order by id desc limit 15) k), '[]'),
        'teguran', coalesce((select jsonb_agg(left(teks, 300) order by id) from (select * from public.log where company_id = c.id and staf = t.staf and teks like 'diminta baiki: %' order by id desc limit 10) l), '[]'),
        'tolak', coalesce((select jsonb_agg(teks) from (select teks from public.ilmu where company_id = c.id and staf = t.staf and status in ('tolak','cadang') order by id desc limit 15) x), '[]')) end,
      'anak', coalesce((select jsonb_agg(jsonb_build_object('staf', a.staf, 'teks', a.teks, 'hasil', a.hasil, 'ralat', a.ralat) order by a.id) from public.tugas a where a.induk = t.id and a.status in ('siap','gagal')), '[]'),
      'angka', coalesce((select jsonb_agg(jsonb_build_object('nama', nama, 'nilai', nilai, 'unit', unit, 'tarikh', (masa at time zone 'Asia/Kuala_Lumpur')::date) order by nama, id) from (select *, row_number() over (partition by nama order by id desc) n from public.angka where company_id = c.id) a where n <= 8), '[]'),
      'kerja', coalesce((select jsonb_agg(jsonb_build_object('staf', staf, 'teks', left(teks, 200), 'status', status, 'ralat', left(ralat, 200), 'tarikh', (masa at time zone 'Asia/Kuala_Lumpur')::date) order by id) from (select * from public.tugas where company_id = c.id and jenis in ('tugas','arahan') order by id desc limit 25) k), '[]'),
      'lulus', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'teks', teks, 'hasil', hasil) order by id) from (select * from public.tugas where company_id = c.id and status = 'lulus' and jenis <> 'report' and hasil is not null order by id desc limit 8) k), '[]')));
  end loop;
  return jsonb_build_object('tugas', ambil, 'fail', exists (select 1 from public.fail where pemilik = v.pemilik and status = 'beratur'), 'umum', exists (select 1 from public.umum where pemilik = v.pemilik and status = 'beratur'),
    'henti', coalesce((select jsonb_agg(x) from unnest(coalesce(p_berjalan, '{}')) x where not exists (select 1 from public.tugas q where q.id = x and q.pc_id = v.id and q.status = 'kerja')), '[]'));
end $$;

revoke all on function public.hantar_fail(uuid, text, text), public.buang_fail(bigint), public.simpan_rutin(uuid, bigint, text, text, text, int), public.urus_rutin(bigint, text), public.pc_office(text), public.pc_angka(text, uuid, jsonb), public.pc_fail_ambil(text), public.pc_fail_siap(text, bigint, text) from public, anon, authenticated;
revoke all on function dalaman.giliran(text, int, date), dalaman.hari_ini(), dalaman.mula_rutin(public.rutin), dalaman.jalan_rutin(uuid) from public;
grant execute on function public.hantar_fail(uuid, text, text), public.buang_fail(bigint), public.simpan_rutin(uuid, bigint, text, text, text, int), public.urus_rutin(bigint, text) to authenticated;
grant execute on function public.pc_office(text), public.pc_angka(text, uuid, jsonb), public.pc_fail_ambil(text), public.pc_fail_siap(text, bigint, text) to anon;
