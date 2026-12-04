# GitHub setup (repo admin, one time)

What a maintainer of `RedzerRiley/gdgoc-website-2526` sets up by hand. Everything else is in `.github/` and runs on its own.

Labels need no setup. The Labels workflow (`.github/workflows/labels.yml`) creates them from [`.github/labels.yml`](../../.github/labels.yml) whenever that file changes on `dev` or `main`. If they are missing, run it from Actions → Labels → Run workflow.

1. Create the Project (New project → Board), owned by `RedzerRiley`, and link it to the repo. Add the fields **Status** (Backlog, Ready, In progress, In review, Done), **Sprint** (iteration) and **Priority** (P0, P1, P2). No Estimate field for now.
2. Turn on the Project's built-in workflows: *Auto-add to project* for this repo's issues, *Item closed → Done* and *Pull request merged → Done*.
3. Add a milestone for each PRD release, for example `Sprint 1`.
4. Write the Project's title and number into [`issue-tracker.md`](issue-tracker.md), replacing `<project title>` and `<project-number>`.

PR hygiene warns for the first sprint, then becomes blocking. To make it blocking, have `.github/workflows/pr-hygiene.yml` print `::error::` and exit non-zero instead of warning, then require its check on `dev` in branch protection.
