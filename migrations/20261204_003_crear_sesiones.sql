-- Versión:     20261204_003
-- Fecha:       2026-12-04
-- Descripción: Sesiones de la API. Solo se guarda el SHA-256 (hex) del token, nunca el
--              token en claro: una filtración de la base no permite suplantar a nadie.

CREATE TABLE sessions (
    token_hash  text PRIMARY KEY CHECK (char_length(token_hash) = 64),
    user_id     uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    provider    text NOT NULL CHECK (provider IN ('apple', 'microsoft')),
    created_at  timestamptz NOT NULL DEFAULT now(),
    expires_at  timestamptz NOT NULL
);

CREATE INDEX sessions_user_id_idx ON sessions (user_id);
CREATE INDEX sessions_expires_at_idx ON sessions (expires_at);
