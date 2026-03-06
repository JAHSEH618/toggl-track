# Toggl Track API Research Notes

Researched 2026-03-06 from https://engineering.toggl.com/docs/

---

## 1. Complete Endpoint Inventory

### Time Entries (Core)
| Method | Endpoint | Status in Skill |
|--------|----------|-----------------|
| GET `/me/time_entries` | List entries (with date filters) | Supported |
| GET `/me/time_entries/current` | Get running entry | Supported |
| GET `/me/time_entries/{id}` | Get entry by ID | **MISSING** |
| POST `/workspaces/{wid}/time_entries` | Create entry | Supported |
| PUT `/workspaces/{wid}/time_entries/{id}` | Update entry | **MISSING from SKILL.md** (in api-ref only) |
| DELETE `/workspaces/{wid}/time_entries/{id}` | Delete entry | **MISSING from SKILL.md** (in api-ref only) |
| PATCH `/workspaces/{wid}/time_entries/{id}/stop` | Stop running entry | Supported |
| PATCH `/workspaces/{wid}/time_entries/{ids}` | Bulk edit (JSON Patch, max 100) | **MISSING** |

### Projects
| Method | Endpoint | Status in Skill |
|--------|----------|-----------------|
| GET `/workspaces/{wid}/projects` | List projects | Supported |
| GET `/workspaces/{wid}/projects/{pid}` | Get single project | **MISSING** |
| POST `/workspaces/{wid}/projects` | Create project | **MISSING** |
| PUT `/workspaces/{wid}/projects/{pid}` | Update project | **MISSING** |
| DELETE `/workspaces/{wid}/projects/{pid}` | Delete project | **MISSING** |
| PATCH `/workspaces/{wid}/projects/{pids}` | Bulk update projects | **MISSING** |

### Tags
| Method | Endpoint | Status in Skill |
|--------|----------|-----------------|
| GET `/workspaces/{wid}/tags` | List tags | **MISSING from SKILL.md** (in api-ref only) |
| POST `/workspaces/{wid}/tags` | Create tag | **MISSING** |
| PUT `/workspaces/{wid}/tags/{tid}` | Update tag | **MISSING** |
| DELETE `/workspaces/{wid}/tags/{tid}` | Delete tag | **MISSING** |

### Tasks (sub-items within projects, paid feature)
| Method | Endpoint | Status in Skill |
|--------|----------|-----------------|
| GET `/workspaces/{wid}/projects/{pid}/tasks` | List project tasks | **MISSING** |
| POST `/workspaces/{wid}/projects/{pid}/tasks` | Create task | **MISSING** |
| GET `/workspaces/{wid}/tasks` | List all workspace tasks | **MISSING** |

### Clients
| Method | Endpoint | Status in Skill |
|--------|----------|-----------------|
| GET `/workspaces/{wid}/clients` | List clients | **MISSING** |
| POST `/workspaces/{wid}/clients` | Create client | **MISSING** |

### User / Me
| Method | Endpoint | Status in Skill |
|--------|----------|-----------------|
| GET `/me` | Get user info (default_workspace_id) | Supported (for workspace_id) |
| GET `/me?with_related_data=true` | Get user + related data | **MISSING** (useful for setup) |
| GET `/me/workspaces` | List workspaces | **MISSING** |
| GET `/me/projects` | List user's projects | **MISSING** |
| GET `/me/tags` | List user's tags | **MISSING** |

### Reports (v3 - separate base URL)
Base: `https://api.track.toggl.com/reports/api/v3`
| Method | Endpoint | Status in Skill |
|--------|----------|-----------------|
| POST `/workspace/{wid}/summary/time_entries` | Summary report | **MISSING** |
| POST `/workspace/{wid}/summary/time_entries.pdf` | Export PDF | **MISSING** |
| POST `/workspace/{wid}/summary/time_entries.{ext}` | Export CSV/XLSX | **MISSING** |

---

## 2. Issues with Current Skill

### 2a. Missing High-Value Operations
The skill only supports 6 operations. These should be added:
- **Edit/update a time entry** (PUT) -- users often need to fix descriptions, tags, projects
- **Delete a time entry** (DELETE) -- users sometimes create entries by mistake
- **List tags** (GET) -- useful when user wants to see available tags
- **Create a project** (POST) -- users may want to set up new projects
- **List clients** (GET) -- context when listing projects

### 2b. API Reference Gaps
- `api-reference.md` documents PUT and DELETE for time entries, but SKILL.md has no instructions for them
- Tags endpoint GET is in api-reference but not wired into skill operations
- The `since`, `before`, `meta`, `include_sharing` query params for listing entries are not documented
- Bulk edit (PATCH with comma-separated IDs) is not documented at all
- GET by ID for time entries is not documented

### 2c. Incorrect or Suboptimal Patterns
1. **Date format for listing entries**: The skill uses `+00:00` suffix but official docs show ISO 8601 with `Z` suffix is also valid. More importantly, the API also accepts plain `YYYY-MM-DD` format for `start_date`/`end_date` which would simplify the commands.
2. **No `before`/`since` params documented**: The API supports `before` (YYYY-MM-DD) and `since` (UNIX timestamp, returns only modified entries) which are useful for incremental sync.
3. **Missing `meta` and `include_sharing` params** for time entry queries.

### 2d. Missing Error Codes
- **404**: Resource not found (documented in official docs, not in skill)
- **429**: Rate limited (in api-reference but not in SKILL.md error handling)
- **409**: Conflict (returned when trying to stop an already-stopped entry)
- **402**: Payment required (workspace needs upgrade)
- **410**: Gone (endpoint discontinued)

---

## 3. Rate Limiting & API Quota (IMPORTANT - Not Documented in Skill)

### API Quota (per user per organization, sliding window)
| Plan | Requests/Hour |
|------|---------------|
| Free | 30 |
| Starter | 240 |
| Premium | 600 |

User-specific requests (`/me/*`): 30 requests/hour regardless of plan.

### Rate Limiting
- Leaky bucket algorithm
- Safe window: ~1 request/second per API token per IP
- HTTP 429 when exceeded -- wait minutes before retrying
- HTTP 5xx -- add random delay and retry

### Eventual Consistency
- Changes may take a few seconds to propagate
- Recommended: 2-5 second delay, up to 3 retries for newly created entities

**The skill should document these limits and the setup script should be mindful of them.**

---

## 4. Setup/Config Script Assessment

### Recommendation: YES, a setup script would be very valuable

A setup script should:
1. **Validate the API token** -- call `GET /me` to verify credentials work
2. **Fetch and cache `default_workspace_id`** -- avoid repeated API calls every operation
3. **List and cache projects** -- so the skill can resolve project names to IDs without extra calls
4. **List and cache tags** -- same rationale
5. **Show account info** -- display username, email, plan type for confirmation

### Proposed config file location
`~/.config/toggl/config.json` or a simpler approach: cache in a well-known location the skill can read.

### What the script should output/cache
```json
{
  "workspace_id": 12345678,
  "user_id": 9876543,
  "email": "user@example.com",
  "fullname": "User Name",
  "projects": [
    {"id": 123, "name": "Project A", "active": true, "client_id": null},
    {"id": 456, "name": "Project B", "active": true, "client_id": 789}
  ],
  "tags": [
    {"id": 1, "name": "billable"},
    {"id": 2, "name": "meeting"}
  ],
  "cached_at": "2026-03-06T12:00:00Z"
}
```

### Benefits
- Eliminates the "Step 2: Get Workspace ID" call on every operation (saves 1 API call each time)
- Enables project name resolution without listing projects every time
- Validates setup works before user tries a real operation
- Especially important given the strict API quota (30 req/hr on free plan!)

---

## 5. Recommended Skill Improvements (Priority Order)

### P0 - Must Have
1. **Add Update Time Entry operation** to SKILL.md (PUT endpoint)
2. **Add Delete Time Entry operation** to SKILL.md (DELETE endpoint)
3. **Add setup/config script** to validate token and cache workspace_id + projects + tags
4. **Document rate limits** in SKILL.md so the assistant avoids hitting them
5. **Use cached workspace_id** from config instead of fetching every time
6. **Add 429 and 409 error codes** to error handling section

### P1 - Should Have
7. **Add List Tags operation** to SKILL.md
8. **Add project name matching from cache** instead of API call
9. **Improve date parameter handling** -- mention YYYY-MM-DD shorthand is accepted
10. **Add `since` parameter** for efficient entry listing (incremental sync)

### P2 - Nice to Have
11. **Add Create Project operation** to SKILL.md
12. **Add List Clients operation** to SKILL.md
13. **Add summary reports** (POST to reports/api/v3)
14. **Add bulk edit** documentation (PATCH with comma-separated IDs)
15. **Add Get Entry by ID** (GET /me/time_entries/{id})

---

## 6. Additional Notes

### Time Entry Create Body - Full Field Reference
Fields the skill doesn't mention but are available:
- `billable` (boolean) -- whether entry is billable
- `task_id` (integer) -- task within a project
- `tag_ids` (integer[]) -- alternative to `tags` string array
- `shared_with_user_ids` (integer[]) -- sharing

### Project List Query Params (useful for filtering)
- `active` (boolean) -- filter active/archived
- `name` / `search` (string) -- search by name
- `client_ids` (integer[]) -- filter by client
- `per_page` (integer, max 200) -- pagination
- `sort_field` / `sort_order` -- sorting

### The `with_related_data=true` Pattern
`GET /me?with_related_data=true` returns user data along with workspaces, projects, tags, tasks, and clients in a single call. This is ideal for the setup script to minimize API calls.
