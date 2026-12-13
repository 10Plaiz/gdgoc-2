# Coding Standards

Documented architecture rules live in `docs/adr/` and `gdgoc/supabase/README.md`. This file records judgement-call conventions for `/code-review`.

## Database migrations and RPCs

- **Domain-aligned names.** Name migration files, doc files, and SQL table aliases after what they own today (for example `m` for Member `public."Users"`). Do not leave stale prefixes or aliases from removed tables or moved shared objects.
- **Single source of truth for validation.** Enforce column presence, bounds, and allowed values with table `NOT NULL` and `CHECK` constraints rather than repeating identical `IF` checks across RPCs.
- **Avoid duplicating aggregate expressions.** Compute shared aggregates (such as `total_reactions`) once inside a subquery or CTE and reference the alias in `SELECT` and `ORDER BY`.
- **Scope feature privilege tests.** Feature pgTAP tests that check `anon` or `authenticated` function grants must filter to their own feature prefix (for example `p.proname like '%freedom_wall%'`). Reserve foundation tests (`administrators.test.sql`) for universal zero-exception invariants.
