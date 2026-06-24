-- Agregar columna report_number a maintenance_reports (si no existe)
-- Esta columna almacena el número correlativo por marca (Electromec o TitanLift)
ALTER TABLE maintenance_reports
  ADD COLUMN IF NOT EXISTS report_number INTEGER;
