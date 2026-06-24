-- Migration: Add missing priority column if absent
-- Ensure priority enum exists and column is present
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'maintenance_requests' AND column_name = 'priority'
  ) THEN
    ALTER TABLE maintenance_requests ADD COLUMN priority TEXT NOT NULL DEFAULT 'media' CHECK (priority IN ('urgente', 'alta', 'media', 'baja'));
  END IF;
END $$;

-- Ensure note column exists in maintenance_photos (already added but safe)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'maintenance_photos' AND column_name = 'note'
  ) THEN
    ALTER TABLE maintenance_photos ADD COLUMN note TEXT;
  END IF;
END $$;
