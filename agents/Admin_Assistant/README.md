# Admin_Assistant

Internal Agentforce **Employee** agent for Salesforce administrators. It
explains what a user can do and where the access comes from, finds custom fields
that look unused, and lists active users with powerful permissions. It is
**read-only**.

## Purpose

Answer common admin questions without clicking through Setup: _"Why can this
person edit Cases?"_, _"Which custom fields on Account are empty?"_ and _"Who can
modify all data?"_

## Components

| Folder                | Component                                                        | Purpose                                                                                                                             |
| --------------------- | ---------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| `aiAuthoringBundles/` | `Admin_Assistant`                                                | Agent Script source: router, `explain_access`, `unused_fields`, `risky_access`, `change_request` (declines changes) and guardrails. |
| `classes/`            | `AA_UserAccess`                                                  | Explains a user's profile, permission sets, and object or field access, with the source of each.                                    |
| `classes/`            | `AA_UnusedFields`                                                | Counts values in an object's custom fields across its newest 2,000 records.                                                         |
| `classes/`            | `AA_RiskyAccess`                                                 | Lists active users with powerful permissions, their sources and last login.                                                         |
| `classes/`            | `AA_Security`                                                    | Shared code: checks who may use the actions, and the list of powerful permissions.                                                  |
| `classes/`            | `AA_UserAccessTest`, `AA_UnusedFieldsTest`, `AA_RiskyAccessTest` | Apex tests.                                                                                                                         |
| `permissionsets/`     | `Admin_Assistant_Access`                                         | Access to the three action classes, and nothing else.                                                                               |

## Who can use it

The answers reveal security details, so every action checks the signed-in user's
own permissions and refuses if any is missing:

| Action             | The user must already have                          |
| ------------------ | --------------------------------------------------- |
| Explain access     | View Setup and Configuration, Manage Users          |
| Find risky access  | View Setup and Configuration, Manage Users          |
| Find unused fields | View Setup and Configuration, Customize Application |

`Admin_Assistant_Access` does not grant these.

## Limits

- **Unused fields are a hint, not proof.** The agent counts values in the newest
  2,000 records you can see. It cannot see whether a flow, report, class or
  integration uses the field. Check **Where is this used?** in Setup before
  removing one. Formula, auto-number, long text, encrypted and location fields
  are not checked, nor are fields hidden from you.
- **Record access is not explained.** The agent covers object and field
  permissions, not sharing rules, role hierarchy or restriction rules.
- **Risky access covers 11 permissions**, listed in every answer. Edit `POWERS`
  in `AA_Security` to change them. It reads up to 2,000 assignments and shows the
  15 users with the most.
- One user or object per question.

## External Dependencies

- **Agentforce** enabled in the org. No prompt templates, custom objects or custom
  fields.
- This is an **employee agent**. It runs as the signed-in user, so it needs no
  agent user or messaging channel.

## Deploy

```bash
sf project deploy start -d agents/Admin_Assistant --target-org <your-org-alias>
```

Deploy to a sandbox or developer org first.

## Post-Deploy Configuration

1. **Permission set**: assign `Admin_Assistant_Access` to the administrators who
   will use the agent.
2. **Publish and activate**: `sf agent publish authoring-bundle --api-name Admin_Assistant`,
   then `sf agent activate --api-name Admin_Assistant`.
3. **Agent access**: give only those administrators access to the agent in Setup.

## Testing

Follow [`TEST-SCRIPT.md`](./TEST-SCRIPT.md), and run the Apex tests:

```bash
sf apex run test --tests AA_UserAccessTest --tests AA_UnusedFieldsTest --tests AA_RiskyAccessTest --wait 10 --result-format human
```

Run the tests as an administrator. One test creates users with the
`Chatter Free User` profile, so that profile must exist.

## Owner

Salesforce Agent Library maintainers.
