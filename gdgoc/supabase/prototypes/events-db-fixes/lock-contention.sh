#!/usr/bin/env bash
# Two sessions: A inserts a Gallery photo and holds its transaction; B adds a
# Timeline item to the same Event with a 1.5 s lock timeout.
PSQL="docker exec -i supabase_db_gdgoc psql -U postgres -d postgres -X -At -q"
E=$($PSQL -c "insert into public.events (title, category, starts_at, ends_at) values ('Lock probe', 'talk', now() + interval '1 day', now() + interval '2 days') returning id" | head -1)
F=$($PSQL -c "insert into public.events (title, category, starts_at, ends_at) values ('Lock control', 'talk', now() + interval '1 day', now() + interval '2 days') returning id" | head -1)
( printf "begin;\ninsert into public.event_photos (event_id, path) values ('%s', '%s/lock.webp');\nselect pg_sleep(5);\nrollback;\n" "$E" "$E" | $PSQL > /dev/null 2>&1 ) &
sleep 1.5
t0=$(date +%s%N)
B=$(printf "set lock_timeout = '1500ms';\ninsert into public.event_timeline_items (event_id, starts_at, title) values ('%s', now() + interval '1 day', 'x');\n" "$E" | $PSQL 2>&1 | tr '\n' ' ')
t1=$(date +%s%N)
C=$(printf "set lock_timeout = '1500ms';\ninsert into public.event_timeline_items (event_id, starts_at, title) values ('%s', now() + interval '1 day', 'x');\n" "$F" | $PSQL 2>&1 | tr '\n' ' ')
wait
echo "same Event: ${B:-ok} ($(( (t1 - t0) / 1000000 )) ms)"
echo "other Event (control): ${C:-ok}"
$PSQL -c "delete from public.events where id in ('$E', '$F')" > /dev/null
