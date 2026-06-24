-- ══════════════════════════════════════════════════════════════════
-- ManTrack — Migración: Agregar notas a la tabla de fotos
-- Ejecuta esto en: Supabase Console → SQL Editor → New query
-- ══════════════════════════════════════════════════════════════════

-- Agregar columna "note" para que cada actualización pueda tener
-- una foto, una nota de texto, o ambas cosas.
ALTER TABLE maintenance_photos ADD COLUMN IF NOT EXISTS note TEXT;

-- Permitir que la foto sea opcional (nullable) para actualizaciones solo de texto.
ALTER TABLE maintenance_photos ALTER COLUMN photo_url DROP NOT NULL;
