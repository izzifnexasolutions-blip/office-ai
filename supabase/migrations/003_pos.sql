-- Pos media sosial melalui Buffer. Kunci Buffer tinggal di PC bos; pangkalan data hanya simpan senarai saluran, draf dan keputusan.
-- Satu saluran hanya milik satu office, jadi pos company tak boleh tersalah akaun.
create table public.saluran (
  pemilik uuid not null references auth.users(id) on delete cascade,
  id text not null check (id ~ '^[A-Za-z0-9_-]{1,64}$'),
  servis text not null check (servis in ('tiktok','instagram','facebook','threads')),
  nama text not null check (char_length(nama) <= 120),
  sedia boolean not null default true, peringatan boolean not null default false, nota text check (char_length(nota) <= 200),
  company_id uuid references public.company(id) on delete set null,
  primary key (pemilik, id)
);
create table public.pos (
  id bigint generated always as identity primary key,
  company_id uuid not null references public.company(id) on delete cascade,
  pemilik uuid not null references auth.users(id) on delete cascade,
  tugas_id bigint references public.tugas(id) on delete set null,
  staf text, fail text check (char_length(fail) <= 500),
  kapsyen text not null default '' check (char_length(kapsyen) <= 5000),
  saluran text[] not null default '{}', masa timestamptz, ai boolean not null default false,
  status text not null default 'draf' check (status in ('draf','beratur','naik','dijadual','siap','gagal','padam','batal','buang')),
  hasil jsonb not null default '{}', ralat text,
  pc_id uuid references public.pc(id) on delete set null,
  lulus timestamptz, semak timestamptz, bil_semak int not null default 0,
  dibuat timestamptz not null default now()
);
create table public.video (company_id uuid primary key references public.company(id) on delete cascade, pemilik uuid not null references auth.users(id) on delete cascade, senarai jsonb not null default '[]');
create index on public.saluran (company_id);
create index on public.pos (pemilik, status);
create index on public.pos (company_id, id desc);
create index on public.pos (tugas_id);
create index on public.pos (pc_id);
create index on public.video (pemilik);
alter table public.saluran enable row level security;
alter table public.pos enable row level security;
alter table public.video enable row level security;
revoke all on public.saluran, public.pos, public.video from anon, authenticated;
grant select on public.saluran, public.pos, public.video to authenticated;
create policy milik on public.saluran for select to authenticated using (pemilik = (select auth.uid()));
create policy milik on public.pos for select to authenticated using (pemilik = (select auth.uid()));
create policy milik on public.video for select to authenticated using (pemilik = (select auth.uid()));
create trigger denyut after insert or update or delete on public.saluran for each row execute function dalaman.denyut();
create trigger denyut after insert or delete or update of status, hasil on public.pos for each row execute function dalaman.denyut();

-- ---------- Draf daripada staf: blok ```pos dalam hasil yang sampai kepada bos ----------
create function dalaman.draf_pos() returns trigger language plpgsql security definer set search_path = '' as $$
declare h text := new.hasil; a int; b int; isi text; j jsonb; p jsonb; n int := 0; rosak boolean := false; m timestamptz;
begin
  if new.status = old.status or new.status not in ('semak','buang') then return new; end if;
  if new.status = 'buang' then update public.pos set status = 'buang' where tugas_id = new.id and status = 'draf'; return new; end if;
  if h is null or strpos(h, '```pos') = 0 then return new; end if;
  update public.pos set status = 'buang' where tugas_id = new.id and status = 'draf';
  loop
    a := strpos(h, '```pos'); exit when a = 0;
    isi := substr(h, a + 6); b := strpos(isi, '```');
    if b = 0 then h := left(h, a - 1); else h := left(h, a - 1) || substr(isi, b + 3); isi := left(isi, b - 1); end if;
    begin
      j := isi::jsonb; if jsonb_typeof(j) = 'object' then j := jsonb_build_array(j); end if;
      for p in select value from jsonb_array_elements(j) loop
        exit when n >= 10;
        begin m := nullif(p->>'masa', '')::timestamptz; exception when others then m := null; end;
        insert into public.pos (company_id, pemilik, tugas_id, staf, fail, kapsyen, saluran, masa, ai) values (new.company_id, new.pemilik, new.id, new.staf, nullif(left(btrim(p->>'fail'), 500), ''), left(btrim(coalesce(p->>'kapsyen', '')), 5000),
          coalesce((select array_agg(s.id) from public.saluran s where s.company_id = new.company_id and s.pemilik = new.pemilik and jsonb_typeof(p->'saluran') = 'array' and p->'saluran' ? s.id), '{}'), m, coalesce(p->>'ai', '') = 'true');
        n := n + 1;
      end loop;
    exception when others then rosak := true; end;
  end loop;
  new.hasil := btrim(h, E' \n') || case when n > 0 then E'\n\n' || n || ' draf pos sedia. Semak dan luluskan draf itu untuk pos.' else '' end || case when rosak then E'\n\nAda draf pos yang tak dapat dibaca. Minta staf baiki.' else '' end;
  return new;
end $$;
create trigger draf_pos before update of status on public.tugas for each row execute function dalaman.draf_pos();

-- ---------- Untuk halaman ----------
create function public.pasang_saluran(p_id text, p_company uuid) returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_company is not null and not exists (select 1 from public.company where id = p_company and pemilik = auth.uid()) then raise exception 'Office ini tak dijumpai.'; end if;
  if exists (select 1 from public.pos where pemilik = auth.uid() and p_id = any(saluran) and status in ('beratur','naik')) then raise exception 'Akaun ini ada pos yang sedang dihantar. Tunggu siap dulu.'; end if;
  update public.saluran set company_id = p_company where id = p_id and pemilik = auth.uid();
  if not found then raise exception 'Akaun ini tak dijumpai.'; end if;
end $$;
-- Bos luluskan tepat apa yang dia nampak: semua medan dihantar sekali, bukan ID sahaja.
create function public.lulus_pos(p_id bigint, p_company uuid, p_kapsyen text, p_fail text, p_saluran text[], p_masa timestamptz, p_ai boolean) returns bigint language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid(); v bigint := p_id; o public.pos; s public.saluran; k text := btrim(coalesce(p_kapsyen, '')); f text := nullif(btrim(coalesce(p_fail, '')), ''); pilih text[]; x text;
begin
  if not exists (select 1 from public.company where id = p_company and pemilik = u and not arkib) then raise exception 'Office ini tak dijumpai atau sudah ditutup.'; end if;
  select array_agg(distinct e) into pilih from unnest(p_saluran) e;
  if pilih is null then raise exception 'Pilih sekurang-kurangnya satu akaun.'; end if;
  if k = '' and f is null then raise exception 'Tulis kapsyen atau pilih video.'; end if;
  if f is not null and f !~* '\.(mp4|mov|m4v|webm|jpe?g|png|webp)$' then raise exception 'Fail mesti video (mp4, mov, m4v, webm) atau gambar (jpg, png, webp).'; end if;
  if p_masa is not null and (p_masa < now() - interval '1 minute' or p_masa > now() + interval '90 days') then raise exception 'Masa pos mesti dari sekarang hingga 90 hari lagi.'; end if;
  foreach x in array pilih loop
    select * into s from public.saluran where id = x and pemilik = u and company_id = p_company;
    if not found then raise exception 'Ada akaun yang bukan milik office ini.'; end if;
    if not s.sedia then raise exception '% (%) terputus di Buffer. Sambung semula di sana dulu.', s.nama, s.servis; end if;
    if f is null and s.servis in ('tiktok','instagram') then raise exception 'TikTok dan Instagram perlu video atau gambar.'; end if;
    if char_length(k) > (case s.servis when 'threads' then 500 when 'facebook' then 5000 else 2200 end) then raise exception 'Kapsyen terlalu panjang untuk %.', s.servis; end if;
  end loop;
  if v is null then
    insert into public.pos (company_id, pemilik, fail, kapsyen, saluran, masa, ai, status, lulus) values (p_company, u, f, k, pilih, p_masa, coalesce(p_ai, false), 'beratur', now()) returning id into v;
  else
    select * into o from public.pos where id = v and pemilik = u and company_id = p_company and status in ('draf','gagal') for update;
    if not found then raise exception 'Draf ini sudah dihantar atau dibuang.'; end if;
    foreach x in array pilih loop if o.hasil->x->>'status' in ('dijadual','siap') then raise exception 'Ada akaun yang sudah terima pos ini. Buang tanda pada akaun itu.'; end if; end loop;
    update public.pos set fail = f, kapsyen = k, saluran = pilih, masa = p_masa, ai = coalesce(p_ai, false), status = 'beratur', lulus = now(), ralat = null, hasil = hasil - pilih, pc_id = null, bil_semak = 0 where id = v;
  end if;
  insert into public.log (company_id, pemilik, staf, teks) values (p_company, u, coalesce(o.staf, 'bos'), 'pos diluluskan bos: ' || left(coalesce(nullif(k, ''), f), 120));
  return v;
end $$;
create function public.henti_pos(p_id bigint) returns void language plpgsql security definer set search_path = '' as $$
declare o public.pos; ada boolean;
begin
  select * into o from public.pos where id = p_id and pemilik = auth.uid() for update;
  if not found or o.status not in ('draf','gagal','beratur','naik','dijadual') then raise exception 'Pos ini tak boleh dibatalkan lagi.'; end if;
  ada := exists (select 1 from jsonb_each(o.hasil) e where e.value->>'status' = 'dijadual');
  if o.status = 'naik' and exists (select 1 from jsonb_each(o.hasil)) then raise exception 'Pos ini sedang dihantar. Tunggu sebentar.'; end if;
  update public.pos set status = case when ada then 'padam' when o.status in ('draf','gagal') then 'buang' else 'batal' end where id = p_id;
  insert into public.log (company_id, pemilik, staf, teks) values (o.company_id, o.pemilik, coalesce(o.staf, 'bos'), 'pos dibatalkan bos: ' || left(coalesce(nullif(o.kapsyen, ''), o.fail, ''), 120));
end $$;

-- ---------- Untuk PC ----------
create function dalaman.nilai_pos(p_hasil jsonb, p_saluran text[]) returns text language sql immutable set search_path = '' as $$
  select case when exists (select 1 from unnest(p_saluran) x where p_hasil->x is null) or exists (select 1 from jsonb_each(p_hasil) e where e.value->>'status' in ('gagal','tak-pasti','hantar')) then 'gagal'
    when exists (select 1 from jsonb_each(p_hasil) e where e.value->>'status' = 'dijadual') then 'dijadual'
    when exists (select 1 from jsonb_each(p_hasil) e where e.value->>'status' = 'siap') then 'siap' else 'batal' end $$;
-- PC mati di tengah jalan: yang belum sentuh Buffer cuba semula; yang tak pasti diserah kepada bos, supaya tiada pos berganda.
create function dalaman.pulih_pos(p_pc uuid) returns void language sql security definer set search_path = '' as $$
  update public.pos p set pc_id = null, hasil = h.baru, status = case when h.ragu then 'gagal' else 'beratur' end, ralat = case when h.ragu then 'PC terhenti semasa menghantar. Semak akaun itu sebelum cuba semula.' end
    from (select q.id, coalesce(jsonb_object_agg(e.key, case when e.value->>'status' = 'hantar' then e.value || '{"status":"tak-pasti"}' else e.value end) filter (where e.key is not null), '{}') baru, coalesce(bool_or(e.value->>'status' = 'hantar'), false) ragu
      from public.pos q left join lateral jsonb_each(q.hasil) e on true where q.pc_id = p_pc and q.status = 'naik' group by q.id) h where h.id = p.id $$;
create function public.pc_saluran(p_token text, p_senarai jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare v public.pc := dalaman.sah(p_token);
begin
  insert into public.saluran as s (pemilik, id, servis, nama, sedia, peringatan, nota)
    select v.pemilik, x->>'id', x->>'servis', left(x->>'nama', 120), coalesce((x->>'sedia')::boolean, true), coalesce((x->>'peringatan')::boolean, false), left(x->>'nota', 200) from (select value x from jsonb_array_elements(p_senarai) limit 60) l
    on conflict (pemilik, id) do update set servis = excluded.servis, nama = excluded.nama, sedia = excluded.sedia, peringatan = excluded.peringatan, nota = excluded.nota
      where (s.servis, s.nama, s.sedia, s.peringatan, s.nota) is distinct from (excluded.servis, excluded.nama, excluded.sedia, excluded.peringatan, excluded.nota);
  update public.saluran set sedia = false, nota = 'Tiada lagi di Buffer' where pemilik = v.pemilik and (sedia or nota is distinct from 'Tiada lagi di Buffer') and not exists (select 1 from jsonb_array_elements(p_senarai) x where x->>'id' = saluran.id);
end $$;
create function public.pc_video(p_token text, p_company uuid, p_senarai jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare v public.pc := dalaman.sah(p_token);
begin
  if jsonb_typeof(p_senarai) <> 'array' or pg_column_size(p_senarai) > 300000 or not exists (select 1 from public.company where id = p_company and pemilik = v.pemilik) then raise exception 'Senarai video tak sah.'; end if;
  insert into public.video (company_id, pemilik, senarai) values (p_company, v.pemilik, p_senarai) on conflict (company_id) do update set senarai = excluded.senarai;
end $$;
create function public.pc_pos_ambil(p_token text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v public.pc := dalaman.sah(p_token); o public.pos; r jsonb; sm jsonb;
begin
  -- jangan pos lewat: kalau PC tidur masa itu, bos pilih masa baru
  update public.pos set status = 'gagal', ralat = 'Masa pos sudah lepas kerana PC tak hidup. Pilih masa baru.' where pemilik = v.pemilik and status = 'beratur' and (masa < now() - interval '10 minutes' or masa is null and lulus < now() - interval '1 hour');
  select p.* into o from public.pos p join public.company c on c.id = p.company_id where p.pemilik = v.pemilik and p.status in ('padam','beratur') and not c.arkib order by (p.status = 'beratur'), p.masa nulls first, p.id limit 1 for update of p skip locked;
  if found then
    if o.status = 'beratur' then update public.pos set status = 'naik', pc_id = v.id where id = o.id; end if;
    select jsonb_build_object('id', o.id, 'padam', o.status = 'padam', 'fail', o.fail, 'kapsyen', o.kapsyen, 'saluran', to_jsonb(o.saluran), 'masa', o.masa, 'ai', o.ai, 'hasil', o.hasil, 'company', jsonb_build_object('id', c.id, 'nama', c.nama, 'profil', c.profil),
      'akaun', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'servis', s.servis, 'peringatan', s.peringatan)) from public.saluran s where s.company_id = c.id and s.id = any(o.saluran)), '[]')) into r from public.company c where c.id = o.company_id;
  end if;
  with giliran as (select id from public.pos where pemilik = v.pemilik and status in ('dijadual','gagal') and semak <= now() and bil_semak < 6 and exists (select 1 from jsonb_each(hasil) e where e.value->>'status' = 'dijadual') order by semak limit 5 for update skip locked),
    ubah as (update public.pos p set bil_semak = bil_semak + 1, semak = now() + (array[interval '8 minutes', '50 minutes', '5 hours', '18 hours', '2 days', '2 days'])[least(bil_semak + 1, 6)] from giliran g where g.id = p.id returning p.id, p.hasil)
    select jsonb_agg(jsonb_build_object('id', u.id, 'saluran', e.key, 'post', e.value->>'post')) into sm from ubah u, jsonb_each(u.hasil) e where e.value->>'status' = 'dijadual';
  return jsonb_build_object('pos', r, 'semak', coalesce(sm, '[]'), 'company', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'nama', nama, 'profil', profil)) from public.company c where pemilik = v.pemilik and not arkib and exists (select 1 from public.saluran s where s.company_id = c.id)), '[]'));
end $$;
-- Tanda keputusan satu akaun. Tanda 'hantar' mesti berjaya dulu sebelum PC panggil Buffer.
create function public.pc_pos_saluran(p_token text, p_id bigint, p_saluran text, p_hasil jsonb) returns boolean language plpgsql security definer set search_path = '' as $$
declare v public.pc := dalaman.sah(p_token); o public.pos; st text := p_hasil->>'status'; h jsonb;
begin
  select * into o from public.pos where id = p_id and pemilik = v.pemilik for update;
  if not found or st is null or st not in ('hantar','dijadual','siap','gagal','tak-pasti','dibatal') or not (p_saluran = any(o.saluran) or o.hasil ? p_saluran) then return false; end if;
  if (st = 'hantar' or o.status = 'naik') and (o.status <> 'naik' or o.pc_id is distinct from v.id) then return false; end if;
  if st = 'hantar' and o.hasil ? p_saluran then return false; end if;
  h := o.hasil || jsonb_build_object(p_saluran, jsonb_strip_nulls(jsonb_build_object('status', st, 'post', coalesce(left(p_hasil->>'post', 64), o.hasil->p_saluran->>'post'), 'pautan', case when p_hasil->>'pautan' ~ '^https://' then left(p_hasil->>'pautan', 500) end, 'ralat', left(p_hasil->>'ralat', 500))));
  update public.pos set hasil = h, status = case when o.status in ('naik','padam') then o.status else dalaman.nilai_pos(h, o.saluran) end where id = p_id;
  if st in ('siap','gagal','tak-pasti') then insert into public.log (company_id, pemilik, staf, teks) select o.company_id, o.pemilik, coalesce(o.staf, 'bos'), case st when 'siap' then 'pos sudah naik di ' when 'gagal' then 'pos tak naik di ' else 'tak pasti pos naik di ' end || s.servis || ': ' || left(coalesce(nullif(o.kapsyen, ''), o.fail, ''), 100) from public.saluran s where s.id = p_saluran and s.pemilik = v.pemilik; end if;
  return true;
end $$;
create function public.pc_pos_tamat(p_token text, p_id bigint, p_ralat text) returns void language plpgsql security definer set search_path = '' as $$
declare v public.pc := dalaman.sah(p_token);
begin
  update public.pos set status = case when p_ralat is not null then 'gagal' else dalaman.nilai_pos(hasil, saluran) end, ralat = left(p_ralat, 1000), semak = greatest(coalesce(masa, now()), now()) + interval '90 seconds', bil_semak = 0
    where id = p_id and pemilik = v.pemilik and (status = 'naik' and pc_id = v.id or status = 'padam');
end $$;

-- ---------- Fungsi lama yang perlu tahu tentang pos ----------
create or replace function public.keadaan() returns jsonb language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object(
    'no', coalesce((select no from public.denyut), 0),
    'pc', public.nadi()->'pc',
    'company', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'nama', nama, 'jenis', jenis, 'warna', warna, 'profil', profil, 'staf', staf, 'arkib', arkib, 'report', report, 'reportMasa', dalaman.ms(report_masa)) order by dibuat) from public.company), '[]'),
    'tugas', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'c', t.company_id, 'jenis', t.jenis, 'induk', t.induk, 'staf', t.staf, 'teks', t.teks, 'status', t.status, 'nota', t.nota,
        'hasil', case when t.status in ('semak','gagal') then t.hasil end, 'adaHasil', t.hasil is not null, 'ralat', t.ralat, 'buat', t.buat, 'masa', dalaman.ms(t.masa), 'mula', dalaman.ms(t.mula), 'siap', dalaman.ms(t.siap)) order by t.id)
      from (select * from public.tugas where status in ('beratur','kerja','tunggu','semak','gagal') union (select * from public.tugas where status in ('siap','lulus','buang','batal') order by id desc limit 200)) t), '[]'),
    'log', coalesce((select jsonb_agg(jsonb_build_object('c', company_id, 'staf', staf, 'teks', teks, 'masa', dalaman.ms(masa)) order by id) from (select * from public.log order by id desc limit 150) l), '[]'),
    'angka', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'c', company_id, 'nama', nama, 'nilai', nilai, 'unit', unit, 'masa', dalaman.ms(masa)) order by id) from (select *, row_number() over (partition by company_id, nama order by id desc) n from public.angka) a where n <= 2), '[]'),
    'saluran', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'servis', servis, 'nama', nama, 'sedia', sedia, 'peringatan', peringatan, 'nota', nota, 'c', company_id) order by servis, nama) from public.saluran), '[]'),
    'pos', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'c', p.company_id, 'staf', p.staf, 'fail', p.fail, 'kapsyen', p.kapsyen, 'saluran', p.saluran, 'mula', dalaman.ms(p.masa), 'ai', p.ai, 'status', p.status, 'hasil', p.hasil, 'ralat', p.ralat, 'masa', dalaman.ms(p.dibuat)) order by p.id)
      from (select * from public.pos where status in ('draf','beratur','naik','dijadual','gagal','padam') union (select * from public.pos where status in ('siap','batal') order by id desc limit 60)) p), '[]'))
$$;
create or replace function public.pc_mula(p_token text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v public.pc := dalaman.sah(p_token);
begin
  -- kerja yang terhenti sebab PC ditutup: cuba semula, tapi jangan berulang tanpa henti
  update public.tugas set status = case when cubaan >= 3 then 'gagal' else 'beratur' end, ralat = case when cubaan >= 3 then 'Kerja ini terhenti 3 kali kerana PC ditutup.' end, buat = null
    where pc_id = v.id and status = 'kerja' and jenis <> 'pecahan';
  update public.tugas set status = 'beratur', buat = null where pc_id = v.id and status = 'kerja' and jenis = 'pecahan';
  perform dalaman.pulih_pos(v.id);
  update public.pc set nampak = now() where id = v.id;
  return jsonb_build_object('nama', v.nama);
end $$;
create or replace function public.buang_pc(p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.pc where id = p_id and pemilik = auth.uid()) then raise exception 'PC ini tak dijumpai.'; end if;
  update public.tugas set status = 'beratur', buat = null where pc_id = p_id and status = 'kerja';
  perform dalaman.pulih_pos(p_id);
  delete from public.pc where id = p_id;
end $$;
create or replace function public.pc_ambil(p_token text, p_had int, p_berjalan bigint[], p_claude boolean) returns jsonb language plpgsql security definer set search_path = '' as $$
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
      'company', jsonb_build_object('id', c.id, 'nama', c.nama, 'jenis', c.jenis, 'profil', c.profil, 'staf', c.staf,
        'saluran', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'servis', s.servis, 'nama', s.nama)) from public.saluran s where s.company_id = c.id and s.sedia), '[]')),
      'anak', coalesce((select jsonb_agg(jsonb_build_object('staf', a.staf, 'teks', a.teks, 'hasil', a.hasil, 'ralat', a.ralat) order by a.id) from public.tugas a where a.induk = t.id and a.status in ('siap','gagal')), '[]'),
      'angka', coalesce((select jsonb_agg(jsonb_build_object('nama', nama, 'nilai', nilai, 'unit', unit, 'tarikh', (masa at time zone 'Asia/Kuala_Lumpur')::date) order by nama, id) from (select *, row_number() over (partition by nama order by id desc) n from public.angka where company_id = c.id) a where n <= 8), '[]'),
      'kerja', coalesce((select jsonb_agg(jsonb_build_object('staf', staf, 'teks', left(teks, 200), 'status', status, 'ralat', left(ralat, 200), 'tarikh', (masa at time zone 'Asia/Kuala_Lumpur')::date) order by id) from (select * from public.tugas where company_id = c.id and jenis in ('tugas','arahan') order by id desc limit 25) k), '[]'),
      'lulus', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'teks', teks, 'hasil', hasil) order by id) from (select * from public.tugas where company_id = c.id and status = 'lulus' and jenis <> 'report' and hasil is not null order by id desc limit 8) k), '[]')));
  end loop;
  return jsonb_build_object('tugas', ambil, 'henti', coalesce((select jsonb_agg(x) from unnest(coalesce(p_berjalan, '{}')) x where not exists (select 1 from public.tugas q where q.id = x and q.pc_id = v.id and q.status = 'kerja')), '[]'));
end $$;

revoke all on all functions in schema public from public;
revoke all on function public.pasang_saluran(text, uuid), public.lulus_pos(bigint, uuid, text, text, text[], timestamptz, boolean), public.henti_pos(bigint), public.pc_saluran(text, jsonb), public.pc_video(text, uuid, jsonb), public.pc_pos_ambil(text), public.pc_pos_saluran(text, bigint, text, jsonb), public.pc_pos_tamat(text, bigint, text) from public, anon, authenticated;
revoke all on function dalaman.draf_pos(), dalaman.nilai_pos(jsonb, text[]), dalaman.pulih_pos(uuid) from public;
grant execute on function public.pasang_saluran(text, uuid), public.lulus_pos(bigint, uuid, text, text, text[], timestamptz, boolean), public.henti_pos(bigint) to authenticated;
grant execute on function public.pc_saluran(text, jsonb), public.pc_video(text, uuid, jsonb), public.pc_pos_ambil(text), public.pc_pos_saluran(text, bigint, text, jsonb), public.pc_pos_tamat(text, bigint, text) to anon;
