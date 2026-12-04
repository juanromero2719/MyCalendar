-- Versión:     20261204_001
-- Fecha:       2026-12-04
-- Descripción: Función reutilizable para los triggers que mantienen `updated_at`
--              al día en cada UPDATE. La sincronización de la app depende de esta columna.

CREATE OR REPLACE FUNCTION set_updated_at() RETURNS trigger AS $$
BEGIN
    NEW.updated_at := now();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;
