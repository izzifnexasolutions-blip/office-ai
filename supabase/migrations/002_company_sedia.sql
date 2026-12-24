-- Office yang disediakan sebelum akaun bos wujud. Bila akaun dicipta, office ini terus jadi milik akaun itu.
create table dalaman.company_sedia (id bigint generated always as identity primary key, nama text not null, jenis text not null, warna text not null, profil jsonb not null, staf jsonb not null);
create function dalaman.pasang_sedia() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.company (pemilik, nama, jenis, warna, profil, staf) select new.id, nama, jenis, warna, profil, staf from dalaman.company_sedia order by id;
  delete from dalaman.company_sedia where true;
  return null;
end $$;
revoke all on function dalaman.pasang_sedia() from public;
create trigger pasang_sedia after insert on auth.users for each row execute function dalaman.pasang_sedia();
