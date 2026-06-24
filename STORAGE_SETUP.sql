-- ── Configuración del Bucket de Storage (Fotos) ─────────────────

-- 1. Crear el bucket si no existe (y hacerlo público para lectura)
INSERT INTO storage.buckets (id, name, public)
VALUES ('maintenance-photos', 'maintenance-photos', true)
ON CONFLICT (id) DO UPDATE SET public = true;

-- 2. Eliminar políticas viejas por si acaso
DROP POLICY IF EXISTS "Todos pueden ver las fotos" ON storage.objects;
DROP POLICY IF EXISTS "Usuarios autenticados pueden subir fotos" ON storage.objects;

-- 3. Permitir que cualquiera pueda ver las fotos (Select)
CREATE POLICY "Todos pueden ver las fotos"
ON storage.objects FOR SELECT
USING (bucket_id = 'maintenance-photos');

-- 4. Permitir que los usuarios logueados puedan SUBIR fotos (Insert)
CREATE POLICY "Usuarios autenticados pueden subir fotos"
ON storage.objects FOR INSERT
WITH CHECK (
  bucket_id = 'maintenance-photos' 
  AND auth.role() = 'authenticated'
);

-- 5. Permitir que los usuarios logueados puedan ACTUALIZAR/REEMPLAZAR fotos (Update)
DROP POLICY IF EXISTS "Usuarios autenticados pueden actualizar fotos" ON storage.objects;
CREATE POLICY "Usuarios autenticados pueden actualizar fotos"
ON storage.objects FOR UPDATE
USING (
  bucket_id = 'maintenance-photos' 
  AND auth.role() = 'authenticated'
)
WITH CHECK (
  bucket_id = 'maintenance-photos' 
  AND auth.role() = 'authenticated'
);

-- 6. Permitir que los usuarios logueados puedan ELIMINAR fotos (Delete)
DROP POLICY IF EXISTS "Usuarios autenticados pueden eliminar fotos" ON storage.objects;
CREATE POLICY "Usuarios autenticados pueden eliminar fotos"
ON storage.objects FOR DELETE
USING (
  bucket_id = 'maintenance-photos' 
  AND auth.role() = 'authenticated'
);

