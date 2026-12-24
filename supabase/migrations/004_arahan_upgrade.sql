-- Arahan umum: bos tulis sekali di HQ, office dan pekerja yang sesuai digerakkan.
-- Upgrade: pekerja simpan ilmu daripada teguran, latihan dan ajaran bos. Ilmu ikut office, tak pernah merentas company.
create table public.umum (
  id bigint generated always as identity primary key,
  pemilik uuid not null references auth.users(id) on delete cascade,
  teks text not null check (char_length(btrim(teks)) between 1 and 8000),
  status text not null default 'beratur' check (status in ('beratur','kerja','siap','gagal','batal')),
  ralat text, pc_id uuid references public.pc(id) on delete set null, cubaan int not null default 0,
  masa timestamptz not null default now()
);
create table public.ilmu (
  id bigint generated always as identity primary key,
  company_id uuid not null references public.company(id) on delete cascade,
  pemilik uuid not null references auth.users(id) on delete cascade,
  staf text check (staf ~ '^[a-z0-9-]{1,40}$'), -- null = semua staf office ini
  teks text not null check (char_length(teks) between 3 and 500),
  sebab text check (char_length(sebab) <= 400),
  sumber text not null check (sumber in ('teguran','latihan','bos')),
  status text not null check (status in ('cadang','aktif','tolak','buang')),
  ganti bigint[] not null default '{}',
  tugas_id bigint references public.tugas(id) on delete set null,
  masa timestamptz not null default now()
);
create index on public.umum (pemilik, status);
create index on public.umum (pc_id);
create index on public.ilmu (pemilik, status);
create index on public.ilmu (company_id, staf, status);
create index on public.ilmu (tugas_id);
alter table public.tugas add column umum_id bigint references public.umum(id) on delete set null, add column bil_baiki int not null default 0;
create index on public.tugas (umum_id);
alter table public.tugas drop constraint tugas_jenis_check, add constraint tugas_jenis_check check (jenis in ('tugas','arahan','pecahan','report','latihan'));
alter table public.umum enable row level security;
alter table public.ilmu enable row level security;
revoke all on public.umum, public.ilmu from anon, authenticated;
grant select on public.umum, public.ilmu to authenticated;
create policy milik on public.umum for select to authenticated using (pemilik = (select auth.uid()));
create policy milik on public.ilmu for select to authenticated using (pemilik = (select auth.uid()));
create trigger denyut after insert or update or delete on public.umum for each row execute function dalaman.denyut();
create trigger denyut after insert or update or delete on public.ilmu for each row execute function dalaman.denyut();

create function dalaman.ketua(p_staf jsonb) returns text language sql immutable set search_path = '' as $$
  select s->>'id' from jsonb_array_elements(p_staf) with ordinality e(s, n) order by (s->>'ketua' = 'true') desc nulls last, n limit 1 $$;
create function dalaman.ada_staf(p_company uuid, p_staf text) returns boolean language sql stable set search_path = '' as $$
  select exists (select 1 from public.company c, jsonb_array_elements(c.staf) s where c.id = p_company and s->>'id' = p_staf) $$;

-- ---------- Ilmu: dipetik daripada blok ```ilmu dalam hasil ----------
-- Teguran bos: ilmu menunggu bersama hasil yang dibaiki. Bila bos luluskan hasil itu, ilmu terus aktif.
-- Latihan: ilmu daripada luar, jadi bos terima atau tolak satu-satu.
create function dalaman.petik_ilmu() returns trigger language plpgsql security definer set search_path = '' as $$
declare h text := new.hasil; a int; b int; isi text; j jsonb; p jsonb; n int := 0; had int; s text; k text; src text; senarai text := '';
begin
  if new.status = old.status then return new; end if;
  if new.status = 'beratur' and old.status = 'semak' and new.nota is not null then new.bil_baiki := old.bil_baiki + 1; return new; end if;
  if new.status = 'lulus' then update public.ilmu set status = 'aktif' where tugas_id = new.id and status = 'cadang' and sumber = 'teguran'; return new; end if;
  if new.status = 'buang' then update public.ilmu set status = 'buang' where tugas_id = new.id and status = 'cadang' and sumber = 'teguran'; return new; end if;
  if new.status not in ('semak','siap') or h is null or strpos(h, '```ilmu') = 0 then return new; end if;
  src := case when new.jenis = 'latihan' then 'latihan' when old.nota is not null then 'teguran' end;
  had := case when src = 'latihan' then 3 else 2 end;
  if src = 'teguran' then update public.ilmu set status = 'buang' where tugas_id = new.id and status = 'cadang'; end if;
  loop
    a := strpos(h, '```ilmu'); exit when a = 0;
    isi := substr(h, a + 7); b := strpos(isi, '```');
    if b = 0 then h := left(h, a - 1); else h := left(h, a - 1) || substr(isi, b + 3); isi := left(isi, b - 1); end if;
    continue when src is null;
    begin
      j := isi::jsonb; if jsonb_typeof(j) = 'object' then j := jsonb_build_array(j); end if;
      for p in select value from jsonb_array_elements(j) loop
        exit when n >= had;
        k := left(btrim(regexp_replace(coalesce(p->>'ilmu', ''), '\s+', ' ', 'g')), 500);
        s := case when src = 'latihan' then new.staf when p->>'staf' = 'semua' then null when dalaman.ada_staf(new.company_id, p->>'staf') then p->>'staf' else new.staf end;
        continue when char_length(k) < 3 or exists (select 1 from public.ilmu where company_id = new.company_id and staf is not distinct from s and lower(teks) = lower(k) and status <> 'buang');
        insert into public.ilmu (company_id, pemilik, staf, teks, sebab, sumber, status, ganti, tugas_id) values (new.company_id, new.pemilik, s, k, nullif(left(btrim(regexp_replace(coalesce(p->>'sebab', ''), '\s+', ' ', 'g')), 400), ''), src, 'cadang',
          coalesce((select array_agg(i.id) from public.ilmu i where src = 'latihan' and i.company_id = new.company_id and i.staf = s and i.status = 'aktif' and jsonb_typeof(p->'ganti') = 'array' and p->'ganti' @> to_jsonb(i.id)), '{}'), new.id);
        n := n + 1; senarai := senarai || E'\n- ' || k;
      end loop;
    exception when others then null; end;
  end loop;
  new.hasil := btrim(h, E' \n') || case when n > 0 and src = 'teguran' then E'\n\n**Kalau kau luluskan, ini akan diingat untuk kerja akan datang:**' || senarai else '' end;
  return new;
end $$;
create trigger petik_ilmu before update of status on public.tugas for each row execute function dalaman.petik_ilmu();

-- ---------- Untuk halaman ----------
-- Pilih office sendiri, atau kosongkan supaya sistem pilih. Kalau hanya ada satu office, terus ke situ.
create function public.arahan_umum(p_teks text, p_company uuid[] default null) returns bigint language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid(); v bigint; pilih uuid[]; t text := btrim(coalesce(p_teks, ''));
begin
  if u is null then raise exception 'Log masuk dulu.'; end if;
  if char_length(t) not between 1 and 8000 then raise exception 'Tulis arahan dulu, paling panjang 8,000 aksara.'; end if;
  if coalesce(cardinality(p_company), 0) > 0 then
    select array_agg(id) into pilih from public.company where pemilik = u and not arkib and id = any(p_company);
    if coalesce(cardinality(pilih), 0) <> (select count(distinct x) from unnest(p_company) x) then raise exception 'Ada office yang tak dijumpai atau sudah ditutup.'; end if;
  else
    select array_agg(id) into pilih from public.company where pemilik = u and not arkib;
    if pilih is null then raise exception 'Buka office dulu.'; end if;
    if cardinality(pilih) > 1 then pilih := null; end if;
  end if;
  insert into public.umum (pemilik, teks, status) values (u, t, case when pilih is null then 'beratur' else 'siap' end) returning id into v;
  if pilih is not null then
    insert into public.tugas (company_id, pemilik, staf, teks, jenis, umum_id) select id, u, dalaman.ketua(staf), t, 'arahan', v from public.company where id = any(pilih) order by dibuat;
  end if;
  return v;
end $$;
create function public.urus_umum(p_id bigint, p_buat text) returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_buat = 'batal' then update public.umum set status = 'batal' where id = p_id and pemilik = auth.uid() and status in ('beratur','kerja','gagal');
  elsif p_buat = 'semula' then update public.umum set status = 'beratur', ralat = null, cubaan = 0 where id = p_id and pemilik = auth.uid() and status = 'gagal';
  else raise exception 'Pilihan tak sah.'; end if;
  if not found then raise exception 'Arahan ini sudah diagihkan atau dibatalkan.'; end if;
end $$;
create function public.ajar(p_company uuid, p_staf text, p_teks text) returns bigint language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid(); k text := btrim(regexp_replace(coalesce(p_teks, ''), '\s+', ' ', 'g')); s text := nullif(p_staf, ''); v bigint;
begin
  if not exists (select 1 from public.company where id = p_company and pemilik = u and not arkib) then raise exception 'Office ini tak dijumpai atau sudah ditutup.'; end if;
  if s is not null and not dalaman.ada_staf(p_company, s) then raise exception 'Staf ini tiada dalam office.'; end if;
  if char_length(k) not between 3 and 500 then raise exception 'Tulis satu perkara, antara 3 hingga 500 aksara.'; end if;
  if (select count(*) from public.ilmu where company_id = p_company and staf is not distinct from s and status = 'aktif') >= 40 then raise exception 'Sudah ada 40 ilmu di sini. Buang yang lama dulu.'; end if;
  if exists (select 1 from public.ilmu where company_id = p_company and staf is not distinct from s and lower(teks) = lower(k) and status = 'aktif') then raise exception 'Ini sudah diajar.'; end if;
  insert into public.ilmu (company_id, pemilik, staf, teks, sumber, status) values (p_company, u, s, k, 'bos', 'aktif') returning id into v;
  return v;
end $$;
create function public.urus_ilmu(p_id bigint, p_buat text) returns void language plpgsql security definer set search_path = '' as $$
declare i public.ilmu;
begin
  select * into i from public.ilmu where id = p_id and pemilik = auth.uid() for update;
  if not found then raise exception 'Ilmu ini tak dijumpai.'; end if;
  if p_buat = 'terima' and i.status = 'cadang' then
    update public.ilmu set status = 'buang' where id = any(i.ganti) and company_id = i.company_id and staf is not distinct from i.staf and status = 'aktif';
    if (select count(*) from public.ilmu where company_id = i.company_id and staf is not distinct from i.staf and status = 'aktif') >= 40 then raise exception 'Pekerja ini sudah ada 40 ilmu. Buang yang lama dulu.'; end if;
    update public.ilmu set status = 'aktif' where id = p_id;
  elsif p_buat = 'tolak' and i.status = 'cadang' then update public.ilmu set status = 'tolak' where id = p_id;
  elsif p_buat = 'buang' and i.status = 'aktif' then update public.ilmu set status = 'buang' where id = p_id;
  else raise exception 'Ilmu ini sudah diputuskan.'; end if;
end $$;
create or replace function public.buat_tugas(p_company uuid, p_staf text, p_teks text, p_jenis text default 'tugas') returns bigint language plpgsql security invoker set search_path = '' as $$
declare c public.company; v bigint;
begin
  select * into c from public.company where id = p_company and not arkib;
  if not found then raise exception 'Office ini tak dijumpai atau sudah diarkib.'; end if;
  if p_jenis not in ('tugas','arahan','report','latihan') then raise exception 'Jenis tugas tak sah.'; end if;
  if not exists (select 1 from jsonb_array_elements(c.staf) s where s->>'id' = p_staf) then raise exception 'Staf ini tiada dalam office.'; end if;
  if p_jenis = 'report' and exists (select 1 from public.tugas where company_id = p_company and jenis = 'report' and status in ('beratur','kerja')) then return null; end if;
  if p_jenis = 'latihan' and exists (select 1 from public.tugas where company_id = p_company and staf = p_staf and jenis = 'latihan' and status in ('beratur','kerja')) then raise exception 'Pekerja ini sedang berlatih.'; end if;
  insert into public.tugas (company_id, staf, teks, jenis) values (p_company, p_staf, btrim(p_teks), p_jenis) returning id into v;
  return v;
end $$;
-- Kerja yang bos luluskan, dikira untuk staf yang buat (termasuk bahagian dalam arahan).
create function dalaman.prestasi() returns table (c uuid, staf text, lulus bigint, sekali bigint) language sql stable security invoker set search_path = '' as $$
  select t.company_id, t.staf, count(*), count(*) filter (where coalesce(i.bil_baiki, t.bil_baiki) = 0) from public.tugas t left join public.tugas i on i.id = t.induk
    where (t.jenis in ('tugas','arahan') and t.status = 'lulus') or (t.jenis = 'pecahan' and t.status = 'siap' and i.status = 'lulus') group by 1, 2 $$;
create or replace function public.keadaan() returns jsonb language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object(
    'no', coalesce((select no from public.denyut), 0),
    'pc', public.nadi()->'pc',
    'company', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'nama', nama, 'jenis', jenis, 'warna', warna, 'profil', profil, 'staf', staf, 'arkib', arkib, 'report', report, 'reportMasa', dalaman.ms(report_masa)) order by dibuat) from public.company), '[]'),
    'tugas', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'c', t.company_id, 'jenis', t.jenis, 'induk', t.induk, 'u', t.umum_id, 'staf', t.staf, 'teks', t.teks, 'status', t.status, 'nota', t.nota,
        'hasil', case when t.status in ('semak','gagal') then t.hasil end, 'adaHasil', t.hasil is not null, 'ralat', t.ralat, 'buat', t.buat, 'masa', dalaman.ms(t.masa), 'mula', dalaman.ms(t.mula), 'siap', dalaman.ms(t.siap)) order by t.id)
      from (select * from public.tugas where status in ('beratur','kerja','tunggu','semak','gagal') union (select * from public.tugas where status in ('siap','lulus','buang','batal') order by id desc limit 200)) t), '[]'),
    'umum', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'teks', teks, 'status', status, 'ralat', ralat, 'masa', dalaman.ms(masa)) order by id) from (select * from public.umum where status <> 'batal' order by id desc limit 20) g), '[]'),
    'ilmu', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'c', company_id, 'staf', staf, 'teks', teks, 'sebab', sebab, 'sumber', sumber, 'status', status, 'ganti', ganti, 'masa', dalaman.ms(masa)) order by id) from public.ilmu where status = 'aktif' or status = 'cadang' and sumber = 'latihan'), '[]'),
    'prestasi', coalesce((select jsonb_agg(to_jsonb(p)) from dalaman.prestasi() p), '[]'),
    'log', coalesce((select jsonb_agg(jsonb_build_object('c', company_id, 'staf', staf, 'teks', teks, 'masa', dalaman.ms(masa)) order by id) from (select * from public.log order by id desc limit 150) l), '[]'),
    'angka', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'c', company_id, 'nama', nama, 'nilai', nilai, 'unit', unit, 'masa', dalaman.ms(masa)) order by id) from (select *, row_number() over (partition by company_id, nama order by id desc) n from public.angka) a where n <= 2), '[]'),
    'saluran', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'servis', servis, 'nama', nama, 'sedia', sedia, 'peringatan', peringatan, 'nota', nota, 'c', company_id) order by servis, nama) from public.saluran), '[]'),
    'pos', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'c', p.company_id, 'staf', p.staf, 'fail', p.fail, 'kapsyen', p.kapsyen, 'saluran', p.saluran, 'mula', dalaman.ms(p.masa), 'ai', p.ai, 'status', p.status, 'hasil', p.hasil, 'ralat', p.ralat, 'masa', dalaman.ms(p.dibuat)) order by p.id)
      from (select * from public.pos where status in ('draf','beratur','naik','dijadual','gagal','padam') union (select * from public.pos where status in ('siap','batal') order by id desc limit 60)) p), '[]'))
$$;

-- ---------- Untuk PC ----------
-- Latihan sendiri bila PC tak ada kerja: satu pekerja sehari bagi setiap office, dan hanya yang sudah buat kerja baru sejak latihan lepas.
create function dalaman.latih_sendiri(p_pemilik uuid) returns void language plpgsql security definer set search_path = '' as $$
declare c record; s text;
begin
  if exists (select 1 from public.tugas where pemilik = p_pemilik and status in ('beratur','kerja')) or exists (select 1 from public.umum where pemilik = p_pemilik and status in ('beratur','kerja')) then return; end if;
  if not pg_try_advisory_xact_lock(hashtext('latih' || p_pemilik)) then return; end if;
  for c in select id, staf from public.company k where pemilik = p_pemilik and not arkib and profil->>'latih' is distinct from 'mati'
      and not exists (select 1 from public.tugas where company_id = k.id and jenis = 'latihan' and masa > now() - interval '20 hours') order by dibuat loop
    select x.id into s from (select e->>'id' id from jsonb_array_elements(c.staf) e) x
      cross join lateral (select coalesce(max(masa), '-infinity') lepas from public.tugas where company_id = c.id and staf = x.id and jenis = 'latihan') l
      where exists (select 1 from public.tugas t where t.company_id = c.id and t.staf = x.id and t.jenis in ('tugas','arahan','pecahan') and t.status in ('siap','semak','lulus','buang') and t.siap > l.lepas)
      order by l.lepas, x.id limit 1;
    if s is not null then insert into public.tugas (company_id, pemilik, staf, teks, jenis) values (c.id, p_pemilik, s, 'Latihan harian', 'latihan'); return; end if;
  end loop;
end $$;
create or replace function public.pc_mula(p_token text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v public.pc := dalaman.sah(p_token);
begin
  -- kerja yang terhenti sebab PC ditutup: cuba semula, tapi jangan berulang tanpa henti
  update public.tugas set status = case when cubaan >= 3 then 'gagal' else 'beratur' end, ralat = case when cubaan >= 3 then 'Kerja ini terhenti 3 kali kerana PC ditutup.' end, buat = null
    where pc_id = v.id and status = 'kerja' and jenis <> 'pecahan';
  update public.tugas set status = 'beratur', buat = null where pc_id = v.id and status = 'kerja' and jenis = 'pecahan';
  update public.umum set status = case when cubaan >= 3 then 'gagal' else 'beratur' end, ralat = case when cubaan >= 3 then 'Arahan ini terhenti 3 kali kerana PC ditutup.' end where pc_id = v.id and status = 'kerja';
  perform dalaman.pulih_pos(v.id);
  update public.pc set nampak = now() where id = v.id;
  return jsonb_build_object('nama', v.nama);
end $$;
create or replace function public.buang_pc(p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.pc where id = p_id and pemilik = auth.uid()) then raise exception 'PC ini tak dijumpai.'; end if;
  update public.tugas set status = 'beratur', buat = null where pc_id = p_id and status = 'kerja';
  update public.umum set status = 'beratur' where pc_id = p_id and status = 'kerja';
  perform dalaman.pulih_pos(p_id);
  delete from public.pc where id = p_id;
end $$;
create function public.pc_umum_ambil(p_token text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v public.pc := dalaman.sah(p_token); g public.umum;
begin
  select * into g from public.umum where pemilik = v.pemilik and status = 'beratur' order by id limit 1 for update skip locked;
  if not found then return null; end if;
  update public.umum set status = 'kerja', pc_id = v.id, cubaan = cubaan + 1, ralat = null where id = g.id;
  -- pembahagi hanya nampak nama, jenis dan department setiap office, bukan data dalamannya
  return jsonb_build_object('id', g.id, 'teks', g.teks, 'company', (select jsonb_agg(jsonb_build_object('id', c.id, 'nama', c.nama, 'jenis', c.jenis, 'jual', left(c.profil->>'jual', 300),
    'jabatan', (select string_agg(distinct s->>'jabatan', ', ') from jsonb_array_elements(c.staf) s)) order by c.dibuat) from public.company c where c.pemilik = v.pemilik and not c.arkib));
end $$;
create function public.pc_umum_siap(p_token text, p_id bigint, p_ralat text, p_agihan jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare v public.pc := dalaman.sah(p_token); n int := 0;
begin
  perform 1 from public.umum where id = p_id and pc_id = v.id and status = 'kerja' for update;
  if not found then return; end if;
  if p_ralat is null and jsonb_typeof(p_agihan) = 'array' then
    insert into public.tugas (company_id, pemilik, staf, teks, jenis, umum_id)
      select distinct on (c.id) c.id, c.pemilik, dalaman.ketua(c.staf), left(btrim(a->>'tugas'), 8000), 'arahan', p_id
        from jsonb_array_elements(p_agihan) a join public.company c on c.id::text = a->>'company' where c.pemilik = v.pemilik and not c.arkib and nullif(btrim(a->>'tugas'), '') is not null;
    get diagnostics n = row_count;
  end if;
  update public.umum set status = case when n > 0 then 'siap' else 'gagal' end, ralat = case when n = 0 then left(coalesce(p_ralat, 'Sistem tak pasti office mana yang sesuai. Pilih office sendiri dan hantar semula.'), 1000) end where id = p_id;
end $$;
create or replace function public.pc_ambil(p_token text, p_had int, p_berjalan bigint[], p_claude boolean) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v public.pc := dalaman.sah(p_token); t public.tugas; c public.company; ambil jsonb := '[]';
begin
  update public.pc set nampak = now(), claude = p_claude where id = v.id;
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
  return jsonb_build_object('tugas', ambil, 'umum', exists (select 1 from public.umum where pemilik = v.pemilik and status = 'beratur'),
    'henti', coalesce((select jsonb_agg(x) from unnest(coalesce(p_berjalan, '{}')) x where not exists (select 1 from public.tugas q where q.id = x and q.pc_id = v.id and q.status = 'kerja')), '[]'));
end $$;
create or replace function public.pc_siap(p_token text, p_id bigint, p_ok boolean, p_hasil text, p_ralat text, p_rancangan jsonb default null) returns void language plpgsql security definer set search_path = '' as $$
declare v public.pc := dalaman.sah(p_token); t public.tugas; i public.tugas; r jsonb; n int := 0; baki int; ok int; semua int;
begin
  select * into t from public.tugas where id = p_id and pc_id = v.id and status = 'kerja' for update;
  if not found then return; end if;
  update public.tugas set siap = now(), buat = null, nota = case when p_ok then null else nota end, ralat = case when not p_ok then left(p_ralat, 2000) end,
    hasil = case when p_ok and p_rancangan is null then left(p_hasil, 200000) else hasil end,
    status = case when not p_ok then 'gagal' when t.jenis = 'report' then 'lulus' when t.jenis in ('pecahan','latihan') then 'siap' else 'semak' end where id = t.id;
  if p_ok and t.jenis = 'report' then update public.company set report = left(p_hasil, 20000), report_masa = now() where id = t.company_id; end if;
  if p_ok and t.jenis = 'arahan' and t.fasa = 'rancang' and jsonb_typeof(p_rancangan) = 'array' then
    for r in select value from jsonb_array_elements(p_rancangan) limit 3 loop
      if exists (select 1 from public.company c, jsonb_array_elements(c.staf) s where c.id = t.company_id and s->>'id' = r->>'staf') and r->>'staf' <> t.staf and nullif(btrim(r->>'tugas'), '') is not null then
        insert into public.tugas (company_id, pemilik, jenis, induk, staf, teks) values (t.company_id, t.pemilik, 'pecahan', t.id, r->>'staf', left(btrim(r->>'tugas'), 8000));
        n := n + 1;
      end if;
    end loop;
    if n = 0 then update public.tugas set status = 'gagal', ralat = 'Ketua tak dapat agihkan kerja ini. Cuba tulis arahan dengan lebih jelas.' where id = t.id;
    else update public.tugas set status = 'tunggu', fasa = 'kumpul' where id = t.id;
      insert into public.log (company_id, pemilik, staf, teks) values (t.company_id, t.pemilik, t.staf, 'agihkan kerja kepada ' || n || ' staf: ' || t.teks); return; end if;
  end if;
  if t.jenis = 'pecahan' then
    select * into i from public.tugas where id = t.induk for update;
    if i.status = 'tunggu' then
      select count(*) filter (where status in ('beratur','kerja')), count(*) filter (where status = 'siap'), count(*) into baki, ok, semua from public.tugas where induk = i.id and status <> 'batal';
      if baki = 0 and ok = 0 then update public.tugas set status = 'gagal', siap = now(), ralat = left(p_ralat, 2000) where id = i.id;
      elsif baki = 0 and semua = 1 then update public.tugas set status = 'semak', siap = now(), hasil = left(p_hasil, 200000) where id = i.id;
        insert into public.log (company_id, pemilik, staf, teks) values (i.company_id, i.pemilik, i.staf, 'siap, tunggu bos: ' || i.teks); return;
      elsif baki = 0 then update public.tugas set status = 'beratur' where id = i.id; end if;
    end if;
  end if;
  insert into public.log (company_id, pemilik, staf, teks) values (t.company_id, t.pemilik, t.staf,
    case when not p_ok then 'gagal: ' when t.jenis = 'report' then 'siapkan report: ' when t.jenis = 'latihan' then 'habis berlatih: ' when t.jenis = 'pecahan' then 'siap bahagian dia: ' else 'siap, tunggu bos: ' end || t.teks);
end $$;

revoke all on function public.arahan_umum(text, uuid[]), public.urus_umum(bigint, text), public.ajar(uuid, text, text), public.urus_ilmu(bigint, text), public.pc_umum_ambil(text), public.pc_umum_siap(text, bigint, text, jsonb) from public, anon, authenticated;
revoke all on function dalaman.ketua(jsonb), dalaman.ada_staf(uuid, text), dalaman.petik_ilmu(), dalaman.prestasi(), dalaman.latih_sendiri(uuid) from public;
grant execute on function dalaman.prestasi() to authenticated;
grant execute on function public.arahan_umum(text, uuid[]), public.urus_umum(bigint, text), public.ajar(uuid, text, text), public.urus_ilmu(bigint, text) to authenticated;
grant execute on function public.pc_umum_ambil(text), public.pc_umum_siap(text, bigint, text, jsonb) to anon;
