-- ============================================================
-- Service Management System : Supabase setup
-- Supabase Dashboard > SQL Editor > New query > paste all > Run
-- (safe to run again)
-- ============================================================

-- 1) Tables --------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  name text,
  role text not null default 'pending'
       check (role in ('pending','user','staff','supervisor','admin')),
  perm jsonb not null default '{"comm":false,"pur":true}'::jsonb,
  created_at timestamptz not null default now()
);

create table if not exists public.cfg  (id text primary key, data jsonb not null default '{}'::jsonb, updated_at timestamptz not null default now());
create table if not exists public.jobs (id text primary key, data jsonb not null default '{}'::jsonb, updated_at timestamptz not null default now());
create table if not exists public.wr   (id text primary key, data jsonb not null default '{}'::jsonb, updated_at timestamptz not null default now());
create table if not exists public.exp  (id text primary key, data jsonb not null default '{}'::jsonb, updated_at timestamptz not null default now());

-- 2) Helper : current user's role ----------------------------
create or replace function public.my_role()
returns text language sql stable security definer set search_path = public as
$$ select role from public.profiles where id = auth.uid() $$;
revoke all on function public.my_role() from public;
grant execute on function public.my_role() to authenticated;

-- 3) New sign-ups get a profile. The very first account = admin,
--    everybody else = 'pending' until an admin gives a role.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, email, name, role)
  values (new.id, new.email, split_part(new.email,'@',1),
          case when (select count(*) from public.profiles) = 0 then 'admin' else 'pending' end);
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- 4) Row Level Security --------------------------------------
alter table public.profiles enable row level security;
alter table public.cfg      enable row level security;
alter table public.jobs     enable row level security;
alter table public.wr       enable row level security;
alter table public.exp      enable row level security;

-- profiles
drop policy if exists prof_select on public.profiles;
drop policy if exists prof_admin  on public.profiles;
drop policy if exists prof_sup    on public.profiles;
create policy prof_select on public.profiles for select to authenticated
  using (id = auth.uid() or public.my_role() in ('admin','supervisor'));
create policy prof_admin on public.profiles for all to authenticated
  using (public.my_role() = 'admin') with check (public.my_role() = 'admin');
create policy prof_sup on public.profiles for update to authenticated
  using (public.my_role() = 'supervisor' and role in ('pending','user','staff'))
  with check (public.my_role() = 'supervisor' and role in ('user','staff'));

-- cfg (shop info, technicians, settings): everyone signed-in with a role reads;
-- admin + supervisor write
drop policy if exists cfg_read  on public.cfg;
drop policy if exists cfg_write on public.cfg;
create policy cfg_read  on public.cfg for select to authenticated
  using (public.my_role() in ('admin','supervisor','staff','user'));
create policy cfg_write on public.cfg for all to authenticated
  using (public.my_role() in ('admin','supervisor'))
  with check (public.my_role() in ('admin','supervisor'));

-- jobs + warranty/repair: read = all roles, insert/update = admin, supervisor, staff,
-- delete = admin, supervisor
do $$
declare t text;
begin
  foreach t in array array['jobs','wr'] loop
    execute format('drop policy if exists %I_read on public.%I', t, t);
    execute format('drop policy if exists %I_ins  on public.%I', t, t);
    execute format('drop policy if exists %I_upd  on public.%I', t, t);
    execute format('drop policy if exists %I_del  on public.%I', t, t);
    execute format($f$create policy %I_read on public.%I for select to authenticated
                      using (public.my_role() in ('admin','supervisor','staff','user'))$f$, t, t);
    execute format($f$create policy %I_ins on public.%I for insert to authenticated
                      with check (public.my_role() in ('admin','supervisor','staff'))$f$, t, t);
    execute format($f$create policy %I_upd on public.%I for update to authenticated
                      using (public.my_role() in ('admin','supervisor','staff'))
                      with check (public.my_role() in ('admin','supervisor','staff'))$f$, t, t);
    execute format($f$create policy %I_del on public.%I for delete to authenticated
                      using (public.my_role() in ('admin','supervisor'))$f$, t, t);
  end loop;
end $$;

-- expenses: read = all roles, write = admin, supervisor
drop policy if exists exp_read  on public.exp;
drop policy if exists exp_write on public.exp;
create policy exp_read  on public.exp for select to authenticated
  using (public.my_role() in ('admin','supervisor','staff','user'));
create policy exp_write on public.exp for all to authenticated
  using (public.my_role() in ('admin','supervisor'))
  with check (public.my_role() in ('admin','supervisor'));

-- 5) Realtime (live updates between users) --------------------
do $$
begin
  begin alter publication supabase_realtime add table public.cfg;  exception when others then null; end;
  begin alter publication supabase_realtime add table public.jobs; exception when others then null; end;
  begin alter publication supabase_realtime add table public.wr;   exception when others then null; end;
  begin alter publication supabase_realtime add table public.exp;  exception when others then null; end;
end $$;

-- 6) Report views (SQL Editor: select * from v_jobs; ...) -----
create or replace view public.v_jobs with (security_invoker = true) as
select id,
       data->>'code'      as code,
       data->>'vr'        as vr_no,
       data->>'customer'  as customer,
       data->>'phone'     as phone,
       data->>'type'      as device_type,
       data->>'model'     as model,
       data->>'serial'    as serial_no,
       data->>'status'    as status,
       data->>'date'      as date_in,
       data->>'dateOut'   as date_out,
       data->>'paidDate'  as paid_date,
       coalesce((data->>'paid')::boolean,false)   as paid,
       coalesce((data->>'foc')::boolean,false)    as foc,
       coalesce(nullif(data->>'charge','')::numeric,0) as service_charge,
       data->>'payBy'     as paid_by
from public.jobs;

create or replace view public.v_parts with (security_invoker = true) as
select j.id as job_id,
       j.data->>'code' as code,
       j.data->>'vr'   as vr_no,
       coalesce(nullif(j.data->>'paidDate',''), j.data->>'date') as dt,
       p->>'name' as item,
       coalesce(nullif(p->>'qty','')::numeric,0)   as qty,
       coalesce(nullif(p->>'price','')::numeric,0) as sell_price,
       p->>'sup'  as supplier,
       p->>'inv'  as invoice_no,
       p->>'invd' as invoice_date,
       coalesce(nullif(p->>'pc','')::numeric,0) as cost_price,
       p->>'war'  as warranty,
       coalesce(nullif(p->>'pf','')::numeric,0) as delivery_fee
from public.jobs j
cross join lateral jsonb_array_elements(coalesce(j.data->'parts','[]'::jsonb)) p;

create or replace view public.v_expenses with (security_invoker = true) as
select id,
       data->>'date' as dt,
       data->>'desc' as description,
       coalesce(nullif(data->>'qty','')::numeric,0) as qty,
       coalesce(nullif(data->>'amt','')::numeric,0) as amount,
       data->>'by'   as paid_by,
       data->>'ref'  as ref_no,
       data->>'note' as remark
from public.exp;
