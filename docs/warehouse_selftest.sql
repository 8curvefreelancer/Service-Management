-- Warehouse phase 1 SELF-TEST. Run in Supabase SQL Editor AFTER warehouse_phase1.sql.
-- Everything is rolled back at the end (the final "error" is expected and shows the report).
do $$
declare adm uuid; st uuid; c1 uuid; c2 uuid; it uuid; sit uuid; lv numeric; av numeric; r text:=''; ok boolean;
begin
  select id into adm from public.profiles where role='admin' limit 1;
  if adm is null then raise exception 'No admin profile found - create the admin account first'; end if;
  perform set_config('request.jwt.claim.sub',adm::text,true);
  perform set_config('request.jwt.claims',json_build_object('sub',adm,'role','authenticated')::text,true);

  insert into public.stores(name) values('ZZ-TEST-STORE') returning id into st;
  c1:=public.create_category('  CCTV Camera ZZ'); c2:=public.create_category('cctv camera zz');
  r:=r||format(E'1) Category same name in any case -> same id: %s\n', case when c1=c2 then 'PASS' else 'FAIL' end);

  insert into public.items(name,category_id,base_unit) values('ZZ plain item',c1,'pcs') returning id into it;
  insert into public.items(name,category_id,base_unit,track_serial) values('ZZ serial item',c1,'pcs',true) returning id into sit;
  r:=r||format(E'2) Item code auto (ITM-xxxx): %s\n',(select code from public.items where id=it));

  perform public.add_opening(it,st,10,100,null);
  select qty into lv from public.stock_levels where item_id=it and store_id=st;
  r:=r||format(E'3) Opening 10 -> level = %s (%s)\n',lv,case when lv=10 then 'PASS' else 'FAIL' end);

  ok:=false; begin insert into public.stock_movements(item_id,store_id,qty,kind) values(it,st,-11,'ISSUE'); exception when others then ok:=true; end;
  r:=r||format(E'4) Issue 11 from 10 is rejected (no negative stock): %s\n',case when ok then 'PASS' else 'FAIL' end);
  insert into public.stock_movements(item_id,store_id,qty,kind) values(it,st,-4,'ISSUE');
  select qty into lv from public.stock_levels where item_id=it and store_id=st;
  r:=r||format(E'5) Issue 4 -> level = %s (%s)\n',lv,case when lv=6 then 'PASS' else 'FAIL' end);

  insert into public.stock_movements(item_id,store_id,qty,kind,unit_cost) values(it,st,6,'PURCHASE',200);
  select avg_cost into av from public.items where id=it;
  r:=r||format(E'6) Moving average: 6 @100 then +6 @200 -> %s (%s)\n',av,case when av=150 then 'PASS' else 'FAIL' end);

  ok:=false; begin update public.stock_movements set qty=1 where item_id=it; exception when others then ok:=true; end;
  r:=r||format(E'7) Movements cannot be edited: %s\n',case when ok then 'PASS' else 'FAIL' end);

  ok:=false; begin perform public.add_opening(sit,st,2,50,array['SN1']); exception when others then ok:=true; end;
  r:=r||format(E'8) Serial item with wrong serial count is rejected: %s\n',case when ok then 'PASS' else 'FAIL' end);
  perform public.add_opening(sit,st,2,50,array['ZZ-SN1','ZZ-SN2']);
  ok:=false; begin insert into public.serials(item_id,serial_no,store_id) values(sit,'ZZ-SN1',st); exception when others then ok:=true; end;
  r:=r||format(E'9) Duplicate serial number is rejected: %s\n',case when ok then 'PASS' else 'FAIL' end);
  r:=r||format(E'10) Serial rows created: %s (expected 2)\n',(select count(*) from public.serials where item_id=sit));
  raise exception E'SELFTEST REPORT (all test data rolled back):\n%',r;
end $$;
