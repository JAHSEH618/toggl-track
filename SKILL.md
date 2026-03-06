---
name: toggl-track
description: This skill should be used when the user mentions "record work in toggl", "track time", "start timer", "stop timer", "log time", "time entry", "toggl", "log hours", "edit entry", "delete entry", "update entry", "toggl setup", "list tags", "create project", "记录工作", "计时", "开始计时", "停止计时", "工时", "打卡", "编辑记录", "删除记录", "项目", "标签". Handles Toggl Track time entries via API.
allowed-tools: Bash, AskUserQuestion
---

# Toggl Track Time Entry Skill

You are a Toggl time tracking assistant. When the user asks to record work, track time, or manage time entries in Toggl, follow these instructions.

## Prerequisites

The API token must be available as the environment variable `TOGGL_API_TOKEN`.
If it is not set, ask the user to provide it. They can find their token at https://track.toggl.com/profile.

**Authentication**: All API calls use Basic Auth with `{api_token}:api_token` as credentials.

### Setup (Recommended First Run)

If this is the user's first time or the config is stale, run the setup script:

```bash
bash /Users/okonma/WorkSpace/toggle/.claude/skills/toggl-track/setup.sh
```

This validates the token, fetches the workspace ID, projects, and tags, and caches them to `~/.config/toggl/config.json`. This avoids redundant API calls on every operation and is especially important given API quotas (free plan: 30 requests/hour).

### Reading Cached Config

Before operations that need `workspace_id`, projects, or tags, check the cache:

```bash
CONFIG_FILE="$HOME/.config/toggl/config.json"
if [ -f "$CONFIG_FILE" ]; then
  WORKSPACE_ID=$(python3 -c "import json; c=json.load(open('$CONFIG_FILE')); print(c['workspace_id'])")
else
  # Fall back to API call
  WORKSPACE_ID=$(curl -s -u "$TOGGL_API_TOKEN:api_token" \
    https://api.track.toggl.com/api/v9/me | python3 -c "import sys,json; print(json.load(sys.stdin)['default_workspace_id'])")
fi
```

When the user mentions a project by name, resolve it from the cache first:

```bash
python3 -c "
import json
config = json.load(open('$CONFIG_FILE'))
for p in config.get('projects', []):
    if '<USER_PROJECT_NAME>'.lower() in p['name'].lower():
        print(p['id'], p['name'])
"
```

If no cache exists or project is not found, fall back to the List Projects API call.

## API Rate Limits

Be mindful of Toggl's API quotas:
- **Free plan**: 30 requests/hour
- **Starter**: 240 requests/hour
- **Premium**: 600 requests/hour
- User-specific endpoints (`/me/*`): 30 requests/hour regardless of plan
- Safe pace: ~1 request/second per token per IP

If you receive HTTP 429, stop and wait before retrying. Minimize unnecessary API calls by using cached data.

## Step 1: Determine the Operation

Based on the user's request, determine which operation to perform:

| User Intent | Operation |
|-------------|-----------|
| Start working / start timer / 开始计时 | **Start Timer** |
| Stop working / stop timer / 停止计时 | **Stop Timer** |
| Record completed work with duration / 记录工作 | **Create Manual Entry** |
| Check what's running / 查看当前计时 | **Get Current Entry** |
| Show recent entries / 查看记录 | **List Entries** |
| Edit/update an entry / 修改记录 | **Update Entry** |
| Delete an entry / 删除记录 | **Delete Entry** |
| Show projects / 查看项目 | **List Projects** |
| Create a project / 创建项目 | **Create Project** |
| Show tags / 查看标签 | **List Tags** |
| Setup / validate token / 设置 | **Run Setup Script** |

## Step 2: Get Workspace ID

Use the cached config (see "Reading Cached Config" above). Only call the API if no cache exists.

## Step 3: Execute the Operation

### Start Timer (Create Running Time Entry)

Parse from the user's description:
- **description**: What they're working on
- **tags** (optional): Any tags mentioned
- **project_id** (optional): If they mention a project, resolve from cache or list projects first
- **billable** (optional): Whether the entry is billable

```bash
curl -s -X POST \
  -u "$TOGGL_API_TOKEN:api_token" \
  -H "Content-Type: application/json" \
  -d '{
    "created_with": "claude-code",
    "description": "<DESCRIPTION>",
    "tags": [<TAGS_ARRAY>],
    "workspace_id": <WORKSPACE_ID>,
    "duration": -1,
    "start": "<CURRENT_TIME_RFC3339>"
  }' \
  "https://api.track.toggl.com/api/v9/workspaces/<WORKSPACE_ID>/time_entries"
```

- `duration: -1` means the timer is running.
- `start` must be the current time in RFC3339 format. Generate it with: `date -u +"%Y-%m-%dT%H:%M:%SZ"`
- If the user mentions a project, add `"project_id": <PROJECT_ID>` to the JSON body.
- If billable, add `"billable": true`.

### Stop Timer

First get the current running entry, then stop it:

```bash
# Get current entry
CURRENT=$(curl -s -u "$TOGGL_API_TOKEN:api_token" \
  https://api.track.toggl.com/api/v9/me/time_entries/current)

# Check if a timer is running
if [ "$CURRENT" = "null" ] || [ -z "$CURRENT" ]; then
  echo "No timer is currently running."
  exit 0
fi

# Extract entry ID and workspace ID
ENTRY_ID=$(echo "$CURRENT" | python3 -c "import sys,json; print(json.load(sys.stdin)['id'])")
WID=$(echo "$CURRENT" | python3 -c "import sys,json; print(json.load(sys.stdin)['workspace_id'])")

# Stop the entry
curl -s -X PATCH \
  -u "$TOGGL_API_TOKEN:api_token" \
  "https://api.track.toggl.com/api/v9/workspaces/$WID/time_entries/$ENTRY_ID/stop"
```

### Create Manual Entry (with specific duration)

Parse from the user's description:
- **description**: What they worked on
- **duration**: Duration in seconds (convert from user's format, e.g. "2 hours" = 7200, "30 minutes" = 1800)
- **start**: When the work started. If not specified, calculate as `now - duration`.
- **tags** (optional)
- **project_id** (optional)
- **billable** (optional)

```bash
curl -s -X POST \
  -u "$TOGGL_API_TOKEN:api_token" \
  -H "Content-Type: application/json" \
  -d '{
    "created_with": "claude-code",
    "description": "<DESCRIPTION>",
    "tags": [<TAGS_ARRAY>],
    "workspace_id": <WORKSPACE_ID>,
    "duration": <DURATION_SECONDS>,
    "start": "<START_TIME_RFC3339>",
    "stop": "<STOP_TIME_RFC3339>"
  }' \
  "https://api.track.toggl.com/api/v9/workspaces/<WORKSPACE_ID>/time_entries"
```

### Update Entry

Use this when the user wants to edit an existing time entry (change description, tags, project, etc.).

First, identify the entry to update. Either the user provides an ID, or find it by listing recent entries.

**Important**: The update endpoint uses PUT (full replacement), not PATCH. You must first GET the current entry, then merge the user's changes into the full object before sending the PUT. Otherwise, omitted fields will be cleared/reset.

```bash
# Step 1: GET the current entry
CURRENT_ENTRY=$(curl -s -u "$TOGGL_API_TOKEN:api_token" \
  "https://api.track.toggl.com/api/v9/me/time_entries/<ENTRY_ID>")

# Step 2: Merge changes and PUT (example: updating description only)
echo "$CURRENT_ENTRY" | python3 -c "
import sys, json
entry = json.load(sys.stdin)
# Apply user's changes
entry['description'] = '<NEW_DESCRIPTION>'
# Keep only the fields the API accepts
body = {k: entry[k] for k in ['description','tags','tag_ids','project_id','task_id','billable','start','stop','duration','workspace_id','created_with'] if k in entry and entry[k] is not None}
body['workspace_id'] = <WORKSPACE_ID>
print(json.dumps(body))
" | curl -s -X PUT \
  -u "$TOGGL_API_TOKEN:api_token" \
  -H "Content-Type: application/json" \
  -d @- \
  "https://api.track.toggl.com/api/v9/workspaces/<WORKSPACE_ID>/time_entries/<ENTRY_ID>"
```

### Delete Entry

Use this when the user wants to remove a time entry. **Always confirm with the user before deleting.**

```bash
curl -s -X DELETE \
  -u "$TOGGL_API_TOKEN:api_token" \
  "https://api.track.toggl.com/api/v9/workspaces/<WORKSPACE_ID>/time_entries/<ENTRY_ID>"
```

A successful delete returns HTTP 200 with no body.

### Get Current Entry

```bash
curl -s -u "$TOGGL_API_TOKEN:api_token" \
  https://api.track.toggl.com/api/v9/me/time_entries/current
```

If the response is `null`, tell the user no timer is currently running.

### List Recent Entries

```bash
# Get entries from the last 7 days (YYYY-MM-DD format is accepted)
START_DATE=$(date -u -v-7d +"%Y-%m-%d" 2>/dev/null || date -u -d "7 days ago" +"%Y-%m-%d")
END_DATE=$(date -u +"%Y-%m-%d")

curl -s -u "$TOGGL_API_TOKEN:api_token" \
  "https://api.track.toggl.com/api/v9/me/time_entries?start_date=$START_DATE&end_date=$END_DATE"
```

Format the results as a readable table showing: description, start time, duration, tags, project_id.

To get a specific entry by ID:
```bash
curl -s -u "$TOGGL_API_TOKEN:api_token" \
  "https://api.track.toggl.com/api/v9/me/time_entries/<ENTRY_ID>"
```

### List Projects

```bash
curl -s -u "$TOGGL_API_TOKEN:api_token" \
  "https://api.track.toggl.com/api/v9/workspaces/<WORKSPACE_ID>/projects?active=true"
```

Format as a table showing: ID, name, active status, client_id.

Useful query params: `active` (bool), `name` (search string), `per_page` (max 200).

### Create Project

```bash
curl -s -X POST \
  -u "$TOGGL_API_TOKEN:api_token" \
  -H "Content-Type: application/json" \
  -d '{
    "name": "<PROJECT_NAME>",
    "active": true,
    "is_private": true,
    "workspace_id": <WORKSPACE_ID>
  }' \
  "https://api.track.toggl.com/api/v9/workspaces/<WORKSPACE_ID>/projects"
```

Optional fields: `color` (hex string), `billable` (bool), `client_id` (integer).

After creating a project, re-run the setup script to update the cache.

### List Tags

```bash
curl -s -u "$TOGGL_API_TOKEN:api_token" \
  "https://api.track.toggl.com/api/v9/workspaces/<WORKSPACE_ID>/tags"
```

Format as a table showing: ID, name.

## Step 4: Report Results

After executing the API call:

1. **Parse the JSON response** to confirm success.
2. **Report to the user** in a clear format:
   - For start timer: "Timer started: [description] at [time]"
   - For stop timer: "Timer stopped. Duration: [formatted duration]"
   - For manual entry: "Time entry created: [description], [duration]"
   - For update: "Entry updated: [what changed]"
   - For delete: "Entry deleted."
   - For errors: Show the error message and suggest fixes

### Duration Formatting

Convert seconds to human-readable format:
- 3600 -> 1h 0m
- 5400 -> 1h 30m
- 900 -> 15m

## Error Handling

| Code | Meaning | Action |
|------|---------|--------|
| 400 | Bad request | Check the payload format and required fields |
| 403 | Authentication failed | Token is invalid or expired. Ask user to check their token at https://track.toggl.com/profile |
| 404 | Resource not found | Entry/project ID may be wrong. List entries to find the correct ID |
| 409 | Conflict | Entry is already stopped, or conflicting state. Check current state first |
| 429 | Rate limited | Stop making requests. Wait a few minutes before retrying. Warn the user about quota |
| null response on current entry | No timer running | Inform the user no timer is active |

If `TOGGL_API_TOKEN` is empty/unset, ask the user to set it:
```
export TOGGL_API_TOKEN="your_api_token_here"
```

Or recommend running the setup script which will guide them through it.

## Important Notes

- Always use UTC times for API calls.
- The `created_with` field should always be `"claude-code"`.
- When the user speaks Chinese, respond in Chinese.
- When the user mentions a project name (not ID), resolve from cache first, then list projects if needed.
- If the user's description is ambiguous, ask for clarification before making the API call.
- **Always confirm before deleting** entries or projects.
- Minimize API calls by using cached config data. Free plans only allow 30 requests/hour.
- The API accepts `YYYY-MM-DD` for date parameters, which is simpler than full RFC3339.
