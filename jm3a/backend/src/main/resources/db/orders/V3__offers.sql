alter table slot drop constraint slot_status_check;
alter table slot add constraint slot_status_check check(status in ('OFFERED','OPEN','VALIDATED','CANCELLED'));
create table audience(account text primary key, zone text not null, kind text not null check(kind in ('COURIER','CUSTOMER')), display_name text not null);
insert into audience select '12000000-0000-4000-8000-00000000000'||num, 'Résidence Amal · Tabriquet, Salé',kind,person from
(values(1,'CUSTOMER','Nadia'),(2,'CUSTOMER','Youssef'),(3,'CUSTOMER','Salma'),(5,'COURIER','Ilyas'),(8,'COURIER','Sara')) a(num,kind,person);
alter table slot add column courier_id text references audience(account);
create index slot_offer on slot(zone,closes_at) where status='OFFERED';
