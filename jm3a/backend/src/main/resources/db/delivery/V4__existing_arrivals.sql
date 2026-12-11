update delivery_batch set arrived_at=updated_at where state='ARRIVED' and arrived_at is null;
