# Agent Contribution

## What

<!-- Which agent are you adding/changing, and what does it do? -->

## Why

<!-- Who would use this, and for what? -->

## Contribution Checklist

<!-- All boxes must be ticked. See CONTRIBUTING.md for details. -->

- [ ] Agent folder is `agents/<Agent_API_Name>/` and matches the required structure
- [ ] `aiAuthoringBundles` contains the `.agent` source (not just compiled planner metadata)
- [ ] All flows, fields, Apex, and permission sets the agent references are inside the agent folder
- [ ] External dependencies are declared in the agent README (or "None")
- [ ] Agent README follows the template (Purpose, Components, External Dependencies, Deploy, Post-Deploy Configuration, Testing, Owner)
- [ ] Root `README.md` agent index has a row for this agent
- [ ] No credentials, tokens, personal data, or customer data in any file
- [ ] Org-specific values are documented as post-deploy configuration, not hard-coded where avoidable
- [ ] `./scripts/validate-library.sh` passes locally
- [ ] `sf project convert source` completes without errors
- [ ] Agent was deployed and tested in at least one sandbox/dev org

## Test Evidence

<!-- Org type used (sandbox/scratch/dev), what you tested, and the outcome. -->
