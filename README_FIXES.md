# ManTrack — Correcciones aplicadas

## 🐛 Bugs corregidos

### 1. Bug crítico — Loading por card (dashboard_screen.dart)
**Problema:** `_RequestCard` usaba `updateStatusProvider` (un `AsyncNotifier` **global**). Cuando el admin actualizaba el estado de UN card, TODOS los cards mostraban el spinner simultáneamente, y TODOS los botones quedaban deshabilitados.

**Solución:** `_RequestCard` se convirtió a `ConsumerStatefulWidget` con un `bool _loading` **local**. Cada card gestiona su propio estado de carga de forma independiente. Se llama a `FirebaseService.updateStatus()` directamente, sin pasar por el notifier global.

```dart
// ❌ Antes — loading global afectaba todos los cards
class _RequestCard extends ConsumerWidget {
  Widget build(context, ref) {
    final isBusy = ref.watch(updateStatusProvider).isLoading; // ← GLOBAL
    ...
  }
}

// ✅ Después — loading local por card
class _RequestCard extends ConsumerStatefulWidget { ... }
class _RequestCardState extends ConsumerState<_RequestCard> {
  bool _loading = false; // ← LOCAL, independiente por card
  
  Future<void> _updateStatus(nextStatus) async {
    setState(() => _loading = true);
    try {
      await FirebaseService.updateStatus(widget.request.id, nextStatus);
      // ✅ SnackBar de éxito
    } catch (e) {
      // ✅ SnackBar de error con el mensaje real
    } finally {
      setState(() => _loading = false); // solo este card sale de loading
    }
  }
}
```

### 2. Bug de seguridad — Regla Firestore `users` read (firestore.rules)
**Problema:** `allow read: if isAuthenticated()` permitía que CUALQUIER usuario autenticado leyera el perfil (incluyendo el rol) de CUALQUIER otro usuario.

**Solución:**
```javascript
// ❌ Antes
allow read: if isAuthenticated();

// ✅ Después
allow read: if isOwner(userId) || isAdmin();
```

### 3. Bug de SnackBar en dashboard (dashboard_screen.dart)
**Problema:** El código original leía `ref.read(updateStatusProvider).error` DESPUÉS de un `await`, lo que era frágil porque el estado del notifier podría haber cambiado en el intervalo.

**Solución:** La lógica de éxito/error ahora vive dentro del `try/catch` del método `_updateStatus`, garantizando que el SnackBar refleja exactamente lo que pasó.

### 4. UX — SnackBar de bienvenida al registrarse (login_screen.dart)
**Problema:** Al registrarse exitosamente no había ningún feedback visual.

**Solución:** Se añade SnackBar verde "¡Cuenta creada! Bienvenido/a." después del registro exitoso.

### 5. UX — Inputs deshabilitados durante loading (login_screen.dart)
**Problema:** Los campos de email y contraseña seguían activos mientras se procesaba el login/registro, permitiendo modificaciones en medio de la solicitud.

**Solución:** `enabled: !_loading` en ambos `TextField`. El botón de toggle login/registro también se deshabilita con `onPressed: _loading ? null : ...`.

### 6. Fix cosmético — `_RoleBadge` en AppBar (dashboard_screen.dart)
**Problema:** La condición usaba `profileAsync.whenData((profile) => profile).valueOrNull != null` — una llamada innecesaria a `whenData()` antes de `valueOrNull`.

**Solución:**
```dart
// ❌ Antes — redundante
profileAsync.whenData((profile) => profile).valueOrNull != null
    ? _RoleBadge(profile: profileAsync.valueOrNull)
    : const SizedBox.shrink(),

// ✅ Después — limpio
if (profileAsync.valueOrNull != null)
  _RoleBadge(profile: profileAsync.valueOrNull),
```

---

## ✅ Lo que estaba bien (sin cambios)

- **Sistema de roles** en `UserService`: correcto. El rol se guarda en Firestore al registrarse y se lee con `.snapshots()` en tiempo real.
- **`userProfileProvider`**: correcto. Usa `StreamProvider.autoDispose` + `getUserProfileStream()` (Firestore snapshots) + `asyncMap` para migrar usuarios antiguos.
- **`_AuthGate`** en `main.dart`: correcto. Observa el stream de Auth y luego el de perfil para decidir qué pantalla mostrar.
- **`allMaintenanceProvider`**: correcto. Usa `StreamProvider.autoDispose` conectado a `getMaintenanceRequestsStream()` que internamente usa `.snapshots()`.
- **`maintenance_form.dart`**: correcto. El botón de envío ya usaba `isSending` para mostrar loading y el `ScaffoldMessenger` para errores.

---

## Archivos modificados

| Archivo | Cambios |
|---|---|
| `lib/screens/dashboard_screen.dart` | Per-card loading, SnackBars limpios, fix _RoleBadge |
| `lib/screens/login_screen.dart` | SnackBar de registro, inputs deshabilitados |
| `lib/providers/maintenance_providers.dart` | Comentarios aclarativos, sin cambios lógicos |
| `lib/services/user_service.dart` | `getCurrentUserRoleStream` simplificado |
| `firestore.rules` | Fix `users` read: `isOwner \|\| isAdmin` |
