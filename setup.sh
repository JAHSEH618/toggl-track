#!/usr/bin/env bash
# Toggl Track Setup Script
# Validates API token, fetches workspace data, and caches config for the skill.

set -euo pipefail

trap 'rm -f /tmp/toggl_config_tmp.json' EXIT

CONFIG_DIR="$HOME/.config/toggl"
CONFIG_FILE="$CONFIG_DIR/config.json"
API_BASE="https://api.track.toggl.com/api/v9"

# Check for API token
if [ -z "${TOGGL_API_TOKEN:-}" ]; then
  echo "ERROR: TOGGL_API_TOKEN is not set."
  echo "Get your token at: https://track.toggl.com/profile"
  echo "Then run: export TOGGL_API_TOKEN=\"your_token_here\""
  exit 1
fi

echo "Validating API token..."

# Fetch user data with related data (single call for everything)
RESPONSE=$(curl -s -w "\n%{http_code}" -u "$TOGGL_API_TOKEN:api_token" \
  "$API_BASE/me?with_related_data=true")

HTTP_CODE=$(echo "$RESPONSE" | tail -n1)
BODY=$(echo "$RESPONSE" | sed '$d')

if [ "$HTTP_CODE" = "403" ]; then
  echo "ERROR: Invalid API token (HTTP 403)."
  echo "Check your token at: https://track.toggl.com/profile"
  exit 1
elif [ "$HTTP_CODE" = "429" ]; then
  echo "ERROR: Rate limited (HTTP 429). Wait a few minutes and try again."
  exit 1
elif [ "$HTTP_CODE" != "200" ]; then
  echo "ERROR: Unexpected response (HTTP $HTTP_CODE)."
  echo "$BODY"
  exit 1
fi

echo "Token valid. Fetching workspace data..."

# Parse and build config
echo "$BODY" | python3 -c "
import json, sys
from datetime import datetime, timezone

data = json.load(sys.stdin)

workspace_id = data.get('default_workspace_id')
user_id = data.get('id')
email = data.get('email', '')
fullname = data.get('fullname', '')

# Extract projects
projects = []
for p in data.get('projects', []):
    projects.append({
        'id': p['id'],
        'name': p['name'],
        'active': p.get('active', True),
        'client_id': p.get('client_id'),
        'billable': p.get('billable', False),
        'color': p.get('color', '')
    })

# Extract tags
tags = []
for t in data.get('tags', []):
    tags.append({
        'id': t['id'],
        'name': t['name']
    })

# Extract clients
clients = []
for c in data.get('clients', []):
    clients.append({
        'id': c['id'],
        'name': c['name']
    })

config = {
    'workspace_id': workspace_id,
    'user_id': user_id,
    'email': email,
    'fullname': fullname,
    'projects': projects,
    'tags': tags,
    'clients': clients,
    'cached_at': datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')
}

print(json.dumps(config, indent=2))
" > /tmp/toggl_config_tmp.json

# Create config directory and write file
mkdir -p "$CONFIG_DIR"
mv /tmp/toggl_config_tmp.json "$CONFIG_FILE"

# Display summary
python3 -c "
import json

config = json.load(open('$CONFIG_FILE'))
print()
print('=== Toggl Track Setup Complete ===')
print(f\"User:      {config['fullname']} ({config['email']})\")
print(f\"Workspace: {config['workspace_id']}\")
print(f\"Projects:  {len(config['projects'])}\")
print(f\"Tags:      {len(config['tags'])}\")
print(f\"Clients:   {len(config['clients'])}\")
print(f\"Config:    $CONFIG_FILE\")
print()
if config['projects']:
    print('Projects:')
    for p in config['projects']:
        status = 'active' if p['active'] else 'archived'
        print(f\"  [{p['id']}] {p['name']} ({status})\")
    print()
if config['tags']:
    print('Tags:')
    for t in config['tags']:
        print(f\"  [{t['id']}] {t['name']}\")
    print()
print('Setup complete. The skill will use cached data to minimize API calls.')
"
