-- Maties Sport Security Dashboard: database (Supabase).
-- Same structure as the SFC dashboard, with its own names (ms_*). Run once in a NEW, empty project.
create extension if not exists pgcrypto with schema extensions;

create table public.ms_docs (
  id text primary key,
  data jsonb,
  version integer not null default 1,
  updated_at timestamptz not null default now(),
  updated_by text,
  constraint ms_docs_id_ok check (id = any (array['matches','venueRot','model3d']) or id ~ '^plan:(base|m[0-9]{8}[a-z][a-z0-9]*)(@[a-z0-9_-]+)?$'),
  constraint ms_docs_size_ok check (data is null or octet_length(data::text) < 3000000)
);
create table public.ms_history (
  hid bigserial primary key,
  id text not null,
  data jsonb,
  version integer,
  updated_by text,
  saved_at timestamptz not null default now()
);
create table public.ms_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  email text,
  label text,
  role text not null check (role = any (array['admin','partner','viewer'])),
  matches text[],
  active boolean not null default true,
  created_at timestamptz not null default now()
);
create table public.ms_invites (
  code text primary key default replace(gen_random_uuid()::text,'-',''),
  role text not null check (role = any (array['admin','partner','viewer'])),
  label text,
  expires_at timestamptz not null default (now() + interval '7 days'),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  used_at timestamptz,
  used_by uuid
);
create table public.ms_steward_links (
  token text primary key default (replace(gen_random_uuid()::text,'-','') || replace(gen_random_uuid()::text,'-','')),
  match_id text not null,
  label text,
  pw text not null,
  expires_at timestamptz not null,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  fails integer not null default 0,
  locked_until timestamptz
);

create or replace function public.ms_role() returns text language sql stable security definer set search_path to 'public' as $$
  select role from public.ms_profiles where user_id = auth.uid() and active
$$;
create or replace function public.ms_can_see(doc text) returns boolean language sql stable security definer set search_path to 'public' as $$
  select exists(select 1 from public.ms_profiles p where p.user_id = auth.uid() and p.active and (
    p.matches is null or doc not like 'plan:%' or doc = 'plan:base'
    or split_part(substr(doc, 6), '@', 1) = any(p.matches)))
$$;
create or replace function public.ms_touch() returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  new.updated_at := now();
  new.updated_by := coalesce(auth.uid()::text, new.updated_by);
  insert into public.ms_history(id, data, version, updated_by) values (new.id, new.data, new.version, new.updated_by);
  return new;
end $$;
create or replace function public.ms_keep_admin() returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  if old.role = 'admin' and old.active and (tg_op = 'DELETE' or new.role <> 'admin' or not new.active)
     and (select count(*) from public.ms_profiles where role = 'admin' and active) <= 1 then
    raise exception 'There must always be at least one admin';
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
create or replace function public.ms_block_signup() returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  if session_user = 'supabase_auth_admin' then
    raise exception 'Sign-ups are closed. Accounts are made by the Maties Sport admin.';
  end if;
  return new;
end $$;
create or replace function public._ms_make_user(e text, pw text, r text, lbl text, ms text[]) returns uuid
language plpgsql security definer set search_path to 'public', 'auth', 'extensions' as $$
declare u uuid; ex uuid;
begin
  e := lower(trim(coalesce(e,'')));
  if e !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' or length(e) > 200 then raise exception 'Choose an account name (letters or numbers).'; end if;
  if length(coalesce(pw,'')) < 8 then raise exception 'The password needs at least 8 characters.'; end if;
  if r not in ('admin','partner','viewer') then raise exception 'Unknown role.'; end if;
  select id into ex from auth.users where lower(email) = e;
  if ex is not null then
    if exists(select 1 from public.ms_profiles where user_id = ex) then raise exception 'An account with this name already exists.'; end if;
    update auth.users set encrypted_password = crypt(pw, gen_salt('bf')), email_confirmed_at = coalesce(email_confirmed_at, now()), updated_at = now() where id = ex;
    u := ex;
  else
    u := gen_random_uuid();
    insert into auth.users(instance_id, id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
      created_at, updated_at, confirmation_token, recovery_token, email_change_token_new, email_change, email_change_token_current,
      phone_change, phone_change_token, reauthentication_token, is_sso_user, is_anonymous)
    values('00000000-0000-0000-0000-000000000000', u, 'authenticated', 'authenticated', e, crypt(pw, gen_salt('bf')), now(),
      '{"provider":"email","providers":["email"]}', '{}', now(), now(), '', '', '', '', '', '', '', '', false, false);
    insert into auth.identities(id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
    values(gen_random_uuid(), u, u::text, jsonb_build_object('sub', u::text, 'email', e, 'email_verified', true), 'email', now(), now(), now());
  end if;
  insert into public.ms_profiles(user_id, email, label, role, matches, active) values(u, e, nullif(trim(coalesce(lbl,'')),''), r, ms, true);
  return u;
end $$;
create or replace function public.ms_admin_create(e text, pw text, r text, lbl text, ms text[]) returns uuid
language plpgsql security definer set search_path to 'public' as $$
begin
  if public.ms_role() is distinct from 'admin' then raise exception 'Only an admin can do this.'; end if;
  return public._ms_make_user(e, pw, r, lbl, ms);
end $$;
create or replace function public.ms_admin_password(u uuid, pw text) returns void
language plpgsql security definer set search_path to 'public', 'auth', 'extensions' as $$
begin
  if public.ms_role() is distinct from 'admin' then raise exception 'Only an admin can do this.'; end if;
  if length(coalesce(pw,'')) < 8 then raise exception 'The password needs at least 8 characters.'; end if;
  if not exists(select 1 from public.ms_profiles where user_id = u) then raise exception 'Account not found.'; end if;
  update auth.users set encrypted_password = crypt(pw, gen_salt('bf')), updated_at = now() where id = u;
  if u <> auth.uid() then delete from auth.sessions where user_id = u; end if;
end $$;
create or replace function public.ms_admin_delete(u uuid) returns void
language plpgsql security definer set search_path to 'public', 'auth' as $$
begin
  if public.ms_role() is distinct from 'admin' then raise exception 'Only an admin can do this.'; end if;
  if u = auth.uid() then raise exception 'You cannot delete your own account.'; end if;
  delete from public.ms_profiles where user_id = u;
  delete from auth.users where id = u;
end $$;
create or replace function public.ms_redeem(c text, e text, pw text) returns text
language plpgsql security definer set search_path to 'public' as $$
declare inv public.ms_invites;
begin
  update public.ms_invites set used_at = now() where code = c and used_at is null and expires_at > now() returning * into inv;
  if not found then raise exception 'This setup link has already been used or has expired. Ask for a new one.'; end if;
  update public.ms_invites set used_by = public._ms_make_user(e, pw, inv.role, inv.label, null) where code = c;
  return inv.role;
end $$;
create or replace function public.ms_steward(t text, p text) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare l public.ms_steward_links; m jsonb; d jsonb;
begin
  if t is null or length(t) < 20 or length(t) > 200 then return null; end if;
  select * into l from public.ms_steward_links where token = t and expires_at > now();
  if not found then return null; end if;
  if l.locked_until is not null and l.locked_until > now() then
    return jsonb_build_object('error', 'password', 'locked', true);
  end if;
  if l.pw is distinct from p then
    update public.ms_steward_links
       set fails = case when locked_until is not null and locked_until <= now() then 1 else fails + 1 end,
           locked_until = case when (case when locked_until is not null and locked_until <= now() then 1 else fails + 1 end) >= 20
                               then now() + interval '10 minutes' else null end
     where token = t;
    return jsonb_build_object('error', 'password');
  end if;
  if l.fails > 0 or l.locked_until is not null then
    update public.ms_steward_links set fails = 0, locked_until = null where token = t;
  end if;
  select e into m from public.ms_docs, jsonb_array_elements(data) e where id = 'matches' and e->>'id' = l.match_id limit 1;
  select coalesce(jsonb_object_agg(id, data), '{}'::jsonb) into d from public.ms_docs
    where data is not null and (id = 'plan:' || l.match_id or starts_with(id, 'plan:' || l.match_id || '@'));
  return jsonb_build_object('match', m, 'label', l.label, 'expires_at', l.expires_at, 'docs', d);
end $$;

create trigger ms_docs_touch before insert or update on public.ms_docs for each row execute function public.ms_touch();
create trigger ms_profiles_keep_admin before update or delete on public.ms_profiles for each row execute function public.ms_keep_admin();
create trigger ms_block_signup before insert on auth.users for each row execute function public.ms_block_signup();

alter table public.ms_docs enable row level security;
alter table public.ms_history enable row level security;
alter table public.ms_profiles enable row level security;
alter table public.ms_invites enable row level security;
alter table public.ms_steward_links enable row level security;

create policy "role read" on public.ms_docs for select to authenticated using (ms_can_see(id));
create policy "role insert" on public.ms_docs for insert to authenticated with check (ms_role() = 'admin' or (ms_role() = 'partner' and id like 'plan:%' and ms_can_see(id)));
create policy "role update" on public.ms_docs for update to authenticated
  using (ms_role() = 'admin' or (ms_role() = 'partner' and id like 'plan:%' and ms_can_see(id)))
  with check (ms_role() = 'admin' or (ms_role() = 'partner' and id like 'plan:%' and ms_can_see(id)));
create policy "own or admin" on public.ms_profiles for select to authenticated using (user_id = auth.uid() or ms_role() = 'admin');
create policy "admin update" on public.ms_profiles for update to authenticated using (ms_role() = 'admin') with check (ms_role() = 'admin');
create policy "admin delete" on public.ms_profiles for delete to authenticated using (ms_role() = 'admin' and user_id <> auth.uid());
create policy "admin invites" on public.ms_invites for all to authenticated using (ms_role() = 'admin') with check (ms_role() = 'admin');
create policy "steward links read" on public.ms_steward_links for select to authenticated using (ms_role() = 'admin' or (ms_role() = 'partner' and ms_can_see('plan:' || match_id)));
create policy "steward links add" on public.ms_steward_links for insert to authenticated with check (ms_role() = 'admin' or (ms_role() = 'partner' and ms_can_see('plan:' || match_id)));
create policy "steward links remove" on public.ms_steward_links for delete to authenticated using (ms_role() = 'admin' or (ms_role() = 'partner' and ms_can_see('plan:' || match_id)));

-- rights: no anonymous table access; anon may only call the steward-link and setup-link functions
revoke all on public.ms_docs, public.ms_history, public.ms_profiles, public.ms_invites, public.ms_steward_links from anon;
grant select, insert, update, delete on public.ms_docs, public.ms_history, public.ms_profiles, public.ms_invites, public.ms_steward_links to authenticated;
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function public.ms_steward(text,text), public.ms_redeem(text,text,text) to anon, authenticated;
grant execute on function public.ms_role(), public.ms_can_see(text), public.ms_admin_create(text,text,text,text,text[]),
  public.ms_admin_password(uuid,text), public.ms_admin_delete(uuid) to authenticated;
