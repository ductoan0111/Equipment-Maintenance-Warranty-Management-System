-- Keep the asset row and its identifiers for existing/future history references.
ALTER TABLE assets ADD COLUMN deleted_at timestamptz;
