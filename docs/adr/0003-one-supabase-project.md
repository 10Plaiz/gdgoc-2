---
status: accepted
---

# One Supabase project per environment

Events, the Freedom Wall, Announcements, the Officers and Members page, and the existing Officers and Products content all share a single Supabase project per environment instead of separate per-feature databases. We run two auto-deployed Dokploy services (`gdgoc-prod` on `main` and `gdgoc-dev` on `dev`), so the Free Plan's two active projects map one-to-one to `dev` and `prod` and `dev` migrations never hit production. Per the Sprint 1 PRD (§5.5), these projects are recreated under an organisation-owned account that can be handed over to the officers each year. When cutting over to the organisation account, update the hardcoded `uaxkzwllsbpwgoeapvem.supabase.co` host in `gdgoc/next.config.js` (`images.remotePatterns`).

- **Code:** tables in `public` are grouped by feature into migration files under `gdgoc/supabase/migrations/`.
- **Internals:** helpers such as `is_admin()` and the cleanup jobs sit in a `private` schema that the website's API never exposes.

We rejected separate projects for four reasons:

- The Free Plan allows only **two active projects per person**, which already go to `dev` and `prod`.
- Storage, egress and monthly-user quotas are **per organisation**, so splitting adds no capacity.
- Auth is per project, so Members would need separate accounts.
- Tables in different projects can't reference each other, so the moderation log couldn't point at Wall Posts, and the review queue couldn't join Submissions with the Administrator flag.

Separation for organisation and security comes from per-feature migrations, Row Level Security and the `private` schema instead.

## Consequences

One free project per environment has no automated backups for `Users`, `Officers`, `Products`, or moderation logs, and pauses after inactivity. Two safeguards are planned (neither exists yet):

- **Planned keep-alive.** A cron job on the Dokploy VPS or an external uptime ping reads the database every few days so the project never pauses. Do not rely on GitHub Actions `schedule` alone, because GitHub disables scheduled workflows after 60 days of repository inactivity.
- **Planned weekly export.** A weekly export saves Events and CMS content without member data. Its storage target and restore flow are not set up yet.
