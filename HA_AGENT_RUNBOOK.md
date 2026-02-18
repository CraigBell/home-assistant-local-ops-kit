# Home Assistant Agent Runbook

## Purpose
This workspace is used to:
- Mirror Home Assistant config from HA OS to `./ha-config`
- Inspect entities/automations via API
- Safely edit, validate, and deploy HA config
- Restart HA and verify outcomes

## Required Environment
Use `.env` locally (never commit secrets).  
Use `.env.example` as the shareable template with empty placeholders.

Required HA variables:
- `HA_URL`
- `HA_TOKEN`
- `HA_VERIFY_SSL`
- `HA_SSH_HOST`
- `HA_SSH_USER`
- `HA_SSH_PORT`
- `HA_SSH_PASSWORD`
- `HA_CONFIG_PATH`
- `HA_LOCAL_CONFIG_DIR`

## Core Commands
Load env:
```bash
set -a; source .env; set +a
```

API checks:
```bash
python3 tools/ha_api.py ping
python3 tools/ha_api.py entities <filter>
python3 tools/ha_api.py services
```

Config sync and deploy:
```bash
tools/ha_config_sync.sh pull
tools/ha_config_sync.sh push
tools/ha_config_sync.sh check
tools/ha_config_sync.sh restart
```

## Safe Change Workflow
1. `pull` latest HA config.
2. Edit local files in `ha-config/`.
3. `push` changes.
4. Run `check`.
5. Restart only when check passes.
6. Verify target entities/automations via API.

## Notes
- Avoid editing secrets into tracked files.
- Keep assistant/cloud exposure explicit (your system has `expose_new: false`).
- For HA OS actions (OS update/reboot), run `ha` commands over SSH as `root`.

## Publishing As Separate Git Project
If splitting HA work into a new repo:
1. Include this runbook and `.env.example`.
2. Ensure `.env` is ignored and not committed.
3. Remove tokens/passwords from any docs or scripts before push.
