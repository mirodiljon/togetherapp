#!/usr/bin/env bash
# Several phones pressing "approve" at the same moment. Each round opens real,
# separate database connections, holds them all at a gate and lets them go
# together. run_local.sh calls this file.
set -euo pipefail

psql_bin="$1/psql"
db() { "$psql_bin" -X -q -At -v ON_ERROR_STOP=1 -U postgres -d together_test "$@"; }

rounds=15
for ((round = 1; round <= rounds; round++)); do
  # a and b invite each other. c asks a, and d asks c. So a, b and c can each end
  # up in two pairs at once if the database lets two approvals through.
  db >/dev/null <<SQL
SELECT tests.add_user('race$round-' || n) FROM unnest(ARRAY['a','b','c','d']) AS n;
INSERT INTO public.pair_invites (id, owner_id, code, expires_at)
SELECT md5('invite$round-' || n)::UUID, tests.uid('race$round-' || n),
       translate(upper(substr(md5('code$round-' || n), 1, 6)), '01', 'XY'), NOW() + INTERVAL '10 minutes'
FROM unnest(ARRAY['a','b','c']) AS n;
INSERT INTO public.pair_requests (id, invite_id, sender_id, receiver_id)
SELECT md5('race$round-' || r.sender || r.receiver)::UUID, md5('invite$round-' || r.receiver)::UUID,
       tests.uid('race$round-' || r.sender), tests.uid('race$round-' || r.receiver)
FROM (VALUES ('b','a'), ('a','b'), ('c','a'), ('d','c')) AS r(sender, receiver)
WHERE TRUE;
SQL

  coproc GATE { "$psql_bin" -X -q -At -U postgres -d together_test; }
  gate_pid="$GATE_PID"
  echo "SELECT pg_advisory_lock(4242); SELECT 'closed';" >&"${GATE[1]}"
  while read -r line <&"${GATE[0]}"; do [[ "$line" == "closed" ]] && break; done

  pids=()
  for press in "a ba" "a ba" "b ab" "a ca" "c dc"; do
    read -r owner request <<<"$press"
    db >/dev/null 2>&1 <<SQL &
BEGIN;
SELECT pg_advisory_xact_lock_shared(4242);
SELECT tests.as_user('race$round-$owner');
SELECT public.approve_pair_request(md5('race$round-$request')::UUID);
SELECT pg_sleep(0.05);
COMMIT;
SQL
    pids+=("$!")
  done
  until [[ "$(db -c "SELECT COUNT(*) FROM pg_locks WHERE locktype = 'advisory' AND objid = 4242 AND NOT granted")" == "5" ]]; do
    sleep 0.01
  done
  echo "SELECT pg_advisory_unlock(4242); \\q" >&"${GATE[1]}"
  # A losing approval ends with an error, which is what should happen.
  for pid in "${pids[@]}"; do wait "$pid" || true; done
  wait "$gate_pid" 2>/dev/null || true

  result="$(db -c "
    SELECT COUNT(DISTINCT m.couple_id) >= 1
       AND bool_and((SELECT COUNT(*) FROM public.couple_members x WHERE x.couple_id = m.couple_id) = 2)
       AND COUNT(*) = COUNT(DISTINCT m.user_id)
    FROM public.couple_members m
    WHERE m.user_id IN (SELECT tests.uid('race$round-' || n) FROM unnest(ARRAY['a','b','c','d']) AS n)")"
  if [[ "$result" != "t" ]]; then
    echo "NOT OK - round $round: the approvals left wrong pairs" >&2
    exit 1
  fi
done

empty="$(db -c "SELECT COUNT(*) FROM public.couples c WHERE NOT EXISTS (SELECT 1 FROM public.couple_members m WHERE m.couple_id = c.id)")"
if [[ "$empty" != "0" ]]; then
  echo "NOT OK - $empty pairs without members" >&2
  exit 1
fi
echo "ok - five approvals at the same moment never put a person into two pairs ($rounds rounds)"
