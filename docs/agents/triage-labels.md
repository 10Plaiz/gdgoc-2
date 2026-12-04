# Triage Labels

The skills speak in terms of five canonical triage roles. This file maps those roles to the actual label strings used in this repo's issue tracker (GitHub issues on `RedzerRiley/gdgoc-website-2526`). The labels are plain English so every teammate can read them at a glance.

| Label in mattpocock/skills | Label in our tracker | Meaning                                              |
| -------------------------- | -------------------- | ---------------------------------------------------- |
| `needs-triage`             | `needs review`       | Someone needs to look at this and decide what to do  |
| `needs-info`               | `needs more info`    | Waiting for the reporter to explain more             |
| `ready-for-agent`          | `ready for AI`       | Fully explained; an AI agent can do it alone         |
| `ready-for-human`          | `ready for a person` | Needs a person to build it                           |
| `wontfix`                  | `won't do`           | We decided not to do this                            |

When a skill mentions a role (e.g. "apply the AFK-ready triage label"), use the corresponding label string from this table. The labels contain spaces, so always quote them: `--add-label "ready for AI"`.

The labels are defined in [`.github/labels.yml`](../../.github/labels.yml), and the Labels workflow creates them. To rename one, change it there and in this table.
