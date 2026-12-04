# Migraciones de PostgreSQL

Cada cambio al esquema es un archivo SQL nuevo. **Nunca se edita una migración ya aplicada**: si hay que corregir algo, se crea otra.

## Convención de nombres

```
AAAAMMDD_NNN_descripcion_corta.sql
│        │   └─ qué hace, en minúsculas y con guiones bajos
│        └───── orden dentro del día: 001, 002, 003…
└────────────── fecha en que se creó
```

Ejemplo: `20261204_001_crear_funcion_updated_at.sql`, `20261204_002_crear_usuarios_e_identidades.sql`.

- El orden de ejecución es el **orden alfabético del nombre**: primero la fecha y luego el número del día. Por eso el número siempre lleva 3 dígitos (`002` va antes que `010`).
- La **versión** de una migración es `AAAAMMDD_NNN` y se guarda en la tabla `schema_migrations` al aplicarla.
- Cada archivo empieza con un encabezado con la versión, la fecha y una descripción.

## Reglas

1. Un archivo = un cambio lógico (una tabla, un índice, una columna…).
2. **No incluyas `BEGIN`/`COMMIT`**: el migrador ejecuta cada archivo dentro de una transacción. Si una sentencia falla, no se aplica nada de ese archivo.
3. Evita sentencias que no se pueden ejecutar dentro de una transacción (por ejemplo, `CREATE INDEX CONCURRENTLY`).
4. Para crear una migración nueva: usa la fecha de hoy y el siguiente número libre de ese día.

## Cómo se aplican

El servidor aplica las migraciones pendientes al arrancar. Para aplicarlas sin arrancar la API:

```bash
docker compose run --rm server migrate      # con Docker
cd Server && swift run Server migrate       # local (requiere las variables DB_*)
```

El migrador crea la tabla de control si no existe:

```sql
CREATE TABLE schema_migrations (
  version     text PRIMARY KEY,      -- 20261204_001
  description text NOT NULL,         -- crear_funcion_updated_at
  applied_at  timestamptz NOT NULL DEFAULT now()
);
```

## Historial

| Versión | Descripción |
|---|---|
| 20261204_001 | Función `set_updated_at()` para mantener `updated_at` al día |
| 20261204_002 | Tablas `users` y `auth_identities` (Apple / Microsoft) |
| 20261204_003 | Tabla `sessions` (tokens de sesión, solo el hash) |
| 20261204_004 | Tabla `events` (actividades, entregas, ubicación, recordatorios) |
| 20261204_005 | Tabla `user_settings` (tema, horario, notificaciones) |
