insert into courier(id,name) values ('12000000-0000-4000-8000-000000000008','Sara') on conflict do nothing;
alter table delivery_batch add column trip_fee integer;
