-- Warehouse module - PHASE 1 (run AFTER setup.sql, once). Safe to re-run.
create or replace function public.can_store(sid uuid) returns boolean language plpgsql stable security definer set search_path=public as $$
declare r text:=public.my_role();
begin
  if r in ('admin','supervisor') then return true; end if;
  if r in ('staff','user') then return exists(select 1 from public.user_stores u where u.user_id=auth.uid() and u.store_id=sid); end if;
  return false;
end $$;
revoke all on function public.can_store(uuid) from public; grant execute on function public.can_store(uuid) to authenticated;

create table if not exists public.stores(id uuid primary key default gen_random_uuid(), name text not null unique, active boolean not null default true);
create table if not exists public.categories(id uuid primary key default gen_random_uuid(), name text not null, name_key text generated always as (lower(btrim(name))) stored unique,
  needs_review boolean not null default false, created_by uuid, created_at timestamptz not null default now());
create table if not exists public.units(code text primary key, name text not null);
create table if not exists public.suppliers(id uuid primary key default gen_random_uuid(), name text not null unique, phone text, note text);
create sequence if not exists public.item_seq;
create table if not exists public.items(id uuid primary key default gen_random_uuid(), code text unique, name text not null,
  category_id uuid references public.categories(id), base_unit text not null references public.units(code),
  track_serial boolean not null default false, min_qty numeric not null default 0 check(min_qty>=0), brand text, model text,
  sell_price numeric not null default 0, note text, avg_cost numeric not null default 0, archived boolean not null default false,
  created_by uuid, created_at timestamptz not null default now());
create table if not exists public.item_units(item_id uuid references public.items(id) on delete cascade, unit_code text references public.units(code),
  factor numeric not null check(factor>0), primary key(item_id,unit_code));
create table if not exists public.user_stores(user_id uuid references public.profiles(id) on delete cascade, store_id uuid references public.stores(id) on delete cascade, primary key(user_id,store_id));
create table if not exists public.stock_levels(item_id uuid references public.items(id), store_id uuid references public.stores(id),
  qty numeric not null default 0 check(qty>=0), primary key(item_id,store_id));
create table if not exists public.stock_movements(id bigint generated always as identity primary key, item_id uuid not null references public.items(id),
  store_id uuid not null references public.stores(id), qty numeric not null check(qty<>0),
  kind text not null check(kind in ('OPEN','PURCHASE','ISSUE','TRANSFER_OUT','TRANSFER_IN','ADJUST','DAMAGE','RETURN','SALE')),
  ref text, note text, unit_cost numeric, created_by uuid default auth.uid(), created_at timestamptz not null default now());
create table if not exists public.serials(id uuid primary key default gen_random_uuid(), item_id uuid not null references public.items(id),
  serial_no text not null, store_id uuid references public.stores(id),
  status text not null default 'in_stock' check(status in ('in_stock','issued','in_transit','damaged','sold')), created_at timestamptz not null default now(), unique(item_id,serial_no));

insert into public.units(code,name) values ('pcs','ခု'),('set','ဆက်'),('box','ဘူး'),('pack','ထုပ်'),('roll','လိပ်'),('m','မီတာ'),('card','ကဒ်'),('pair','စုံ') on conflict do nothing;

-- item code ITM-0001 + who created
create or replace function public.t_item_ins() returns trigger language plpgsql as $$
begin if new.code is null or btrim(new.code)='' then new.code:='ITM-'||lpad(nextval('public.item_seq')::text,4,'0'); end if; new.created_by:=auth.uid(); return new; end $$;
drop trigger if exists t_item_ins on public.items; create trigger t_item_ins before insert on public.items for each row execute function public.t_item_ins();

-- every movement updates the level (negative stock is rejected by the CHECK) and the moving-average cost
create or replace function public.t_mov_ins() returns trigger language plpgsql security definer set search_path=public as $$
declare tot numeric; av numeric;
begin
  if new.qty>0 and new.unit_cost is not null then
    select coalesce(sum(qty),0) into tot from public.stock_levels where item_id=new.item_id;
    select avg_cost into av from public.items where id=new.item_id;
    update public.items set avg_cost=round(((tot*av)+(new.qty*new.unit_cost))/(tot+new.qty),4) where id=new.item_id;
  end if;
  -- UPDATE first (row lock + CHECK qty>=0 on the NEW value). Only insert a row when none exists yet.
  update public.stock_levels set qty=qty+new.qty where item_id=new.item_id and store_id=new.store_id;
  if not found then
    if new.qty<0 then raise exception 'Not enough stock: nothing in this store for this item'; end if;
    insert into public.stock_levels(item_id,store_id,qty) values(new.item_id,new.store_id,new.qty)
    on conflict(item_id,store_id) do update set qty=public.stock_levels.qty+excluded.qty;
  end if;
  return new; end $$;
drop trigger if exists t_mov_ins on public.stock_movements; create trigger t_mov_ins after insert on public.stock_movements for each row execute function public.t_mov_ins();
create or replace function public.t_mov_lock() returns trigger language plpgsql as $$ begin raise exception 'stock_movements are immutable - add a reversing entry instead'; end $$;
drop trigger if exists t_mov_lock on public.stock_movements; create trigger t_mov_lock before update or delete on public.stock_movements for each row execute function public.t_mov_lock();

-- Category: staff may add (flagged for review); same name in any case/spacing returns the existing one
create or replace function public.create_category(p_name text) returns uuid language plpgsql security definer set search_path=public as $$
declare r text:=public.my_role(); k text:=lower(btrim(p_name)); cid uuid;
begin
  if r not in ('admin','supervisor','staff') then raise exception 'not allowed'; end if;
  if k is null or k='' then raise exception 'empty name'; end if;
  select id into cid from public.categories where name_key=k; if cid is not null then return cid; end if;
  insert into public.categories(name,needs_review,created_by) values(btrim(p_name), r='staff', auth.uid()) returning id into cid; return cid; end $$;
revoke all on function public.create_category(text) from public; grant execute on function public.create_category(text) to authenticated;
create or replace function public.merge_categories(p_from uuid,p_to uuid) returns void language plpgsql security definer set search_path=public as $$
begin if public.my_role() not in ('admin','supervisor') then raise exception 'not allowed'; end if;
  update public.items set category_id=p_to where category_id=p_from; delete from public.categories where id=p_from; end $$;
revoke all on function public.merge_categories(uuid,uuid) from public; grant execute on function public.merge_categories(uuid,uuid) to authenticated;

-- Opening stock (qty in base unit; serial items need exactly qty serial numbers)
create or replace function public.add_opening(p_item uuid,p_store uuid,p_qty numeric,p_unit_cost numeric,p_serials text[]) returns void language plpgsql security definer set search_path=public as $$
declare ts boolean; s text; n int:=0;
begin
  if public.my_role() not in ('admin','supervisor') then raise exception 'not allowed'; end if;
  if p_qty is null or p_qty<=0 then raise exception 'qty must be > 0'; end if;
  select track_serial into ts from public.items where id=p_item; if ts is null then raise exception 'item not found'; end if;
  if ts then
    foreach s in array coalesce(p_serials,'{}') loop if btrim(s)<>'' then n:=n+1; end if; end loop;
    if n<>p_qty then raise exception 'serial count (%) must equal qty (%)',n,p_qty; end if;
    foreach s in array p_serials loop if btrim(s)<>'' then insert into public.serials(item_id,serial_no,store_id) values(p_item,btrim(s),p_store); end if; end loop;
  end if;
  insert into public.stock_movements(item_id,store_id,qty,kind,unit_cost,note) values(p_item,p_store,p_qty,'OPEN',p_unit_cost,'Opening stock'); end $$;
revoke all on function public.add_opening(uuid,uuid,numeric,numeric,text[]) from public; grant execute on function public.add_opening(uuid,uuid,numeric,numeric,text[]) to authenticated;

-- RLS
do $$ declare t text; begin foreach t in array array['stores','categories','units','suppliers','items','item_units','user_stores','stock_levels','stock_movements','serials'] loop
  execute format('alter table public.%I enable row level security',t); end loop; end $$;
do $$ declare p record; begin for p in select policyname,tablename from pg_policies where schemaname='public' and tablename in ('stores','categories','units','suppliers','items','item_units','user_stores','stock_levels','stock_movements','serials') loop
  execute format('drop policy %I on public.%I',p.policyname,p.tablename); end loop; end $$;
do $$ declare t text; begin foreach t in array array['stores','units','suppliers','item_units'] loop
  execute format($f$create policy %I_r on public.%I for select to authenticated using (public.my_role() in ('admin','supervisor','staff','user'))$f$,t,t);
  execute format($f$create policy %I_w on public.%I for all to authenticated using (public.my_role() in ('admin','supervisor')) with check (public.my_role() in ('admin','supervisor'))$f$,t,t); end loop; end $$;
create policy cat_r on public.categories for select to authenticated using (public.my_role() in ('admin','supervisor','staff','user'));
create policy cat_w on public.categories for all to authenticated using (public.my_role() in ('admin','supervisor')) with check (public.my_role() in ('admin','supervisor'));
create policy item_r on public.items for select to authenticated using (public.my_role() in ('admin','supervisor','staff','user'));
create policy item_i on public.items for insert to authenticated with check (public.my_role() in ('admin','supervisor','staff'));
create policy item_u on public.items for update to authenticated using (public.my_role() in ('admin','supervisor')) with check (public.my_role() in ('admin','supervisor'));
create policy us_r on public.user_stores for select to authenticated using (user_id=auth.uid() or public.my_role() in ('admin','supervisor'));
create policy us_w on public.user_stores for all to authenticated using (public.my_role()='admin') with check (public.my_role()='admin');
create policy sl_r on public.stock_levels for select to authenticated using (public.can_store(store_id));
create policy sm_r on public.stock_movements for select to authenticated using (public.can_store(store_id));
create policy se_r on public.serials for select to authenticated using (store_id is null or public.can_store(store_id));

create or replace view public.v_item_total with (security_invoker=true) as select item_id, sum(qty) as total from public.stock_levels group by item_id;
do $$ begin begin alter publication supabase_realtime add table public.stock_levels; exception when others then null; end; end $$;
