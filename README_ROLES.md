# Sistema de Roles — ManTrack

## Cómo funciona

### Roles disponibles
| Rol     | Descripción                                  | Pantalla         |
|---------|----------------------------------------------|------------------|
| `user`  | Técnico — registra y consulta mantenimientos | `HomeScreen`     |
| `admin` | Administrador — panel completo               | `DashboardScreen`|

### Flujo de autenticación
```
Login / Registro
      ↓
FirebaseAuth (usuario autenticado)
      ↓
Firestore /users/{uid}.role
      ↓
role == 'admin' → DashboardScreen
role == 'user'  → HomeScreen
```

### Dónde se guarda el rol
El campo `role` se guarda en **Firestore** en la colección `users`:

```
/users/{uid}/
  ├── uid:         "abc123"
  ├── email:       "admin@empresa.com"
  ├── displayName: "Carlos Admin"
  ├── role:        "admin"  ← aquí
  └── createdAt:   Timestamp
```

### Cómo asignar un administrador

**Opción A — Firebase Console (manual):**
1. Ve a Firestore → colección `users`
2. Abre el documento del usuario
3. Cambia el campo `role` de `"user"` a `"admin"`

**Opción B — Desde tu backend (Node.js):**
```js
await admin.firestore()
  .collection('users')
  .doc(uid)
  .update({ role: 'admin' });
```

**Opción C — Primer usuario como admin (opcional):**
En `UserService.createUserProfile()` puedes detectar si es el primer usuario
y asignarle `UserRole.admin`.

### Archivos modificados
- `lib/models/user_profile.dart` ← **NUEVO** — enum `UserRole` + modelo `UserProfile`
- `lib/services/user_service.dart` ← **NUEVO** — CRUD de perfiles + streams
- `lib/providers/maintenance_providers.dart` ← agregados `userProfileProvider`, `userRoleProvider`, `isAdminProvider`
- `lib/main.dart` ← `_AuthGate` redirige por rol (no por tamaño de pantalla)
- `lib/screens/login_screen.dart` ← registro crea perfil con `role: user`
- `lib/screens/dashboard_screen.dart` ← badge de rol + solo admins ven botones
- `firestore.rules` ← `isAdmin()` lee `/users/{uid}.role` (no custom claims)

### Seguridad en Firestore
Las reglas de seguridad verifican el rol directamente desde Firestore.
Los usuarios normales **no pueden** cambiar el estado de mantenimientos —
eso solo lo permite el rol `admin`.
