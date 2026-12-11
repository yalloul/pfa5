create table catalog_audit (
    id bigint generated always as identity primary key,
    actor text not null,
    target text not null,
    action text not null,
    occurred_at timestamptz not null default now()
);
