# MyCalendar

App de calendario semanal para iPhone: horario por semana, tareas con fecha de entrega, avisos, estadísticas, mapa de actividades y dos temas visuales (**Default** azul y **Pink**). Inicio de sesión con **Apple** y **Microsoft**; los datos se guardan en **PostgreSQL** a través de una API propia en Swift.

El objetivo principal es la **velocidad**: la app trabaja primero en local (abre y responde al instante, sin esperar a la red) y sincroniza en segundo plano.

## Estructura

```
MyCalendar/
├── Packages/CalendarCore/   Núcleo compartido (Swift puro): modelos, contrato de la API,
│                            semana, layout del horario, estadísticas. Probado en Windows/Linux/macOS.
├── iOS/                     App SwiftUI (iOS 17+). Proyecto descrito en project.yml (XcodeGen).
├── Server/                  API: Hummingbird 2 + PostgresNIO + JWTKit.
├── migrations/              Migraciones SQL numeradas por fecha y orden (ver migrations/README.md).
├── docker-compose.yml       PostgreSQL + API para desarrollo local.
└── .env.example             Variables de entorno del servidor.
```

## Puesta en marcha

### 1. Backend (Windows, macOS o Linux, con Docker)

```bash
cp .env.example .env          # ajusta DB_PASSWORD, APPLE_BUNDLE_ID y MICROSOFT_CLIENT_ID
docker compose up -d --build  # levanta Postgres y la API; las migraciones se aplican solas
curl http://localhost:8080/health   # → ok
```

Si el puerto 8080 de tu equipo está ocupado, define `API_PORT=8081` en `.env`.

### 2. App iOS (en la Mac)

```bash
brew install xcodegen
cd iOS
xcodegen                      # genera MyCalendar.xcodeproj a partir de project.yml
open MyCalendar.xcodeproj
```

Antes de compilar en tu iPhone, edita `iOS/Config/Shared.xcconfig`:

| Variable | Qué poner |
|---|---|
| `APP_BUNDLE_ID` | Un bundle id único tuyo (p. ej. `com.tunombre.mycalendar`). Debe coincidir con `APPLE_BUNDLE_ID` del `.env`. |
| `DEVELOPMENT_TEAM` | Tu Team ID (Xcode → Settings → Accounts), o elígelo en *Signing & Capabilities*. |
| `MICROSOFT_CLIENT_ID` | El *Application (client) ID* de Microsoft Entra (ver abajo). |

Y en `iOS/Config/Debug.xcconfig`, `API_BASE_URL`:
- **Simulador:** `http:/$()/localhost:8080`
- **iPhone físico:** la IP de tu Mac en la red local, p. ej. `http:/$()/192.168.1.20:8080` (iPhone y Mac en la misma Wi-Fi).

Sin backend también puedes probar la app: en la pantalla de inicio toca **"Probar sin cuenta"** (modo local con datos de ejemplo).

### 3. Sign in with Apple

1. En [developer.apple.com](https://developer.apple.com/account) → *Identifiers*, registra el bundle id con la capacidad **Sign in with Apple** (Xcode lo hace solo con firma automática).
2. El entitlement ya está declarado en `project.yml`.
3. El servidor verifica el `id_token` contra las claves públicas de Apple, con audiencia = `APPLE_BUNDLE_ID`.

> Sign in with Apple requiere el Apple Developer Program (pago). Con un equipo personal gratuito, Xcode no podrá firmar la app mientras exista el entitlement: quita temporalmente el bloque `entitlements` de `project.yml`, vuelve a ejecutar `xcodegen` y usa Microsoft o el modo sin cuenta.

### 4. Inicio de sesión con Microsoft (cuenta de Windows / Outlook / trabajo)

1. [portal.azure.com](https://portal.azure.com) → **Microsoft Entra ID** → **App registrations** → *New registration*.
2. *Supported account types*: **Accounts in any organizational directory and personal Microsoft accounts**.
3. *Authentication* → *Add a platform* → **iOS / macOS** (o *Mobile and desktop applications*) con redirect URI `msauth.<APP_BUNDLE_ID>://auth`.
4. Copia el **Application (client) ID** en `MICROSOFT_CLIENT_ID` (xcconfig y `.env`).

No hace falta un client secret: la app es un cliente público y usa PKCE.

## Desarrollo en Windows

Se puede trabajar el núcleo y el servidor sin Mac:

```powershell
cd Packages\CalendarCore
swift test                       # pruebas del núcleo

docker compose up -d --build     # servidor + Postgres
```

La app SwiftUI solo compila en macOS con Xcode.

## API

| Método | Ruta | Descripción |
|---|---|---|
| GET | `/health` | Estado del servidor |
| POST | `/auth/login` | `{provider, idToken, nonce, displayName?}` → `{token, expiresAt, user}` |
| POST | `/auth/logout` | Revoca el token actual |
| GET | `/api/me` | Perfil |
| GET | `/api/events?from&to` | Actividades en un rango (ISO 8601) |
| GET | `/api/events/changes?since` | Sincronización incremental (incluye borrados) |
| PUT | `/api/events/{id}` | Crear o actualizar (id generado por la app) |
| PATCH | `/api/events/{id}/completion` | `{isCompleted}` |
| DELETE | `/api/events/{id}` | Borrado lógico |
| GET / PUT | `/api/settings` | Tema, horario, avisos |

Todas las rutas `/api/*` requieren `Authorization: Bearer <token>`.

## Decisiones de rendimiento

- **Local primero:** los datos se cargan desde disco al abrir; crear, editar o completar se refleja al instante y se envía al servidor después (con reintentos si no hay red).
- **Cálculo una sola vez:** el layout de la semana, las estadísticas y los próximos eventos se calculan al cambiar los datos, no al dibujar. Un índice por semana evita recorrer todas las actividades al navegar.
- **Dibujo barato:** la cuadrícula del horario es un único `Canvas`; solo los bloques de actividad son vistas.
- **Sin `DateFormatter`:** formato de fechas en español propio, determinista y rápido.
- **Servidor:** SQL directo (sin ORM), índices parciales por usuario/fecha, sesiones validadas con caché en memoria y solo el hash del token en la base de datos.
