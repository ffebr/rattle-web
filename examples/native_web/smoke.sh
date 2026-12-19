#!/usr/bin/env bash
# Run as the local PostgreSQL role, against a dedicated test database.
set -euo pipefail
cd "$(dirname "$0")"
: "${PGDATABASE:?Set PGDATABASE to an isolated test database}"
[[ $PGDATABASE == *_test ]] || { echo 'Expected a database ending in _test' >&2; exit 1; }
export PORT=${PORT:-18080}
export PGUSER=${PGUSER:-$(id -un)}
export PGHOST=${PGHOST:-/var/run/postgresql}
export PGPORT=${PGPORT:-5432}
export PGSOCKET=$PGHOST/.s.PGSQL.$PGPORT
psql -X -v ON_ERROR_STOP=1 -f schema.sql
"${1:-out/web}" &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; wait "$pid" || true' EXIT
for i in {1..100}; do
    kill -0 "$pid"
    if curl -fsS "http://127.0.0.1:$PORT/health" >/dev/null 2>&1; then
        kill -0 "$pid"
        python3 test.py
        exit
    fi
    sleep .05
done
exit 1
