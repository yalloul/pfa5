alter table delivery_batch add column drop_lat double precision check(drop_lat between -90 and 90),
 add column drop_lon double precision check(drop_lon between -180 and 180),
 add constraint paired_destination check ((drop_lat is null) = (drop_lon is null));
