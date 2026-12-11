create table courier (id text primary key, name text not null, last_seen timestamptz not null default now());
insert into courier(id,name) values ('12000000-0000-4000-8000-000000000005','Ilyas');
create table delivery_batch (
  id text primary key, slot_id text not null unique, merchant text not null, owner_id text not null, point text not null,
  handoff_at timestamptz not null, state text not null, courier_id text references courier, prepared boolean not null default false,
  latitude double precision, longitude double precision, simulated boolean not null default false,
  route_progress integer not null default 0 check(route_progress between 0 and 100),
  updated_at timestamptz not null default now(), created_at timestamptz not null default now()
);
create table handoff (
  order_id text primary key, batch_id text not null references delivery_batch, customer text not null, customer_name text not null,
  due integer not null check(due >= 0), received integer, state text not null default 'PENDING',
  failed_proofs integer not null default 0, attempts_after timestamptz, recorded_at timestamptz
);
create index handoff_batch on handoff(batch_id);
create table movement (
  id bigint generated always as identity primary key, batch_id text not null references delivery_batch, point_lat double precision not null,
  point_lon double precision not null, simulated boolean not null, progress integer not null, created_at timestamptz not null default now()
);
create index movement_batch on movement(batch_id,id desc);
create table audit (id bigint generated always as identity primary key, actor text not null, action text not null,
                    target text not null, reason text not null, occurred_at timestamptz not null default now());
