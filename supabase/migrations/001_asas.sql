-- Pejabat AI: satu company = satu office. Semua baris dimiliki seorang pengguna dan dikunci dengan RLS.
create schema if not exists dalaman;
revoke all on schema dalaman from public, anon, authenticated;

create table public.company (
  id uuid primary key default gen_random_uuid(),
  pemilik uuid not null default auth.uid() references auth.users(id) on delete cascade,
  nama text not null check (char_length(btrim(nama)) between 1 and 80),
  jenis text not null default 'umum' check (jenis ~ '^[a-z-]{1,30}$'),
  warna text not null default '#c92f28' check (warna ~ '^#[0-9a-fA-F]{6}$'),
  profil jsonb not null default '{}' check (jsonb_typeof(profil) = 'object' and pg_column_size(profil) < 60000),
  staf jsonb not null default '[]' check (jsonb_typeof(staf) = 'array' and jsonb_array_length(staf) between 1 and 15 and pg_column_size(staf) < 100000),
  arkib boolean not null default false,
  report text, report_masa timestamptz,
  dibuat timestamptz not null default now()
);
create table public.pc (
  id uuid primary key default gen_random_uuid(),
  pemilik uuid not null default auth.uid() references auth.users(id) on delete cascade,
  nama text not null default 'PC' check (char_length(nama) <= 60),
  token_hash bytea not null unique,
  claude boolean not null default false,
  nampak timestamptz,
  dibuat timestamptz not null default now()
);
create table public.tugas (
  id bigint generated always as identity primary key,
  company_id uuid not null references public.company(id) on delete cascade,
  pemilik uuid not null default auth.uid() references auth.users(id) on delete cascade,
  jenis text not null default 'tugas' check (jenis in ('tugas','arahan','pecahan','report')),
  fasa text not null default 'rancang' check (fasa in ('rancang','kumpul')),
  induk bigint references public.tugas(id) on delete cascade,
  staf text not null check (staf ~ '^[a-z0-9-]{1,40}$'),
  teks text not null check (char_length(btrim(teks)) between 1 and 8000),
  status text not null default 'beratur' check (status in ('beratur','kerja','tunggu','semak','gagal','siap','lulus','buang','batal')),
  nota text check (char_length(nota) <= 4000),
  hasil text, ralat text, buat text,
  pc_id uuid references public.pc(id) on delete set null,
  cubaan int not null default 0,
  masa timestamptz not null default now(), mula timestamptz, siap timestamptz
);
create table public.log (
  id bigint generated always as identity primary key,
  company_id uuid not null references public.company(id) on delete cascade,
  pemilik uuid not null default auth.uid() references auth.users(id) on delete cascade,
  staf text, teks text not null, masa timestamptz not null default now()
);
create table public.angka (
  id bigint generated always as identity primary key,
  company_id uuid not null references public.company(id) on delete cascade,
  pemilik uuid not null default auth.uid() references auth.users(id) on delete cascade,
  nama text not null check (char_length(btrim(nama)) between 1 and 60),
  nilai numeric not null, unit text not null default '' check (char_length(unit) <= 12),
  masa timestamptz not null default now()
);
create table public.denyut (pemilik uuid primary key, no bigint not null default 1);

create index on public.company (pemilik);
create index on public.pc (pemilik);
create index on public.tugas (pemilik, status);
create index on public.tugas (company_id, id desc);
create index on public.tugas (induk);
create index on public.tugas (pc_id);
create index on public.log (pemilik, id desc);
create index on public.log (company_id);
create index on public.angka (company_id, nama, id desc);
create index on public.angka (pemilik);

alter table public.company enable row level security;
alter table public.pc enable row level security;
alter table public.tugas enable row level security;
alter table public.log enable row level security;
alter table public.angka enable row level security;
alter table public.denyut enable row level security;

revoke all on public.company, public.pc, public.tugas, public.log, public.angka, public.denyut from anon, authenticated;
grant select, insert, update on public.company to authenticated;
grant select, insert, delete on public.angka to authenticated;
grant select, insert on public.log to authenticated;
grant select, insert, update on public.tugas to authenticated;
grant select (id, pemilik, nama, claude, nampak, dibuat) on public.pc to authenticated;
grant select on public.denyut to authenticated;

create policy milik on public.company for all to authenticated using (pemilik = (select auth.uid())) with check (pemilik = (select auth.uid()));
create policy milik on public.pc for select to authenticated using (pemilik = (select auth.uid()));
create policy milik on public.denyut for select to authenticated using (pemilik = (select auth.uid()));
create policy milik on public.tugas for all to authenticated using (pemilik = (select auth.uid()))
  with check (pemilik = (select auth.uid()) and exists (select 1 from public.company c where c.id = company_id and c.pemilik = (select auth.uid())));
create policy milik on public.log for all to authenticated using (pemilik = (select auth.uid()))
  with check (pemilik = (select auth.uid()) and exists (select 1 from public.company c where c.id = company_id and c.pemilik = (select auth.uid())));
create policy milik on public.angka for all to authenticated using (pemilik = (select auth.uid()))
  with check (pemilik = (select auth.uid()) and exists (select 1 from public.company c where c.id = company_id and c.pemilik = (select auth.uid())));

-- Nombor yang naik setiap kali ada perubahan, supaya halaman hanya muat turun bila perlu.
create function dalaman.denyut() returns trigger language plpgsql security definer set search_path = '' as $$
declare u uuid := case when tg_op = 'DELETE' then old.pemilik else new.pemilik end;
begin
  insert into public.denyut as d (pemilik) values (u) on conflict (pemilik) do update set no = d.no + 1;
  return null;
end $$;
create trigger denyut after insert or update or delete on public.company for each row execute function dalaman.denyut();
create trigger denyut after insert or delete or update of status, hasil, nota, fasa on public.tugas for each row execute function dalaman.denyut();
create trigger denyut after insert or delete on public.angka for each row execute function dalaman.denyut();
create trigger denyut after insert or delete on public.pc for each row execute function dalaman.denyut();

create function dalaman.ms(t timestamptz) returns bigint language sql immutable set search_path = '' as $$ select (extract(epoch from t) * 1000)::bigint $$;
grant usage on schema dalaman to authenticated;
revoke all on all functions in schema dalaman from public;
grant execute on function dalaman.ms(timestamptz) to authenticated;

-- ---------- Untuk halaman (ikut RLS pengguna) ----------
create function public.nadi() returns jsonb language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object(
    'no', coalesce((select no from public.denyut), 0),
    'pc', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'nama', nama, 'claude', claude, 'hidup', coalesce(nampak > now() - interval '40 seconds', false), 'nampak', dalaman.ms(nampak)) order by dibuat) from public.pc), '[]'),
    'buat', coalesce((select jsonb_object_agg(id, buat) from public.tugas where status = 'kerja' and buat is not null), '{}'))
$$;
create function public.keadaan() returns jsonb language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object(
    'no', coalesce((select no from public.denyut), 0),
    'pc', public.nadi()->'pc',
    'company', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'nama', nama, 'jenis', jenis, 'warna', warna, 'profil', profil, 'staf', staf, 'arkib', arkib, 'report', report, 'reportMasa', dalaman.ms(report_masa)) order by dibuat) from public.company), '[]'),
    'tugas', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'c', t.company_id, 'jenis', t.jenis, 'induk', t.induk, 'staf', t.staf, 'teks', t.teks, 'status', t.status, 'nota', t.nota,
        'hasil', case when t.status in ('semak','gagal') then t.hasil end, 'adaHasil', t.hasil is not null, 'ralat', t.ralat, 'buat', t.buat, 'masa', dalaman.ms(t.masa), 'mula', dalaman.ms(t.mula), 'siap', dalaman.ms(t.siap)) order by t.id)
      from (select * from public.tugas where status in ('beratur','kerja','tunggu','semak','gagal') union (select * from public.tugas where status in ('siap','lulus','buang','batal') order by id desc limit 200)) t), '[]'),
    'log', coalesce((select jsonb_agg(jsonb_build_object('c', company_id, 'staf', staf, 'teks', teks, 'masa', dalaman.ms(masa)) order by id) from (select * from public.log order by id desc limit 150) l), '[]'),
    'angka', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'c', company_id, 'nama', nama, 'nilai', nilai, 'unit', unit, 'masa', dalaman.ms(masa)) order by id) from (select *, row_number() over (partition by company_id, nama order by id desc) n from public.angka) a where n <= 2), '[]'))
$$;
create function public.buat_tugas(p_company uuid, p_staf text, p_teks text, p_jenis text default 'tugas') returns bigint language plpgsql security invoker set search_path = '' as $$
declare c public.company; v bigint;
begin
  select * into c from public.company where id = p_company and not arkib;
  if not found then raise exception 'Office ini tak dijumpai atau sudah diarkib.'; end if;
  if p_jenis not in ('tugas','arahan','report') then raise exception 'Jenis tugas tak sah.'; end if;
  if not exists (select 1 from jsonb_array_elements(c.staf) s where s->>'id' = p_staf) then raise exception 'Staf ini tiada dalam office.'; end if;
  if p_jenis = 'report' and exists (select 1 from public.tugas where company_id = p_company and jenis = 'report' and status in ('beratur','kerja')) then return null; end if;
  insert into public.tugas (company_id, staf, teks, jenis) values (p_company, p_staf, btrim(p_teks), p_jenis) returning id into v;
  return v;
end $$;
create function public.putuskan(p_id bigint, p_keputusan text, p_nota text default '') returns void language plpgsql security invoker set search_path = '' as $$
declare t public.tugas; n text := nullif(btrim(coalesce(p_nota, '')), '');
begin
  select * into t from public.tugas where id = p_id and status in ('semak','gagal') and jenis <> 'pecahan' for update;
  if not found then raise exception 'Kerja ini bukan lagi dalam semakan.'; end if;
  if p_keputusan = 'lulus' and t.status = 'semak' then
    update public.tugas set status = 'lulus' where id = p_id;
  elsif p_keputusan = 'buang' then
    update public.tugas set status = 'buang' where id = p_id;
  elsif p_keputusan = 'baiki' and t.status = 'semak' then
    if n is null then raise exception 'Tulis apa yang perlu dibaiki.'; end if;
    update public.tugas set status = 'beratur', nota = n, cubaan = 0 where id = p_id;
  elsif p_keputusan = 'baiki' then -- cuba semula dari awal
    update public.tugas set status = 'batal' where induk = p_id;
    update public.tugas set status = 'beratur', fasa = case when nota is null then 'rancang' else fasa end, ralat = null, cubaan = 0 where id = p_id;
  else raise exception 'Keputusan tak sah.'; end if;
  insert into public.log (company_id, staf, teks) values (t.company_id, t.staf, case p_keputusan when 'lulus' then 'diluluskan bos: ' || t.teks when 'buang' then 'dibuang: ' || t.teks else case when n is null then 'cuba semula: ' || t.teks else 'diminta baiki: ' || n end end);
end $$;
create function public.batalkan(p_id bigint) returns void language plpgsql security invoker set search_path = '' as $$
declare t public.tugas;
begin
  update public.tugas set status = 'batal' where id = p_id and status in ('beratur','kerja','tunggu') and jenis <> 'pecahan' returning * into t;
  if not found then raise exception 'Kerja ini sudah tamat.'; end if;
  update public.tugas set status = 'batal' where induk = p_id and status in ('beratur','kerja');
  insert into public.log (company_id, staf, teks) values (t.company_id, t.staf, 'dibatalkan: ' || t.teks);
end $$;

-- ---------- Sambungan PC: token hanya ditunjuk sekali, pangkalan data simpan hash sahaja ----------
create function public.cipta_pc(p_nama text) returns text language plpgsql security definer set search_path = '' as $$
declare k text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
begin
  if auth.uid() is null then raise exception 'Log masuk dulu.'; end if;
  if (select count(*) from public.pc where pemilik = auth.uid()) >= 5 then raise exception 'Had 5 PC. Putuskan yang lama dulu.'; end if;
  insert into public.pc (pemilik, nama, token_hash) values (auth.uid(), coalesce(nullif(left(btrim(p_nama), 60), ''), 'PC'), sha256(convert_to(k, 'UTF8')));
  return k;
end $$;
create function public.buang_pc(p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.pc where id = p_id and pemilik = auth.uid()) then raise exception 'PC ini tak dijumpai.'; end if;
  update public.tugas set status = 'beratur', buat = null where pc_id = p_id and status = 'kerja';
  delete from public.pc where id = p_id;
end $$;

create function dalaman.sah(p_token text) returns public.pc language plpgsql stable security definer set search_path = '' as $$
declare v public.pc;
begin
  select * into v from public.pc where token_hash = sha256(convert_to(coalesce(p_token, ''), 'UTF8'));
  if not found then raise exception 'SAMBUNGAN_TAK_SAH'; end if;
  return v;
end $$;
create function public.pc_mula(p_token text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v public.pc := dalaman.sah(p_token);
begin
  -- kerja yang terhenti sebab PC ditutup: cuba semula, tapi jangan berulang tanpa henti
  update public.tugas set status = case when cubaan >= 3 then 'gagal' else 'beratur' end, ralat = case when cubaan >= 3 then 'Kerja ini terhenti 3 kali kerana PC ditutup.' end, buat = null
    where pc_id = v.id and status = 'kerja' and jenis <> 'pecahan';
  update public.tugas set status = 'beratur', buat = null where pc_id = v.id and status = 'kerja' and jenis = 'pecahan';
  update public.pc set nampak = now() where id = v.id;
  return jsonb_build_object('nama', v.nama);
end $$;
create function public.pc_ambil(p_token text, p_had int, p_berjalan bigint[], p_claude boolean) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v public.pc := dalaman.sah(p_token); t public.tugas; c public.company; ambil jsonb := '[]';
begin
  update public.pc set nampak = now(), claude = p_claude where id = v.id;
  for i in 1..least(greatest(p_had, 0), 4) loop
    select q.* into t from public.tugas q join public.company k on k.id = q.company_id
      where q.pemilik = v.pemilik and q.status = 'beratur' and not k.arkib
        and not exists (select 1 from public.tugas s where s.company_id = q.company_id and s.staf = q.staf and s.status = 'kerja')
      order by (q.jenis = 'report'), q.id limit 1 for update of q skip locked;
    exit when not found;
    update public.tugas set status = 'kerja', mula = now(), pc_id = v.id, buat = 'baru mula', cubaan = cubaan + 1, ralat = null where id = t.id;
    select * into c from public.company where id = t.company_id;
    if t.nota is null and t.fasa = 'rancang' then insert into public.log (company_id, pemilik, staf, teks) values (t.company_id, t.pemilik, t.staf, 'mula kerja: ' || t.teks); end if;
    ambil := ambil || jsonb_build_array(jsonb_build_object(
      'id', t.id, 'jenis', t.jenis, 'fasa', t.fasa, 'staf', t.staf, 'teks', t.teks, 'nota', t.nota, 'hasil', t.hasil,
      'company', jsonb_build_object('id', c.id, 'nama', c.nama, 'jenis', c.jenis, 'profil', c.profil, 'staf', c.staf),
      'anak', coalesce((select jsonb_agg(jsonb_build_object('staf', a.staf, 'teks', a.teks, 'hasil', a.hasil, 'ralat', a.ralat) order by a.id) from public.tugas a where a.induk = t.id and a.status in ('siap','gagal')), '[]'),
      'angka', coalesce((select jsonb_agg(jsonb_build_object('nama', nama, 'nilai', nilai, 'unit', unit, 'tarikh', (masa at time zone 'Asia/Kuala_Lumpur')::date) order by nama, id) from (select *, row_number() over (partition by nama order by id desc) n from public.angka where company_id = c.id) a where n <= 8), '[]'),
      'kerja', coalesce((select jsonb_agg(jsonb_build_object('staf', staf, 'teks', left(teks, 200), 'status', status, 'ralat', left(ralat, 200), 'tarikh', (masa at time zone 'Asia/Kuala_Lumpur')::date) order by id) from (select * from public.tugas where company_id = c.id and jenis in ('tugas','arahan') order by id desc limit 25) k), '[]'),
      'lulus', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'teks', teks, 'hasil', hasil) order by id) from (select * from public.tugas where company_id = c.id and status = 'lulus' and jenis <> 'report' and hasil is not null order by id desc limit 8) k), '[]')));
  end loop;
  return jsonb_build_object('tugas', ambil, 'henti', coalesce((select jsonb_agg(x) from unnest(coalesce(p_berjalan, '{}')) x where not exists (select 1 from public.tugas q where q.id = x and q.pc_id = v.id and q.status = 'kerja')), '[]'));
end $$;
create function public.pc_buat(p_token text, p_id bigint, p_buat text) returns void language plpgsql security definer set search_path = '' as $$
declare v public.pc := dalaman.sah(p_token);
begin update public.tugas set buat = left(p_buat, 60) where id = p_id and pc_id = v.id and status = 'kerja'; end $$;
create function public.pc_siap(p_token text, p_id bigint, p_ok boolean, p_hasil text, p_ralat text, p_rancangan jsonb default null) returns void language plpgsql security definer set search_path = '' as $$
declare v public.pc := dalaman.sah(p_token); t public.tugas; i public.tugas; r jsonb; n int := 0; baki int; ok int; semua int;
begin
  select * into t from public.tugas where id = p_id and pc_id = v.id and status = 'kerja' for update;
  if not found then return; end if;
  update public.tugas set siap = now(), buat = null, nota = case when p_ok then null else nota end, ralat = case when not p_ok then left(p_ralat, 2000) end,
    hasil = case when p_ok and p_rancangan is null then left(p_hasil, 200000) else hasil end,
    status = case when not p_ok then 'gagal' when t.jenis = 'report' then 'lulus' when t.jenis = 'pecahan' then 'siap' else 'semak' end where id = t.id;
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
    case when not p_ok then 'gagal: ' when t.jenis = 'report' then 'siapkan report: ' when t.jenis = 'pecahan' then 'siap bahagian dia: ' else 'siap, tunggu bos: ' end || t.teks);
end $$;

-- ---------- Pendaftaran: satu akaun pemilik sahaja, dengan kod sekali guna ----------
create table dalaman.kod_daftar (hash bytea primary key, emel text);
create function public.tuntut_kod(p_kod text, p_emel text) returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from auth.users) then return false; end if;
  update dalaman.kod_daftar set emel = lower(btrim(p_emel)) where hash = sha256(convert_to(coalesce(p_kod, ''), 'UTF8'));
  return found;
end $$;
create function dalaman.kunci_daftar() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from auth.users) or not exists (select 1 from dalaman.kod_daftar where emel = lower(new.email)) then raise exception 'Pendaftaran ditutup.'; end if;
  return new;
end $$;
create trigger kunci_daftar before insert on auth.users for each row execute function dalaman.kunci_daftar();

revoke all on all functions in schema public from public, anon, authenticated;
revoke all on function dalaman.denyut(), dalaman.sah(text), dalaman.kunci_daftar() from public;
grant execute on function public.nadi(), public.keadaan(), public.buat_tugas(uuid, text, text, text), public.putuskan(bigint, text, text), public.batalkan(bigint), public.cipta_pc(text), public.buang_pc(uuid) to authenticated;
grant execute on function public.pc_mula(text), public.pc_ambil(text, int, bigint[], boolean), public.pc_buat(text, bigint, text), public.pc_siap(text, bigint, boolean, text, text, jsonb) to anon;
grant execute on function public.tuntut_kod(text, text) to service_role;
