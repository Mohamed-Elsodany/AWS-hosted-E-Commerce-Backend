#!/usr/bin/env bash
# failover-to-secondary.sh — Manual failover entrypoint (used by DR workflow).
# Wraps simulate_outage.sh for production use (no traffic interruption test).

set -euo pipefail
exec "$(dirname "$0")/simulate_outage.sh" "$@"
