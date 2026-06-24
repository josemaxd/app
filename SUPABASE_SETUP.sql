-- ══════════════════════════════════════════════════════════════════
-- ManTrack — Script de configuración de Supabase
-- Ejecuta esto en: Supabase Console → SQL Editor → New query
-- ══════════════════════════════════════════════════════════════════

-- ── 0. Tabla de organizaciones (NUEVO) ──────────────────────────────
CREATE TABLE IF NOT EXISTS organizations (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name          TEXT NOT NULL,
  status        TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'suspended', 'trial')),
  contact_email TEXT,
  max_employees INTEGER NOT NULL DEFAULT 10,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ── 1. Tabla de perfiles de usuario ──────────────────────────────
CREATE TABLE IF NOT EXISTS user_profiles (
  id              UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email           TEXT NOT NULL,
  display_name    TEXT NOT NULL DEFAULT '',
  role            TEXT NOT NULL DEFAULT 'user' CHECK (role IN ('user', 'admin', 'superadmin')),
  organization_id UUID REFERENCES organizations(id) ON DELETE SET NULL,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ── 2. Tabla de registros de mantenimiento ────────────────────────
CREATE TABLE IF NOT EXISTS maintenance_requests (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  title           TEXT NOT NULL CHECK (char_length(title) BETWEEN 3 AND 100),
  description     TEXT NOT NULL CHECK (char_length(description) BETWEEN 5 AND 500),
  status          TEXT NOT NULL DEFAULT 'pendiente'
                    CHECK (status IN ('pendiente', 'enProceso', 'finalizado')),
  type            TEXT NOT NULL DEFAULT 'correctivo'
                    CHECK (type IN ('correctivo', 'preventivo')),
  priority        TEXT NOT NULL DEFAULT 'media'
                    CHECK (priority IN ('urgente', 'alta', 'media', 'baja')),
  location        TEXT NOT NULL DEFAULT 'Sin especificar',
  photo_url       TEXT,
  tech_name       TEXT NOT NULL DEFAULT '',
  user_id         UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_by      UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  organization_id UUID REFERENCES organizations(id) ON DELETE SET NULL,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Índice para filtrar por usuario (equivalente al índice compuesto de Firestore)
CREATE INDEX IF NOT EXISTS idx_maintenance_user_id
  ON maintenance_requests(user_id, created_at DESC);

-- Índice para optimizar búsquedas por organización
CREATE INDEX IF NOT EXISTS idx_maintenance_requests_org_id
  ON maintenance_requests(organization_id);

-- ── 2.5 Tabla de fotos de mantenimiento (NUEVO) ───────────────────
CREATE TABLE IF NOT EXISTS maintenance_photos (
  id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  maintenance_id UUID NOT NULL REFERENCES maintenance_requests(id) ON DELETE CASCADE,
  photo_url      TEXT,
  note           TEXT,
  added_by       UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_maintenance_photos_mid
  ON maintenance_photos(maintenance_id);

-- ── 2.7 Tabla de notificaciones ──────────────────────────────────────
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

-- ── 3. Activar Realtime (tiempo real) de forma segura ───────────────
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'organizations') THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE organizations;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'maintenance_requests') THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE maintenance_requests;
  END IF;
  
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'user_profiles') THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE user_profiles;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'maintenance_photos') THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE maintenance_photos;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'notifications') THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE notifications;
  END IF;
END $$;

-- ── 4. Función helper para verificar admin y superadmin (evita recursión RLS) ──
-- ✅ FIX: SECURITY DEFINER bypasea RLS para evitar recursión infinita
--    cuando las policies de user_profiles consultan user_profiles.
CREATE OR REPLACE FUNCTION is_admin()
RETURNS BOOLEAN AS $$
  SELECT EXISTS (
    SELECT 1 FROM user_profiles WHERE id = auth.uid() AND role IN ('admin', 'superadmin')
  );
$$ LANGUAGE sql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION is_superadmin()
RETURNS BOOLEAN AS $$
  SELECT EXISTS (
    SELECT 1 FROM user_profiles WHERE id = auth.uid() AND role = 'superadmin'
  );
$$ LANGUAGE sql SECURITY DEFINER;

-- ── 5. Seguridad con RLS (Row Level Security) ─────────────────────
-- Equivalente a las reglas de Firestore

ALTER TABLE organizations        ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_profiles        ENABLE ROW LEVEL SECURITY;
ALTER TABLE maintenance_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE maintenance_photos   ENABLE ROW LEVEL SECURITY;
ALTER TABLE notifications        ENABLE ROW LEVEL SECURITY;

-- ── Políticas para organizations ──────────────────────────────────
DROP POLICY IF EXISTS "Cualquiera puede leer organizaciones" ON organizations;
CREATE POLICY "Cualquiera puede leer organizaciones"
  ON organizations FOR SELECT
  USING (true);

DROP POLICY IF EXISTS "Superadmins pueden hacer todo en organizaciones" ON organizations;
CREATE POLICY "Superadmins pueden hacer todo en organizaciones"
  ON organizations FOR ALL
  USING (is_superadmin());

-- ── Políticas para user_profiles ─────────────────────────────────

-- El propio usuario puede leer su perfil
DROP POLICY IF EXISTS "usuario_lee_su_perfil" ON user_profiles;
CREATE POLICY "usuario_lee_su_perfil"
  ON user_profiles FOR SELECT
  USING (auth.uid() = id);

-- Admin puede leer cualquier perfil
-- ✅ FIX: usa is_admin() (SECURITY DEFINER) en vez de subquery directa
DROP POLICY IF EXISTS "admin_lee_todos_perfiles" ON user_profiles;
CREATE POLICY "admin_lee_todos_perfiles"
  ON user_profiles FOR SELECT
  USING (is_admin());

-- El propio usuario puede crear su perfil
DROP POLICY IF EXISTS "usuario_crea_su_perfil" ON user_profiles;
CREATE POLICY "usuario_crea_su_perfil"
  ON user_profiles FOR INSERT
  WITH CHECK (auth.uid() = id);

-- El propio usuario o admin puede actualizar
DROP POLICY IF EXISTS "usuario_actualiza_su_perfil" ON user_profiles;
CREATE POLICY "usuario_actualiza_su_perfil"
  ON user_profiles FOR UPDATE
  USING (
    auth.uid() = id
    OR is_admin()
  );

-- ── Políticas para maintenance_requests ──────────────────────────

-- Eliminar políticas anteriores (si existían)
DROP POLICY IF EXISTS "tecnico_lee_sus_registros" ON maintenance_requests;
DROP POLICY IF EXISTS "admin_lee_todos" ON maintenance_requests;
DROP POLICY IF EXISTS "todos_leen_registros" ON maintenance_requests;

-- Los usuarios leen sus propios registros (creados o asignados) y los admins leen todos
DROP POLICY IF EXISTS "usuarios_leen_sus_registros" ON maintenance_requests;
CREATE POLICY "usuarios_leen_sus_registros"
  ON maintenance_requests FOR SELECT
  USING (
    is_admin() 
    OR auth.uid() = user_id 
    OR auth.uid() = assigned_to
  );

-- Usuario autenticado puede crear registros (solo los suyos)
DROP POLICY IF EXISTS "usuario_crea_registro" ON maintenance_requests;
CREATE POLICY "usuario_crea_registro"
  ON maintenance_requests FOR INSERT
  WITH CHECK (
    auth.uid() = user_id
    AND auth.uid() = created_by
  );

-- Admins y usuarios asignados/creadores pueden actualizar (para permitir cambiar estado al finalizar informe)
DROP POLICY IF EXISTS "admin_actualiza_estado" ON maintenance_requests;
DROP POLICY IF EXISTS "usuarios_actualizan_sus_registros" ON maintenance_requests;
CREATE POLICY "usuarios_actualizan_sus_registros"
  ON maintenance_requests FOR UPDATE
  USING (
    is_admin()
    OR auth.uid() = user_id
    OR auth.uid() = assigned_to
  );

-- Solo admin puede eliminar
DROP POLICY IF EXISTS "admin_elimina" ON maintenance_requests;
CREATE POLICY "admin_elimina"
  ON maintenance_requests FOR DELETE
  USING (is_admin());

-- ── Políticas para maintenance_photos ────────────────────────────

-- Los usuarios ven fotos de sus propios mantenimientos (creados o asignados) y admins ven todas
DROP POLICY IF EXISTS "todos_ven_fotos" ON maintenance_photos;
DROP POLICY IF EXISTS "usuarios_ven_sus_fotos" ON maintenance_photos;
CREATE POLICY "usuarios_ven_sus_fotos"
  ON maintenance_photos FOR SELECT
  USING (
    is_admin()
    OR EXISTS (
      SELECT 1 FROM maintenance_requests r 
      WHERE r.id = maintenance_id 
      AND (r.user_id = auth.uid() OR r.assigned_to = auth.uid())
    )
  );

-- Autenticados pueden agregar fotos
DROP POLICY IF EXISTS "usuarios_agregan_fotos" ON maintenance_photos;
CREATE POLICY "usuarios_agregan_fotos"
  ON maintenance_photos FOR INSERT
  WITH CHECK (auth.uid() = added_by);

-- ── Políticas para notifications ─────────────────────────────────

DROP POLICY IF EXISTS "usuario_lee_sus_notificaciones" ON notifications;
CREATE POLICY "usuario_lee_sus_notificaciones"
  ON notifications FOR SELECT
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "usuario_actualiza_sus_notificaciones" ON notifications;
CREATE POLICY "usuario_actualiza_sus_notificaciones"
  ON notifications FOR UPDATE
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "usuario_elimina_sus_notificaciones" ON notifications;
CREATE POLICY "usuario_elimina_sus_notificaciones"
  ON notifications FOR DELETE
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "sistema_crea_notificaciones" ON notifications;
CREATE POLICY "sistema_crea_notificaciones"
  ON notifications FOR INSERT
  WITH CHECK (true);

-- ── Índice parcial único para contact_email (permite múltiples NULL) ─
CREATE UNIQUE INDEX IF NOT EXISTS idx_organizations_contact_email
  ON organizations(contact_email)
  WHERE contact_email IS NOT NULL;

-- ══════════════════════════════════════════════════════════════════
-- FIN DEL SCRIPT — Haz clic en "Run" para ejecutarlo
-- ══════════════════════════════════════════════════════════════════
