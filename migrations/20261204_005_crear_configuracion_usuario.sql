-- Versión:     20261204_005
-- Fecha:       2026-12-04
-- Descripción: Preferencias por usuario (tema Default/Pink, rango de horas del horario,
--              recordatorio por defecto y notificaciones). Una fila por usuario.

CREATE TABLE user_settings (
    user_id                   uuid PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
    theme                     text NOT NULL DEFAULT 'default' CHECK (theme IN ('default', 'pink')),
    day_start_hour            integer NOT NULL DEFAULT 7 CHECK (day_start_hour BETWEEN 0 AND 23),
    day_end_hour              integer NOT NULL DEFAULT 21 CHECK (day_end_hour BETWEEN 1 AND 24),
    default_reminder_minutes  integer DEFAULT 15 CHECK (default_reminder_minutes BETWEEN 0 AND 10080),
    notifications_enabled     boolean NOT NULL DEFAULT true,
    updated_at                timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT user_settings_hour_range CHECK (day_end_hour > day_start_hour)
);

CREATE TRIGGER user_settings_set_updated_at
    BEFORE UPDATE ON user_settings
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();
