create table slot (
  id text primary key,
  merchant_id text not null, owner_id text not null, merchant_name text not null, zone text not null,
  point text not null, closes_at timestamptz not null, handoff_at timestamptz not null,
  minimum integer not null check(minimum >= 2), capacity integer not null check(capacity >= minimum),
  trip_fee integer not null check(trip_fee >= 0), status text not null check(status in ('OPEN','VALIDATED','CANCELLED')),
  created_at timestamptz default now(),
  check (closes_at < handoff_at)
);
create index slot_due on slot(closes_at) where status='OPEN';
create table basket (
  id text primary key, slot_id text not null references slot, customer text not null, customer_name text not null,
  request_key text not null, request_body jsonb not null, status text not null,
  items jsonb not null default '[]', subtotal integer not null default 0, max_fee integer not null,
  final_fee integer, created_at timestamptz not null default now(),
  unique(customer,request_key)
);
create unique index basket_one_active on basket(slot_id,customer) where status in ('RESERVING','CONFIRMED','EN_ROUTE','ARRIVED','DELIVERED','ABSENT');
create index basket_slot_status on basket(slot_id,status);
create table audit (id bigint generated always as identity primary key, actor text not null, action text not null,
                    target text not null, reason text not null, occurred_at timestamptz not null default now());
