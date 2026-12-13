# Agent Navigation

## Remotes and issue tracker

- `origin` (`10Plaiz/gdgoc-2`) is the issue tracker. Always pass `-R 10Plaiz/gdgoc-2` to `gh issue` commands (`gh` defaults to `upstream`).
- `upstream` (`RedzerRiley/gdgoc-website-2526`) is the upstream PR target.

## Database and architecture docs

- Database rules and local workflow: `gdgoc/supabase/README.md`
- Shared foundation ownership: `docs/adr/0008-foundation-owns-shared-database-objects.md`
- Architecture decisions: `docs/adr/` (ADRs 0002, 0004-0007 and `GLOSSARY.md` live on `docs/adrs-and-glossary` until upstream PR #13 merges)
- Coding standards for review: `CODING_STANDARDS.md`

## Verification

- Run `npm run db:verify` from `gdgoc/` to start Docker Desktop and local Supabase in one shell session and run `db reset`, `test db`, and `db advisors --local`.
