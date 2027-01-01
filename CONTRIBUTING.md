# Contributing to the Salesforce Agent Library

This library is a public catalogue of reusable Agentforce agents.
Its value depends on every agent following the **same structure** so that
anyone can find, understand, and deploy an agent without asking its author.
This document is the governance model — the structure, the checklist, and the
process every contribution must follow.

## 1. Golden Rules

1. **Self-contained** — an agent folder must contain _every_ org-deployable
   component the agent needs (flows, fields, Apex, permission sets). If it
   can't be packaged (e.g. a Messaging channel, org settings, an agent user),
   it must be listed under **External Dependencies** in the agent's README.
2. **One folder per agent** — all of an agent's metadata lives under
   `agents/<Agent_API_Name>/`. Never add metadata outside your agent folder.
3. **Documented** — every agent has a README following the standard template.
   The library index in the root README must list your agent.
4. **Validated** — `scripts/validate-library.sh` and
   `sf project convert source` must pass. CI enforces both on every PR.
5. **No secrets, no org-specific IDs where avoidable** — scrub usernames,
   record IDs, endpoints, and credentials before committing. Values that must
   be adapted per org (e.g. `default_agent_user`) go in the README's
   **Post-Deploy Configuration** section.

## 2. Required Agent Package Structure

```text
agents/<Agent_API_Name>/
├── README.md                          REQUIRED — use the template below
├── TEST-SCRIPT.md                     Expected — conversations to try, with expected results
├── AGENT-SPEC.md                      Recommended — design, actions and safety rules
├── aiAuthoringBundles/                REQUIRED — Agent Script source of truth
│   └── <Agent_API_Name>/
│       ├── <Agent_API_Name>.agent
│       └── <Agent_API_Name>.bundle-meta.xml
├── flows/                             If the agent's actions target flows
├── classes/                           If the agent's actions target Apex
├── objects/<Object>/fields/           Custom fields the agent depends on
├── permissionsets/                    Permissions required to run the agent
└── genAiPromptTemplates/              Prompt templates used by actions
```

Only include the type folders your agent actually needs, but everything the
agent references **must** resolve from inside the folder or be declared as an
external dependency.

Follow Salesforce's [`sf-skills`](https://github.com/forcedotcom/sf-skills)
guidance. Our rules here win where they are stricter.

Before you write the Agent Script, read
[Design patterns](docs/DESIGN-PATTERNS.md). It covers verifying customers,
confirming before saving, and reporting only what an action returned.

### Naming Conventions

- Agent folder name = the agent's **developer name** (API name), e.g.
  `Verification_Agent`.
- Use a generic, capability-describing name (what the agent does), not an
  org- or project-specific one — the library is meant for reuse.
- Flows, fields, and permission sets keep their API names — no renaming
  between org and library.

### Agent README Template

Every `agents/<name>/README.md` must contain these sections:

1. **Purpose** — what the agent does, in 2–3 sentences, and a short list of
   what it can do.
2. **Examples** — a table of what the user says, what the agent answers and what
   it saves. Include a request it refuses. Use made-up names.
3. **Components** — table of every folder/component and why it exists.
4. **External Dependencies** — org prerequisites that are not in the package
   (channels, settings, users, licenses). Write "None" if none.
5. **Deploy** — the exact `sf project deploy start -d agents/<name>` command.
6. **Post-Deploy Configuration** — org-specific values to set after deploy
   (agent user, channel wiring, activation steps).
7. **Testing** — how to verify the agent works (test spec, preview script,
   or manual steps).
8. **Owner** — team or person accountable for the agent.

## 3. Contribution Checklist

Copy this into your PR description (the PR template does it for you) and tick
every box:

- [ ] Agent folder is `agents/<Agent_API_Name>/` and matches the required
      structure above
- [ ] `aiAuthoringBundles` contains the `.agent` source (not just compiled
      planner metadata)
- [ ] All flows, fields, Apex, and permission sets the agent references are
      inside the agent folder
- [ ] External dependencies are declared in the agent README (or "None")
- [ ] Agent README follows the template (all 8 sections)
- [ ] Root `README.md` agent index has a row for this agent
- [ ] No credentials, tokens, personal data, or customer data in any file
- [ ] Org-specific values (usernames, endpoints) are documented as
      post-deploy configuration, not hard-coded where avoidable
- [ ] `./scripts/validate-library.sh` passes locally
- [ ] `sf project convert source` completes without errors
- [ ] Agent was deployed and tested in at least one sandbox/dev org, and the
      Testing section explains how

## 4. Process

1. **Branch** from `main`: `agent/<agent-name>` for new agents,
   `fix/<agent-name>-<topic>` for changes to existing ones.
2. **Build** your agent in a sandbox or dev org, then retrieve the metadata
   into `agents/<Agent_API_Name>/` following the structure above.
3. **Validate** locally: `./scripts/validate-library.sh`.
4. **Open a PR** — the template injects the checklist; CI runs the same
   validation and must be green.
5. **Review** — at least **one approval** from a library maintainer.
   Reviewers check structure, security (rule 5), and that the README is
   enough for a stranger to deploy the agent.
6. **Merge** — squash-merge to keep one commit per contribution.

### Changing an Existing Agent

- Never rename API names of shipped components (breaks consumers' orgs).
- Breaking behaviour changes require a note in the PR description and an
  update to the agent README.
- The agent's **Owner** (from its README) should be requested as reviewer.

## 5. What Gets Rejected

- Metadata dumped outside `agents/<name>/`, or "shared" folders — if two
  agents need the same flow, each ships its own copy (agents must stay
  independently deployable).
- Agents without a README or with an unfilled template.
- Compiled planner bundles without the `.agent` Agent Script source.
- Anything containing secrets or customer data — the pull request will be closed.

## 6. Automated Enforcement

The **Validate Library** GitHub Action runs three required checks on every PR
to `main`, all of which must pass before merge:

| Check           | What it does                                                      | Run locally                                                      |
| --------------- | ----------------------------------------------------------------- | ---------------------------------------------------------------- |
| `validate`      | `scripts/validate-library.sh` (structure/naming) + source convert | `npm run validate:library`                                       |
| `format`        | `prettier --check` across the repo                                | `npm run prettier:verify`                                        |
| `code-analyzer` | `sf code-analyzer run`, fails on **High** severity and above      | `sf code-analyzer run --workspace agents --severity-threshold 2` |

`scripts/validate-library.sh` is pure Bash/awk — no dependencies. Run it and
the formatter before you push:

```bash
./scripts/validate-library.sh
npm install        # first time only, installs Prettier + plugins
npm run prettier   # auto-fix formatting
```

### Hard rules (fail the build)

| #   | Rule                                                                                                                                                                                                                                                 |
| --- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1   | README present with all 8 required sections                                                                                                                                                                                                          |
| 2   | Agent Script source (`.agent`) present under `aiAuthoringBundles/`                                                                                                                                                                                   |
| 3   | Agent listed in the root README index                                                                                                                                                                                                                |
| 4   | Only known SFDX type folders at the agent root                                                                                                                                                                                                       |
| 5   | No obvious secrets (`password`/`token`/`api_key`/`client_secret` patterns)                                                                                                                                                                           |
| 6   | **Naming:** agent folder == bundle folder == `<name>.agent` == `<name>.bundle-meta.xml`, and exactly one bundle folder                                                                                                                               |
| 7   | **Required blocks:** `system`, `config`, `variables`, `language`, and exactly one `start_agent`                                                                                                                                                      |
| 8   | **Canonical order:** `system → config → variables → language → start_agent`                                                                                                                                                                          |
| 9   | **Descriptions in Agent Script:** on the `config` block, every subagent/`start_agent`, every variable, and every _tool action_ (one with a `target:`). Pure transitions (`@utils.transition`/`@utils.escalate`) are exempt — they have no `target:`. |
| 10  | **Descriptions in metadata:** every custom field, flow, permission set, and custom object metadata file has a `<description>`                                                                                                                        |
| 11  | **Self-containment:** every `flow://` and `apex://` action target resolves to a file inside the agent folder                                                                                                                                         |
| 12  | **Folder naming style:** the agent folder name is PascalCase tokens joined by single underscores, no camelCase humps — e.g. `Customer_Service_Agent`, not `CustomerServiceAgent`                                                                     |

### Warnings (advisory, do not fail)

- A custom field (`__c`) referenced by the agent's flows/Apex that is **not**
  packaged in `objects/`. Either add it to the package or declare it under
  **External Dependencies** in the README — a reviewer confirms which. It is a
  warning (not a hard fail) because managed-package and standard-ish custom
  fields legitimately live outside the package.

> **Note on descriptions:** "wherever possible, a description is required."
> This is both a quality bar and an Agentforce runtime concern — the planner
> uses action, variable, and field descriptions to decide when to call things.

## 7. Branch Protection (maintainers)

`main` is protected. Configure it once in **Settings → Branches → Add rule**
(or via `gh api`) for `main`:

- ✅ Require a pull request before merging
- ✅ Require approvals: **1**
- ✅ Require review from **Code Owners** (uses [.github/CODEOWNERS](.github/CODEOWNERS))
- ✅ Require status checks to pass → **validate**, **format**, **code-analyzer**
  (all three Validate Library jobs)
- ✅ Require branches to be up to date before merging
- ✅ Do not allow bypassing the above settings

With this in place, no contribution can merge unless CI is green **and** a
library maintainer has approved it.
