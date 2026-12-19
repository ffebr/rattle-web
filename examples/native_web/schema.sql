CREATE TABLE IF NOT EXISTS tasks (
    id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    title text NOT NULL CHECK (octet_length(title) BETWEEN 1 AND 512),
    done boolean NOT NULL DEFAULT false
);
