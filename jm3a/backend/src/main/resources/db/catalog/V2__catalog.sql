create table merchant (id text primary key, owner_id text not null unique, name text not null, zone text not null);
create table product (
  id text primary key, merchant_id text not null references merchant, name text not null, unit text not null,
  category text not null, price integer not null check (price > 0),
  stock integer not null check (stock >= 0), reserved integer not null default 0 check (reserved between 0 and stock),
  available boolean not null default true
);
create table reservation (
  order_id text primary key, status text not null check(status in ('RESERVED','RELEASED','CONSUMED')),
  lines jsonb not null default '[]'
);
