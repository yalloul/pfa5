alter table delivery_batch
  add column resume_state text,
  add column incident_reason text,
  add column arrived_at timestamptz;
