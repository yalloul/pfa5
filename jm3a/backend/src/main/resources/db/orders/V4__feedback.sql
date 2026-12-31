create table feedback (
 basket_id text primary key references basket(id),
 stars smallint not null check(stars between 1 and 5),
 spontaneous boolean,
 created_at timestamptz not null default now()
);
