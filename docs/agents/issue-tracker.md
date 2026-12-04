# Issue tracker

**Active mode: GitHub issues on `RedzerRiley/gdgoc-website-2526`**, planned on a GitHub Project board that works like Jira. Any old `.scratch/` tickets that still matter move to GitHub issues; `.scratch/` stays only for private notes and `handoff` files.

Every piece of work has an issue before it has a branch. The issue is where the decision, the discussion and the link to the PR live, so the whole team (and every agent) sees the same state.


## Conventions

- **Create an issue**: `gh issue create -R RedzerRiley/gdgoc-website-2526 --title "..." --body "..." --label feature --label "needs review"`. Use a heredoc for multi-line bodies. The CLI skips the issue forms in `.github/ISSUE_TEMPLATE/`, so add the labels a form would: one type (`feature`, `bug`, `chore`) plus `needs review`, or `epic` alone.
- **Read an issue**: `gh issue view -R RedzerRiley/gdgoc-website-2526 <number> --json number,title,body,labels,comments`.
- **List issues**: `gh issue list -R RedzerRiley/gdgoc-website-2526 --state open --json number,title,body,labels,comments --jq '[.[] | {number, title, body, labels: [.labels[].name], comments: [.comments[].body]}]'` with appropriate `--label` and `--state` filters.
- **Make an issue a sub-issue of a parent**: `gh issue create -R RedzerRiley/gdgoc-website-2526 --parent <parent> ...`, or `gh issue edit -R RedzerRiley/gdgoc-website-2526 <parent> --add-sub-issue <child>` afterwards (`gh` 2.94+). Older `gh`: `gh api --method POST repos/RedzerRiley/gdgoc-website-2526/issues/<parent>/sub_issues -F sub_issue_id=<child-db-id>` (database id, as in **Blocking** below). Without sub-issues, put `Part of #<parent>` at the top of the child body.
- **Blocking**: GitHub's **native issue dependencies**, the canonical, UI-visible representation. Add an edge with `gh issue create -R RedzerRiley/gdgoc-website-2526 --blocked-by <n>,<n> ...` or `gh issue edit -R RedzerRiley/gdgoc-website-2526 <child> --add-blocked-by <blocker>` (`gh` 2.94+). Older `gh`: `gh api --method POST repos/RedzerRiley/gdgoc-website-2526/issues/<child>/dependencies/blocked_by -F issue_id=<blocker-db-id>`, where `<blocker-db-id>` is the blocker's numeric **database id** (`gh api repos/RedzerRiley/gdgoc-website-2526/issues/<n> --jq .id`, _not_ the `#number` or `node_id`). Where dependencies aren't available, fall back to a `Blocked by: #<n>, #<n>` line at the top of the child body. A ticket is unblocked when every blocker is closed.
- **Count open blockers**: `gh api repos/RedzerRiley/gdgoc-website-2526/issues/<n> --jq .issue_dependencies_summary.blocked_by` (open blockers only; 0 means startable). `gh issue view -R RedzerRiley/gdgoc-website-2526 <n> --json blockedBy` also lists closed blockers, so filter it: `--jq '[.blockedBy.nodes[] | select(.state == "OPEN")] | length'`.
- **Comment on an issue**: `gh issue comment -R RedzerRiley/gdgoc-website-2526 <number> --body "..."`
- **Apply / remove labels**: `gh issue edit -R RedzerRiley/gdgoc-website-2526 <number> --add-label "..."` / `--remove-label "..."`
- **Close**: post the explanation with `gh issue comment -R RedzerRiley/gdgoc-website-2526 <number> --body "..."`, then `gh issue close -R RedzerRiley/gdgoc-website-2526 <number>`. On an already-closed issue, `gh issue close -R RedzerRiley/gdgoc-website-2526 --comment` drops the comment and still exits 0.

Always target the canonical repo with `-R RedzerRiley/gdgoc-website-2526`. This works the same from a clone of upstream or of a fork, whatever the remotes are named.

File issues only into the user's own repo. Never file into `mattpocock/skills` (the repo these skills come from) unless the user owns it. In a fork, `gh` can default to the upstream parent, so before the first `gh issue create -R RedzerRiley/gdgoc-website-2526` of a session, check the target with `gh repo view --json nameWithOwner` and confirm it with the user if it is not their repo.

## Pull requests as a triage surface

**PRs as a request surface: no.** _(Set to `yes` if this repo treats external PRs as feature requests; `/triage` reads this flag.)_

When set to `yes`, PRs run through the same labels and states as issues, using the `gh pr` equivalents:

- **Read a PR**: `gh pr view -R RedzerRiley/gdgoc-website-2526 <number>`, then `gh pr view -R RedzerRiley/gdgoc-website-2526 <number> --comments` (off a TTY, `--comments` prints only the comments, not the body), and `gh pr diff -R RedzerRiley/gdgoc-website-2526 <number>` for the diff.
- **List external PRs for triage**: `gh api --paginate 'repos/RedzerRiley/gdgoc-website-2526/pulls?state=open' --jq '.[] | select(.author_association | IN("OWNER","MEMBER","COLLABORATOR") | not) | {number, title, author: .user.login, author_association, labels: [.labels[].name]}'`.
- **Comment / label / close**: `gh pr comment -R RedzerRiley/gdgoc-website-2526`, `gh pr edit -R RedzerRiley/gdgoc-website-2526 --add-label`/`--remove-label`, `gh pr close -R RedzerRiley/gdgoc-website-2526`.

GitHub shares one number space across issues and PRs, so a bare `#42` may be either: resolve with `gh pr view -R RedzerRiley/gdgoc-website-2526 42` and fall back to `gh issue view -R RedzerRiley/gdgoc-website-2526 42`.

## When a skill says "publish to the issue tracker"

Create a GitHub issue.

## When a skill says "fetch the relevant ticket"

Read it as in **Read an issue** above.

## Wayfinding operations

Used by `/wayfinder`. The **map** is a single issue with **child** issues as tickets.

- **Map**: a single issue labelled `wayfinder:map`, holding the Notes / Decisions-so-far / Fog body. `gh issue create -R RedzerRiley/gdgoc-website-2526 --label wayfinder:map`.
- **Child ticket**: an issue linked to the map as a GitHub sub-issue (see **Make an issue a sub-issue of a parent**). Where sub-issues aren't enabled, add the child to a task list in the map body and put `Part of #<map>` at the top of the child body. Labels: `wayfinder:<type>` (`research`/`prototype`/`grilling`/`task`). Once claimed, the ticket is assigned to the driving dev.
- **Blocking**: see **Blocking** under Conventions.
- **Frontier query**: list the map's open sub-issues with no assignee and no open blocker, in map order; the first wins. `gh api --paginate repos/RedzerRiley/gdgoc-website-2526/issues/<map>/sub_issues --jq '.[] | select(.state == "open" and (.assignees | length) == 0 and .issue_dependencies_summary.blocked_by == 0) | "#\(.number) \(.title)"'`. Without sub-issues, read the children from the map's task list instead, and drop any with an assignee or an open issue in its `Blocked by` line.
- **Claim**: `gh issue edit -R RedzerRiley/gdgoc-website-2526 <n> --add-assignee @me`, the session's first write.
- **Resolve**: `gh issue comment -R RedzerRiley/gdgoc-website-2526 <n> --body "<answer>"`, then `gh issue close -R RedzerRiley/gdgoc-website-2526 <n>`, then append a context pointer (gist + link) to the map's Decisions-so-far.

## Planning with GitHub Projects (Jira-style)

The team plans on one GitHub Project owned by the canonical repo's owner. It does what a Jira board does, using GitHub's own features. Agents and people use the same mapping:

| Jira | Here |
| --- | --- |
| Epic | A parent issue labelled `epic`. The spec `to-spec` writes is the epic; its tickets are **sub-issues** of it |
| Story, task, bug | An issue with one type label: `feature`, `bug` or `chore` |
| Component | An `area: …` label (the list is in [`.github/labels.yml`](../../.github/labels.yml)) |
| Workflow status | The Project's **Status** field: Backlog, Ready, In progress, In review, Done |
| Sprint | The Project's **Sprint** iteration field |
| Story points | Not used yet. Add an **Estimate** field only once the team wants velocity |
| Priority | The Project's **Priority** field: P0 (blocks the sprint), P1, P2 |
| Fix version or release | A milestone, one per PRD release (for example `Sprint 1`) |
| Blocks / is blocked by | Native issue dependencies (see **Blocking** above) |
| Board, backlog, roadmap | Project views: Board by Status, Table grouped by Sprint, Roadmap by Sprint |
| Smart commits | `Closes #<n>` in the PR body; `close-issues-on-dev.yml` closes the issue when the PR merges |

GitHub issue types (Bug, Feature, Task) exist only for organisation-owned repos. This repo is owned by a personal account, so the type labels above stand in for them.

### Rules

- **No issue, no branch.** Find or create the issue first, then name the branch after it (format in [`workflow.md`](workflow.md#branch-verify-ship); `pr-hygiene.yml` warns on a PR that breaks it).
- **Every issue is on the board.** The Project's auto-add workflow puts it there ([`github-setup.md`](github-setup.md)).
- **Assign yourself when you start**, and move the item to *In progress*. One person per issue; split the issue if two people need to work on it.
- **Triage labels and Status do different jobs.** The triage labels in [`triage-labels.md`](triage-labels.md) say whether an issue is understood well enough to build. Status says where the work is. Only an issue labelled `ready for AI` or `ready for a person` moves to *Ready*.
- **Link the PR to the issue** with `Closes #<n>` in the PR body. `close-issues-on-dev.yml` closes the issue when the PR merges into `dev`, and the Project moves it to *Done*.
- **Keep the issue current.** Decisions made in chat, in a PR review or by an agent go back to the issue as a comment, so the next person or agent starts from the issue, not from memory.
- **Sprint planning.** At the start of each sprint, the team moves *Ready* items into the sprint and sets priority. Anything not done at the end rolls into the next sprint, with a comment saying why.

### Commands

Project commands need the `project` scope once: `gh auth refresh -s project`.

- **Add an existing issue**: `gh project item-add <project-number> --owner RedzerRiley --url https://github.com/RedzerRiley/gdgoc-website-2526/issues/<n>`
- **See the board**: `gh project item-list <project-number> --owner RedzerRiley`
- **Set Status, Sprint or Priority**: easiest in the board UI. From the CLI, `gh project item-edit` needs the item, field and option IDs (`gh project field-list <project-number> --owner RedzerRiley`).

The labels, Project fields and built-in workflows are set up once by a repo admin: see [`github-setup.md`](github-setup.md).
