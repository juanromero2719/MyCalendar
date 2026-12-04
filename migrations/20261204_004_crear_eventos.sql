-- Versión:     20261204_004
-- Fecha:       2026-12-04
-- Descripción: Actividades del calendario. El `id` lo genera la app (UUID) para poder
--              crear eventos sin conexión; el borrado es lógico (`deleted_at`) para que
--              la sincronización incremental pueda propagar las eliminaciones.

CREATE TABLE events (
    id                uuid PRIMARY KEY,
    user_id           uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    title             text NOT NULL CHECK (char_length(title) BETWEEN 1 AND 200),
    notes             text NOT NULL DEFAULT '',
    kind              text NOT NULL CHECK (kind IN ('class', 'work', 'study', 'gym', 'task', 'project', 'personal')),
    starts_at         timestamptz NOT NULL,
    ends_at           timestamptz NOT NULL,
    due_at            timestamptz,
    is_completed      boolean NOT NULL DEFAULT false,
    completed_at      timestamptz,
    location_name     text,
    latitude          double precision CHECK (latitude BETWEEN -90 AND 90),
    longitude         double precision CHECK (longitude BETWEEN -180 AND 180),
    reminder_minutes  integer CHECK (reminder_minutes BETWEEN 0 AND 10080),
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    deleted_at        timestamptz,
    CONSTRAINT events_time_range CHECK (ends_at > starts_at),
    CONSTRAINT events_location_complete CHECK (
        (latitude IS NULL AND longitude IS NULL AND location_name IS NULL)
        OR (latitude IS NOT NULL AND longitude IS NOT NULL AND location_name IS NOT NULL)
    )
);

CREATE TRIGGER events_set_updated_at
    BEFORE UPDATE ON events
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- Horario semanal: eventos vivos de un usuario por rango de fechas.
CREATE INDEX events_user_starts_idx ON events (user_id, starts_at) WHERE deleted_at IS NULL;
-- Sincronización incremental: cambios desde una fecha (incluye borrados).
CREATE INDEX events_user_updated_idx ON events (user_id, updated_at);
-- Próximas entregas.
CREATE INDEX events_user_due_idx ON events (user_id, due_at) WHERE due_at IS NOT NULL AND deleted_at IS NULL;
