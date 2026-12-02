# Events database: review findings and prototype fixes

Throwaway prototype branch. Nothing here is applied to the migrations. It records the evidence behind the 10 review findings (B1–B10) in the Events schema proposal PR, so the fixes can be chosen and implemented later.

It lives outside `supabase/tests/database/`, so `npx supabase test db` does not run it.

## Files

| Path | What |
|---|---|
| `zz_verify_findings_b.test.sql` | pgTAP tests that reproduce each finding. They fail (red) on the proposal branch by design. |
| `probes.sql` | SQL probes run as `anon` and as a Member who is not an Administrator |
| `http-probes-v3.mjs` | The same checks through the real Supabase API |
| `cap-race.mjs` | Parallel uploads against the 21-file cap (B3) |
| `lock-contention.sh` | Photo-cap lock blocking timeline inserts (B9) |
| `fixes/P*.sql` | Prototype fixes, one file per option. Each was applied on top of the migrations and run against the full suite. |
| `fixes/event_media_p1fixture.test.sql` | The one-line fixture change P1a needs |
| `results/` | `db reset` and test output for each prototype. Local paths are replaced with `<repo>` and `<scratch>`. |

## Finding to fix

| Finding | Chosen prototype | Alternatives tried |
|---|---|---|
| B1 unreferenced files readable | P1a | P1b |
| B2 signed URL outlives unpublishing | none (app-side) | |
| B3 uploads overrun the file cap | P7d | P7a, P7b, P7c |
| B4 `events.id` editable | P2a | P2b |
| B5 publish without venue, cover, description | P3a (waits on Q3) | P3b |
| B6 published-only filter per page | P4b (waits on Q2) | P4a |
| B7 `cover_path` names a missing file | none (app-side) | |
| B8 `service_role` runs RLS helpers | P6 | |
| B9 photo-cap lock blocks timeline inserts | P9 | |
| B10 Members edit own email and `created_at` | P10 | |

P1a + P2a + P4b + P6 + P7d + P9 + P10 apply together and pass the full suite, given the P1a fixture change. P7d needs TRIGGER rights on `storage.objects`, which is not verified on a hosted project.

All test data uses fake `@example.com` addresses.
