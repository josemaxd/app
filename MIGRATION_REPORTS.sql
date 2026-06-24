-- Migration: Create maintenance_reports table for storing checklists, costs, and signatures
-- Run this in Supabase Console -> SQL Editor -> New query -> Run

CREATE TABLE IF NOT EXISTS maintenance_reports (
  maintenance_id UUID PRIMARY KEY REFERENCES maintenance_requests(id) ON DELETE CASCADE,
  cliente TEXT,
  direccion TEXT,
  fecha TEXT,
  hora_inicio TEXT,
  hora_termino TEXT,
  codigo_ascensor TEXT,
  num_paradas TEXT,
  marca_modelo TEXT,
  checklist JSONB, -- List of items and check status
  observaciones TEXT,
  client_signature_url TEXT, -- Client signature url in storage
  tech_signature_url TEXT,   -- Tech signature url in storage
  costs JSONB,               -- List of {desc: string, cost: string/number}
  invoice_photos JSONB,      -- List of urls of uploaded invoice images
  pdf_url TEXT,              -- URL to the generated report PDF
  ciudad TEXT,               -- City of the maintenance report
  importe_servicio TEXT,      -- Service cost/amount
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Enable RLS
ALTER TABLE maintenance_reports ENABLE ROW LEVEL SECURITY;

-- Select policy (admins and creators/assigned techs can read)
DROP POLICY IF EXISTS "todos_leen_reportes" ON maintenance_reports;
DROP POLICY IF EXISTS "usuarios_leen_sus_reportes" ON maintenance_reports;
CREATE POLICY "usuarios_leen_sus_reportes" ON maintenance_reports 
  FOR SELECT USING (
    is_admin()
    OR EXISTS (
      SELECT 1 FROM maintenance_requests r 
      WHERE r.id = maintenance_id 
      AND (r.user_id = auth.uid() OR r.assigned_to = auth.uid())
    )
  );

-- Insert policy (admins and creators/assigned techs can insert)
DROP POLICY IF EXISTS "usuarios_insertan_reportes" ON maintenance_reports;
DROP POLICY IF EXISTS "usuarios_insertan_sus_reportes" ON maintenance_reports;
CREATE POLICY "usuarios_insertan_sus_reportes" ON maintenance_reports 
  FOR INSERT WITH CHECK (
    is_admin()
    OR EXISTS (
      SELECT 1 FROM maintenance_requests r 
      WHERE r.id = maintenance_id 
      AND (r.user_id = auth.uid() OR r.assigned_to = auth.uid())
    )
  );

-- Update policy (admins and creators/assigned techs can update)
DROP POLICY IF EXISTS "usuarios_actualizan_reportes" ON maintenance_reports;
DROP POLICY IF EXISTS "usuarios_actualizan_sus_reportes" ON maintenance_reports;
CREATE POLICY "usuarios_actualizan_sus_reportes" ON maintenance_reports 
  FOR UPDATE USING (
    is_admin()
    OR EXISTS (
      SELECT 1 FROM maintenance_requests r 
      WHERE r.id = maintenance_id 
      AND (r.user_id = auth.uid() OR r.assigned_to = auth.uid())
    )
  );
