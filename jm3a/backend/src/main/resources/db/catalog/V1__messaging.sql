create table inbox (id text primary key, processed_at timestamptz not null default now());
create table outbox (
  id text primary key,
  route text not null,
  payload jsonb not null,
  created_at timestamptz not null default now(),
  sent_at timestamptz
);
create index outbox_pending on outbox(created_at) where sent_at is null;
