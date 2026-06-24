-- ══════════════════════════════════════════════════════════════════
-- ManTrack — Migración: Soporte para Organizaciones y Super Admin
-- Ejecuta esto en: Supabase Console → SQL Editor → New query
-- ══════════════════════════════════════════════════════════════════

-- ── 1. Crear/Actualizar tabla de organizaciones ─────────────────────
CREATE TABLE IF NOT EXISTS organizations (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name          TEXT NOT NULL,
  status        TEXT NOT NULL DEFAULT 'active',
  contact_email TEXT,
  max_employees INTEGER NOT NULL DEFAULT 10,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- FIX: Solo agregar columnas NUEVAS que podrían faltar (contact_email es la que causaba el error).
-- No se intenta agregar columnas con NOT NULL porque fallaría si ya existen con datos.
ALTER TABLE organizations ADD COLUMN IF NOT EXISTS contact_email TEXT;

-- Actualizar/crear la restricción CHECK de estatus de forma segura
ALTER TABLE organizations DROP CONSTRAINT IF EXISTS organizations_status_check;
ALTER TABLE organizations ADD CONSTRAINT organizations_status_check
  CHECK (status IN ('active', 'suspended', 'trial'));

-- FIX: Índice parcial (WHERE IS NOT NULL) para permitir múltiples filas sin email
-- sin causar conflicto de unicidad con valores NULL.
DROP INDEX IF EXISTS idx_organizations_contact_email;
CREATE UNIQUE INDEX idx_organizations_contact_email
  ON organizations(contact_email)
  WHERE contact_email IS NOT NULL;

-- ── 2. Actualizar la tabla de perfiles de usuario ──────────────────
-- Agregar columna organization_id si no existe
ALTER TABLE user_profiles ADD COLUMN IF NOT EXISTS organization_id UUID REFERENCES organizations(id) ON DELETE SET NULL;

-- FIX: Se usa un nombre genérico para el constraint porque el nombre original
-- puede variar según cuándo fue creada la tabla en Supabase.
-- Primero borramos el constraint por cualquier nombre conocido, luego creamos el correcto.
ALTER TABLE user_profiles DROP CONSTRAINT IF EXISTS user_profiles_role_check;
ALTER TABLE user_profiles DROP CONSTRAINT IF EXISTS user_profiles_role_fkey;
ALTER TABLE user_profiles ADD CONSTRAINT user_profiles_role_check
  CHECK (role IN ('user', 'admin', 'superadmin'));

-- ── 3. Actualizar la tabla de registros de mantenimiento ───────────
-- Agregar columna organization_id si no existe
ALTER TABLE maintenance_requests ADD COLUMN IF NOT EXISTS organization_id UUID REFERENCES organizations(id) ON DELETE SET NULL;

-- Índice para optimizar consultas filtradas por organización
CREATE INDEX IF NOT EXISTS idx_maintenance_requests_org_id
  ON maintenance_requests(organization_id);

-- Agregar columna de prioridad (NUEVO)
ALTER TABLE maintenance_requests ADD COLUMN IF NOT EXISTS priority TEXT NOT NULL DEFAULT 'media';
ALTER TABLE maintenance_requests DROP CONSTRAINT IF EXISTS maintenance_requests_priority_check;
ALTER TABLE maintenance_requests ADD CONSTRAINT maintenance_requests_priority_check
  CHECK (priority IN ('urgente', 'alta', 'media', 'baja'));
-- ── 4. Crear la tabla de notificaciones (FALTANTE) ──────────────────
-- Usada por NotificationService en la app (lib/services/notification_service.dart)
CREATE TABLE IF NOT EXISTS notifications (
  id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id        UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title          TEXT NOT NULL DEFAULT '',
  message        TEXT NOT NULL DEFAULT '',
  type           TEXT NOT NULL DEFAULT 'general',
  maintenance_id UUID REFERENCES maintenance_requests(id) ON DELETE SET NULL,
  read           BOOLEAN NOT NULL DEFAULT false,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_notifications_user_id
  ON notifications(user_id, created_at DESC);

ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "usuario_lee_sus_notificaciones" ON notifications;
CREATE POLICY "usuario_lee_sus_notificaciones" ON notifications
  FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "usuario_actualiza_sus_notificaciones" ON notifications;
CREATE POLICY "usuario_actualiza_sus_notificaciones" ON notifications
  FOR UPDATE USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "usuario_elimina_sus_notificaciones" ON notifications;
CREATE POLICY "usuario_elimina_sus_notificaciones" ON notifications
  FOR DELETE USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "sistema_crea_notificaciones" ON notifications;
CREATE POLICY "sistema_crea_notificaciones" ON notifications
  FOR INSERT WITH CHECK (true);

-- ── 5. Actualizar funciones helper para RLS ─────────────────────────
-- FIX: is_admin() ahora incluye correctamente a 'superadmin'
CREATE OR REPLACE FUNCTION is_admin()
RETURNS BOOLEAN AS $$
  SELECT EXISTS (
    SELECT 1 FROM user_profiles WHERE id = auth.uid() AND role IN ('admin', 'superadmin')
  );
$$ LANGUAGE sql SECURITY DEFINER;

-- Nueva función is_superadmin() para gestión del SaaS Control Center
CREATE OR REPLACE FUNCTION is_superadmin()
RETURNS BOOLEAN AS $$
  SELECT EXISTS (
    SELECT 1 FROM user_profiles WHERE id = auth.uid() AND role = 'superadmin'
  );
$$ LANGUAGE sql SECURITY DEFINER;

-- ── 6. Habilitar y Configurar Seguridad RLS en Organizaciones ───────
ALTER TABLE organizations ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Cualquiera puede leer organizaciones" ON organizations;
CREATE POLICY "Cualquiera puede leer organizaciones" ON organizations
  FOR SELECT USING (true);

DROP POLICY IF EXISTS "Superadmins pueden hacer todo en organizaciones" ON organizations;
CREATE POLICY "Superadmins pueden hacer todo en organizaciones" ON organizations
  FOR ALL USING (is_superadmin());

-- ══════════════════════════════════════════════════════════════════
-- FIN DEL SCRIPT — Haz clic en "Run" para aplicar los cambios
-- ══════════════════════════════════════════════════════════════════
