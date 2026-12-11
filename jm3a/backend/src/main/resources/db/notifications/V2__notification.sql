create table notification (
  id text primary key, recipient text not null, title text not null,
  body text not null, order_id text not null, created_at timestamptz not null default now(), read_at timestamptz
);
create index notification_recipient on notification(recipient,created_at desc);
