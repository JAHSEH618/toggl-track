# Toggl Track API v9 Reference

## Base URL

```
https://api.track.toggl.com/api/v9
```

## Authentication

Basic Auth with API token:
- Username: `{api_token}`
- Password: `api_token` (literal string)
- Token location: https://track.toggl.com/profile

```bash
curl -u "{api_token}:api_token" https://api.track.toggl.com/api/v9/me
```

## Rate Limits & API Quota

### Quota (per user, sliding window)
| Plan | Requests/Hour |
|------|---------------|
| Free | 30 |
| Starter | 240 |
| Premium | 600 |

User-specific endpoints (`/me/*`): 30 requests/hour regardless of plan.

### Rate Limiting
- Leaky bucket algorithm, ~1 request/second safe pace per token per IP
- HTTP 429 when exceeded -- wait minutes before retrying
- HTTP 5xx -- add random delay and retry
- Eventual consistency: changes may take a few seconds to propagate

## Endpoints

### User Info

**GET /me**
Returns current user details including `default_workspace_id`.

**GET /me?with_related_data=true**
Returns user data along with workspaces, projects, tags, tasks, and clients in a single call. Ideal for setup/caching.

**GET /me/workspaces**
List all workspaces the user belongs to.

**GET /me/projects**
List all projects accessible to the user.

**GET /me/tags**
List all tags accessible to the user.

### Time Entries

**POST /workspaces/{workspace_id}/time_entries**
Create a new time entry.

Request body:
| Field | Type | Required | Description |
|-------|------|----------|-------------|
| workspace_id | integer | yes | Must match URL param |
| description | string | yes | What you're working on |
| created_with | string | yes | Client identifier, use "claude-code" |
| start | string | yes | RFC3339 timestamp (UTC) |
| duration | integer | yes | Seconds. Use -1 for running timer |
| stop | string | no | RFC3339 timestamp. Null for running entries |
| tags | string[] | no | Array of tag names |
| tag_ids | integer[] | no | Array of tag IDs |
| billable | boolean | no | Whether the entry is billable |
| project_id | integer | no | Project ID |
| task_id | integer | no | Task ID (requires project_id) |
| shared_with_user_ids | integer[] | no | User IDs to share with |

**GET /me/time_entries/current**
Get the currently running time entry. Returns `null` if none.

**GET /me/time_entries/{time_entry_id}**
Get a specific time entry by ID.

**GET /me/time_entries?start_date={date}&end_date={date}**
List time entries in date range. Max 1000 entries per request.
Dates accept RFC3339 format or simple `YYYY-MM-DD`.

Additional query params:
| Param | Type | Description |
|-------|------|-------------|
| since | integer | Unix timestamp, returns entries modified since (for incremental sync) |
| before | string | YYYY-MM-DD, returns entries before this date |
| meta | boolean | Include metadata |
| include_sharing | boolean | Include sharing info |

**PUT /workspaces/{workspace_id}/time_entries/{time_entry_id}**
Update an existing time entry. **PUT is a full replacement** -- include all fields to preserve current values. GET the entry first, merge changes, then PUT the complete object.

**DELETE /workspaces/{workspace_id}/time_entries/{time_entry_id}**
Delete a time entry. Returns HTTP 200 with no body on success.

**PATCH /workspaces/{workspace_id}/time_entries/{time_entry_id}/stop**
Stop a running time entry.

**PATCH /workspaces/{workspace_id}/time_entries/{time_entry_ids}**
Bulk edit time entries. `time_entry_ids` is a comma-separated list (max 100).
Uses JSON Patch format in the request body.

### Projects

**GET /workspaces/{workspace_id}/projects**
List all projects in workspace.

Query params:
| Param | Type | Description |
|-------|------|-------------|
| active | boolean | Filter active/archived |
| name | string | Search by name |
| client_ids | integer[] | Filter by client IDs |
| per_page | integer | Pagination (max 200) |
| sort_field | string | Field to sort by |
| sort_order | string | `asc` or `desc` |
| since | integer | Unix timestamp |

Response fields: `id`, `name`, `workspace_id`, `active`, `client_id`, `color`, `billable`

**GET /workspaces/{workspace_id}/projects/{project_id}**
Get a single project by ID.

**POST /workspaces/{workspace_id}/projects**
Create a new project.

Request body:
| Field | Type | Required | Description |
|-------|------|----------|-------------|
| name | string | yes | Project name |
| active | boolean | no | Default true |
| is_private | boolean | no | Default true |
| color | string | no | Hex color |
| billable | boolean | no | Whether project is billable |
| client_id | integer | no | Associated client |

**PUT /workspaces/{workspace_id}/projects/{project_id}**
Update an existing project. Same fields as POST.

**DELETE /workspaces/{workspace_id}/projects/{project_id}**
Delete a project.

### Tags

**GET /workspaces/{workspace_id}/tags**
List all tags in workspace.

**POST /workspaces/{workspace_id}/tags**
Create a new tag. Body: `{"name": "tag_name", "workspace_id": <wid>}`

**PUT /workspaces/{workspace_id}/tags/{tag_id}**
Update a tag.

**DELETE /workspaces/{workspace_id}/tags/{tag_id}**
Delete a tag.

### Clients

**GET /workspaces/{workspace_id}/clients**
List all clients in workspace.

**POST /workspaces/{workspace_id}/clients**
Create a new client. Body: `{"name": "client_name", "wid": <workspace_id>}`

### Tasks (paid feature)

**GET /workspaces/{workspace_id}/projects/{project_id}/tasks**
List tasks within a project.

**POST /workspaces/{workspace_id}/projects/{project_id}/tasks**
Create a task within a project.

**GET /workspaces/{workspace_id}/tasks**
List all workspace tasks.

### Reports API v3

Base URL: `https://api.track.toggl.com/reports/api/v3`
Same authentication as v9.

**POST /workspace/{workspace_id}/summary/time_entries**
Get a summary report of time entries.

**POST /workspace/{workspace_id}/summary/time_entries.pdf**
Export summary report as PDF.

**POST /workspace/{workspace_id}/summary/time_entries.csv**
Export summary report as CSV.

## RFC3339 Time Format

```
2024-01-15T09:30:00Z        # UTC
2024-01-15T17:30:00+08:00   # With timezone offset
2024-01-15                   # Simple date (accepted for date params)
```

Generate in bash:
```bash
date -u +"%Y-%m-%dT%H:%M:%SZ"    # Full RFC3339
date -u +"%Y-%m-%d"               # Simple date
```

## Response Codes

| Code | Meaning |
|------|---------|
| 200 | Success |
| 400 | Bad request (check payload) |
| 402 | Payment required (workspace needs upgrade) |
| 403 | Authentication failed |
| 404 | Resource not found |
| 409 | Conflict (e.g. stopping an already-stopped entry) |
| 429 | Rate limited (wait before retrying) |
| 5xx | Server error (retry with random delay) |
