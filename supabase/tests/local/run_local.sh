#!/usr/bin/env bash
# Builds throw-away PostgreSQL databases from supabase/migrations and runs every
# database test on them. It needs only PostgreSQL (tested with version 16): no Docker, no
# internet, no Supabase account. It never connects to a real project.
#
#   bash supabase/tests/local/run_local.sh
#
# PG_BIN can point to the folder with initdb, pg_ctl and psql.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
migrations="$here/../../migrations"

if [[ -z "${PG_BIN:-}" ]]; then
  PG_BIN="$(ls -d /usr/lib/postgresql/*/bin 2>/dev/null | sort -V | tail -1 || true)"
  [[ -n "$PG_BIN" ]] || PG_BIN="$(dirname "$(command -v initdb)")"
fi

work="$(mktemp -d)"
port="${PG_TEST_PORT:-55432}"

# PostgreSQL refuses to run as root, so in a container it runs as "postgres".
as_db_user() { "$@"; }
if [[ "$(id -u)" == "0" ]]; then
  chown postgres "$work"
  as_db_user() { (cd / && runuser -u postgres -- "$@"); }
fi

cleanup() {
  as_db_user "$PG_BIN/pg_ctl" -D "$work/data" -m immediate stop >/dev/null 2>&1 || true
  rm -rf "$work"
}
trap cleanup EXIT

as_db_user "$PG_BIN/initdb" -D "$work/data" -U supabase_admin -A trust --no-sync >/dev/null
as_db_user "$PG_BIN/pg_ctl" -D "$work/data" -w -l "$work/log" \
  -o "-p $port -c listen_addresses='' -c unix_socket_directories='$work' -c fsync=off -c deadlock_timeout=50ms -c wal_level=logical" \
  start >/dev/null

export PGHOST="$work" PGPORT="$port" PGOPTIONS="-c client_min_messages=warning"

sql() { # user database file...
  local user="$1" database="$2"; shift 2
  local file
  for file in "$@"; do
    "$PG_BIN/psql" -X -q -v ON_ERROR_STOP=1 -U "$user" -d "$database" -f "$file"
  done
}

new_database() { # name
  "$PG_BIN/psql" -X -q -U supabase_admin -d postgres \
    -c "DROP DATABASE IF EXISTS together_test" \
    -c "DROP ROLE IF EXISTS postgres, anon, authenticated, service_role, supabase_storage_admin" \
    -c "CREATE DATABASE together_test"
  sql supabase_admin together_test "$here/00_supabase_shim.sql"
}

migrate() { # file name...
  local name
  for name in "$@"; do
    # One transaction per file, as the Supabase CLI does it.
    "$PG_BIN/psql" -X -q -1 -v ON_ERROR_STOP=1 -U postgres -d together_test -f "$migrations/$name" \
      || { echo "FAILED: $name" >&2; return 1; }
  done
}

run_tests() { # file...
  PGOPTIONS="-c client_min_messages=notice" \
    sql postgres together_test "$here/01_test_helpers.sql" "$@" 2>&1 \
    | sed -E 's/^psql:[^ ]+ NOTICE:  //'
}

baseline="20261105180000_live_baseline.sql"
mapfile -t newer < <(cd "$migrations" && ls ./*.sql | sed 's|^\./||' | grep -vx "$baseline")

echo "== 1. An empty project =="
new_database
migrate "$baseline" "${newer[@]}"
echo "ok - every migration runs on an empty database"
migrate "${newer[@]}"
echo "ok - every newer migration can run a second time"
run_tests "$here/10_access_rules_test.sql" "$here/20_pairing_test.sql" "$here"/5*_test.sql
bash "$here/30_concurrency_test.sh" "$PG_BIN"

echo "== 2. A copy of the live project, with content =="
new_database
migrate "$baseline"
run_tests "$here/40_live_copy.sql"
"$PG_BIN/psql" -X -q -v ON_ERROR_STOP=1 -U supabase_admin -d together_test \
  -c "CREATE EVENT TRIGGER ensure_rls ON ddl_command_end EXECUTE FUNCTION public.rls_auto_enable()"
migrate "${newer[@]}"
run_tests "$here/41_live_copy_test.sql"
if message="$(migrate "$baseline" 2>&1)"; then
  echo "NOT OK - the baseline ran on a database that already has Together's tables" >&2
  exit 1
fi
grep -q "nothing was changed" <<<"$message"
echo "ok - the baseline refuses to run on a database that is already in use"

echo
echo "All database tests passed (PostgreSQL $("$PG_BIN/psql" -X -At -U supabase_admin -d postgres -c 'SHOW server_version'))."
