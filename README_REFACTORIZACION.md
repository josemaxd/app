# ManTrack — Guía de Refactorización Completa

## Qué cambió y por qué

### PARTE 1 — Backend Firebase (correcto)

| Antes | Después |
|-------|---------|
| Colección `mantenimientos` | Colección `maintenance_requests` |
| Sin validación | Validación tipada con `ValidationException` |
| Sin manejo de errores | try/catch + excepciones tipadas |
| Sin título | Campo `title` obligatorio |
| Sin `createdBy` | Campo `createdBy` (uid del usuario) |
| 1 método monolítico | `createMaintenanceRequest()` / `getMaintenanceRequestsStream()` / `updateStatus()` |

**Servicio** (`lib/services/firebase_service.dart`):
- `createMaintenanceRequest()` — valida + sube foto + guarda en Firestore
- `getMaintenanceRequestsStream()` — stream en tiempo real con `snapshots()`
- `updateStatus()` — actualiza solo el campo status, maneja `permission-denied`

---

### PARTE 2 — App Móvil con Riverpod

**Providers** (`lib/providers/maintenance_providers.dart`):
```dart
// Stream en tiempo real (todos / por usuario)
final allMaintenanceProvider = StreamProvider.autoDispose<List<MaintenanceRequest>>(...);
final myMaintenanceProvider  = StreamProvider.autoDispose<List<MaintenanceRequest>>(...);

// Crear mantenimiento
final createMaintenanceProvider = AsyncNotifierProvider<CreateMaintenanceNotifier, void>(...);

// Actualizar estado
final updateStatusProvider = AsyncNotifierProvider<UpdateStatusNotifier, void>(...);
```

**Formulario** (`lib/screens/maintenance_form.dart`):
- ✅ Campo Título (nuevo, obligatorio)
- ✅ Validación con `GlobalKey<FormState>` + `TextFormField`
- ✅ Loading controlado por Riverpod (`asyncState.isLoading`)
- ✅ Errores mostrados en SnackBar
- ✅ `ConsumerStatefulWidget` en lugar de `StatefulWidget`

---

### PARTE 3 — Dashboard PC/Web

**Archivo** (`lib/screens/dashboard_screen.dart`):
- ✅ Se activa automáticamente en pantallas ≥900px
- ✅ Usa `ref.watch(allMaintenanceProvider)` — stream en tiempo real
- ✅ KPI cards (Pendientes / En Proceso / Finalizados / Total)
- ✅ Lista de solicitudes con botón para avanzar estado
- ✅ Indicador "EN VIVO" en la barra superior
- ✅ NO usa FutureBuilder, usa StreamProvider (Riverpod)

---

### PARTE 4 — Security Rules

**Archivo** (`firestore.rules`):
```
collection: maintenance_requests
  ├── read:   usuarios autenticados
  ├── create: autenticados + campos válidos + createdBy == uid
  ├── update: solo ADMIN + solo campo "status"
  └── delete: solo ADMIN
```

Para asignar rol admin a un usuario:
```javascript
// En Firebase Admin SDK (Node.js):
admin.auth().setCustomUserClaims('UID_DEL_USUARIO', { admin: true });
```

---

## Cómo configurar Firebase

1. Ir a [Firebase Console](https://console.firebase.google.com)
2. Seleccionar tu proyecto
3. Ir a **Configuración del proyecto** → **Tus apps** → copiar `FirebaseOptions`
4. Pegar en `lib/main.dart` (reemplazar los `TU_*`)
5. Ir a **Firestore** → **Reglas** → pegar el contenido de `firestore.rules`

---

## Estructura de archivos

```
lib/
├── main.dart                          ← ProviderScope + routing adaptativo
├── models/
│   └── maintenance_request.dart       ← Modelo actualizado (title, createdBy)
├── services/
│   └── firebase_service.dart          ← 3 métodos principales + validación
├── providers/
│   └── maintenance_providers.dart     ← 4 providers Riverpod
├── screens/
│   ├── dashboard_screen.dart          ← Dashboard PC/Web (NUEVO)
│   ├── maintenance_form.dart          ← Formulario con Riverpod
│   ├── home_screen.dart
│   ├── login_screen.dart
│   ├── history_screen.dart
│   └── profile_screen.dart
├── widgets/
│   └── custom_widgets.dart
└── utils/
    └── app_theme.dart
firestore.rules                        ← Reglas de seguridad (NUEVO)
```
