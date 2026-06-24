-- ══════════════════════════════════════════════════════════════════
-- ManTrack — Migración: Agregar columnas para agendamiento
-- Ejecuta esto en: Supabase Console → SQL Editor → New query
-- ══════════════════════════════════════════════════════════════════

-- Agregar columna "scheduled_date" para guardar la fecha programada
ALTER TABLE maintenance_requests ADD COLUMN IF NOT EXISTS scheduled_date DATE;

-- Agregar columna "assigned_to" para guardar el ID del técnico asignado
ALTER TABLE maintenance_requests ADD COLUMN IF NOT EXISTS assigned_to UUID REFERENCES auth.users(id);

-- Opcionalmente, agregar índice para búsquedas más rápidas por fecha y asignado
CREATE INDEX IF NOT EXISTS idx_maintenance_scheduled_date ON maintenance_requests(scheduled_date);
CREATE INDEX IF NOT EXISTS idx_maintenance_assigned_to ON maintenance_requests(assigned_to);
