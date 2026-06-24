# ManTrack — App de Gestión de Mantenimiento
## Flutter + Supabase (sin Firebase, sin tarjeta de crédito)

---

## 📁 Estructura del proyecto

```
lib/
├── main.dart                      ← Entrada principal + Supabase init
├── screens/
│   ├── login_screen.dart          ← Login con email/contraseña
│   ├── home_screen.dart           ← Pantalla principal + nav inferior
│   ├── maintenance_form.dart      ← Formulario 3 pasos
│   ├── history_screen.dart        ← Historial con filtros en tiempo real
│   ├── dashboard_screen.dart      ← Panel del administrador
│   └── profile_screen.dart        ← Perfil + cerrar sesión
├── models/
│   ├── maintenance_request.dart   ← Modelo de datos
│   └── user_profile.dart          ← Modelo de usuario + roles
├── services/
│   ├── supabase_service.dart      ← Auth, Storage, DB (reemplaza Firebase)
│   └── user_service.dart          ← CRUD de perfiles
├── providers/
│   └── maintenance_providers.dart ← Estado global con Riverpod
├── widgets/
│   └── custom_widgets.dart        ← Componentes reutilizables
└── utils/
    └── app_theme.dart             ← Colores y tema (naranja #E8721C)

SUPABASE_SETUP.sql                 ← Script SQL para configurar Supabase
```

---

## 🚀 Pasos para poner la app en funcionamiento

### PASO 1 — Crear cuenta en Supabase (gratis, sin tarjeta)

1. Ve a https://supabase.com
2. Clic en **"Start your project"**
3. Inicia sesión con tu cuenta de GitHub o Google
4. Clic en **"New project"**
5. Rellena:
   - **Name:** mantrack
   - **Database password:** pon una contraseña segura (guárdala)
   - **Region:** South America (São Paulo) — la más cercana a Perú
6. Clic en **"Create new project"** y espera ~2 minutos

---

### PASO 2 — Ejecutar el script SQL

Esto crea las tablas y la seguridad de la base de datos.

1. En Supabase → menú izquierdo → **"SQL Editor"**
2. Clic en **"New query"**
3. Abre el archivo `SUPABASE_SETUP.sql` de este proyecto
4. Copia TODO su contenido y pégalo en el editor
5. Clic en el botón **"Run"** (o Ctrl+Enter)
6. Deberías ver "Success. No rows returned"

---

### PASO 3 — Configurar Storage (para las fotos)

1. En Supabase → menú izquierdo → **"Storage"**
2. Clic en **"New bucket"**
3. Name: `maintenance-photos`
4. Activa **"Public bucket"** (para que las fotos sean visibles)
5. Clic en **"Create bucket"**

---

### PASO 4 — Obtener tus credenciales

1. En Supabase → ⚙️ **"Project Settings"** (abajo en el menú)
2. Clic en **"API"**
3. Copia estos dos valores:
   - **Project URL** → algo como `https://abcdef.supabase.co`
   - **anon public** (en "Project API keys") → una clave larga

---

### PASO 5 — Pegar las credenciales en el código

Abre `lib/main.dart` y reemplaza:

```dart
const String _supabaseUrl     = 'TU_SUPABASE_URL';
const String _supabaseAnonKey = 'TU_SUPABASE_ANON_KEY';
```

Por tus valores reales:

```dart
const String _supabaseUrl     = 'https://abcdef.supabase.co';
const String _supabaseAnonKey = 'eyJhbGci...'; // la clave larga
```

---

### PASO 6 — Instalar Flutter y correr la app

```bash
# Instalar dependencias
flutter pub get

# Verificar que todo esté bien
flutter doctor

# Correr en tu celular (conectado por USB con depuración USB activada)
flutter run
```

---

### PASO 7 — Crear el primer administrador

1. Regístrate en la app con tu email → serás "user" por defecto
2. En Supabase → menú → **"Table Editor"** → tabla **"user_profiles"**
3. Busca tu fila (por email)
4. Haz doble clic en el campo `role`
5. Cambia `user` por `admin`
6. Clic en **"Save"**
7. Cierra y vuelve a abrir la app → verás el Dashboard de admin ✅

---

## 👥 Roles

| Rol | Pantalla | Permisos |
|-----|----------|----------|
| `user` | HomeScreen | Crear y ver sus propios registros |
| `admin` | DashboardScreen | Ver todos los registros, cambiar estados |

---

## 💰 Costos (Plan gratuito de Supabase)

| Recurso | Límite gratuito |
|---------|----------------|
| Base de datos | 500 MB |
| Storage (fotos) | 1 GB |
| Usuarios | Ilimitado |
| Requests API | 2 millones/mes |

Para una empresa con menos de 20 técnicos, el plan gratuito es más que suficiente.
