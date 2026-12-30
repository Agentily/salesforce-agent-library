# Agent Spec: Admin_Assistant

## Purpose & Scope

A read-only assistant for administrators. It explains one user's access, finds
custom fields that look unused on one object, and lists active users with
powerful permissions.

- **Type:** `AgentforceEmployeeAgent`. No agent user or messaging variables.
- **Writes:** none, so there is no confirmation step.

## Behavioral Intent

- **Only fetched data.** The script runs each action; the model chooses only the
  user, object or field.
- **Every permission has a source.** Answers name the profile, permission set or
  group that gives it.
- **Refuse in Apex, not only in the prompt.** Each action checks the signed-in
  user's admin permissions.
- **No verdicts.** Unused fields are hints. Powerful permissions are items to
  review, not accusations.
- **No changes.** Requests to change anything go to `change_request`, which
  declines and offers what the agent can do.

## Subagent Map

```mermaid
%%{init: {'theme':'neutral'}}%%
graph TD
    R[start_agent<br/>agent_router]
    R -->|"what can this user do, and why"| A[explain_access]
    R -->|"which fields look unused"| F[unused_fields]
    R -->|"who has powerful permissions"| K[risky_access]
    R -->|"grant, edit, delete, deactivate"| C[change_request]
    R -->|out of scope| O[off_topic]
    R -->|unclear| Q[ambiguous_question]
    A --> A1["apex AA_UserAccess"]
    F --> F1["apex AA_UnusedFields"]
    K --> K1["apex AA_RiskyAccess"]
```

## Variables

All are mutable strings, internal, and cleared after each reply.

| Variable                                 | Set by            | Purpose                         |
| ---------------------------------------- | ----------------- | ------------------------------- |
| `user_text`, `object_name`, `field_name` | the model         | What the question is about      |
| `access_summary`                         | `AA_UserAccess`   | Access and its sources          |
| `field_summary`                          | `AA_UnusedFields` | Fields with few or no values    |
| `risk_summary`                           | `AA_RiskyAccess`  | Users with powerful permissions |
| `fetch_error`                            | every action      | Why a fetch failed              |

## Actions

| Action               | Target                   | Inputs                                | Outputs                                      |
| -------------------- | ------------------------ | ------------------------------------- | -------------------------------------------- |
| `explain_access`     | `apex://AA_UserAccess`   | `userText`, `objectName`, `fieldName` | `accessSummary`, `isSuccess`, `errorMessage` |
| `find_unused_fields` | `apex://AA_UnusedFields` | `objectName`                          | `fieldSummary`, `isSuccess`, `errorMessage`  |
| `find_risky_access`  | `apex://AA_RiskyAccess`  | `userStatus` (ignored: active only)   | `riskSummary`, `isSuccess`, `errorMessage`   |

## Rules in Apex

- `UserPermissionAccess` decides whether the signed-in user may run the action.
- If several users match a name, the action returns the usernames instead of
  choosing one.
- Permission set groups are read through their combined permission set, so muted
  permissions are left out.
- Expired assignments are ignored. Session-based ones are marked as such.
- A checkbox counts as used only when it is ticked.
