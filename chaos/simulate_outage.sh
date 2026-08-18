#!/usr/bin/env bash
# simulate_outage.sh — Simulates a primary region outage for DR testing.
#
# What it does:
#   1. Scales the primary ECS service to 0 tasks
#   2. Disables the primary Route 53 health check
#   3. Waits for Route 53 failover to kick in (secondary becomes active)
#   4. Verifies the API is reachable via the secondary region
#
# Usage:
#   PRIMARY_REGION=us-east-1 SECONDARY_REGION=us-west-2 \
#   PROJECT=ecommerce API_DOMAIN=api.example.com \
#   ./chaos/simulate_outage.sh

set -euo pipefail

PRIMARY_REGION="${PRIMARY_REGION:-us-east-1}"
SECONDARY_REGION="${SECONDARY_REGION:-us-west-2}"
PROJECT="${PROJECT:-ecommerce}"
API_DOMAIN="${API_DOMAIN:-api.example.com}"
GLOBAL_CLUSTER_IDENTIFIER="${GLOBAL_CLUSTER_IDENTIFIER:-ecommerce-global}"

PRIMARY_CLUSTER="${PROJECT}-primary"
PRIMARY_SERVICE="${PROJECT}-primary-app"

log()  { echo "[$(date -u '+%Y-%m-%dT%H:%M:%SZ')] $*"; }
err()  { log "ERROR: $*" >&2; }
pass() { log "✅  $*"; }
fail() { log "❌  $*"; exit 1; }

# ─── Pre-flight ───────────────────────────────────────────────────────────────

log "=== DR Chaos Test: Simulating Primary Region Outage ==="
log "Primary : ${PRIMARY_REGION}"
log "Secondary: ${SECONDARY_REGION}"
log "Domain  : ${API_DOMAIN}"

# Capture baseline desired count for restore script
BASELINE_DESIRED=$(aws ecs describe-services \
  --cluster "${PRIMARY_CLUSTER}" \
  --services "${PRIMARY_SERVICE}" \
  --region "${PRIMARY_REGION}" \
  --query 'services[0].desiredCount' \
  --output text)

log "Baseline ECS desired count: ${BASELINE_DESIRED}"
echo "${BASELINE_DESIRED}" > /tmp/dr_baseline_desired_count

# ─── Step 1: Kill primary ECS service ────────────────────────────────────────

log "[Step 1] Scaling primary ECS service to 0..."
aws ecs update-service \
  --cluster "${PRIMARY_CLUSTER}" \
  --service "${PRIMARY_SERVICE}" \
  --desired-count 0 \
  --region "${PRIMARY_REGION}" > /dev/null

log "Waiting for tasks to drain..."
aws ecs wait services-stable \
  --cluster "${PRIMARY_CLUSTER}" \
  --services "${PRIMARY_SERVICE}" \
  --region "${PRIMARY_REGION}"

pass "Primary ECS service scaled to 0"

# ─── Step 2: Find & disable primary health check ─────────────────────────────

log "[Step 2] Disabling primary Route 53 health check..."
HEALTH_CHECK_ID=$(aws route53 list-health-checks \
  --query "HealthChecks[?contains(HealthCheckConfig.FullyQualifiedDomainName, '${PROJECT}-primary')].Id" \
  --output text | head -1)

if [[ -n "${HEALTH_CHECK_ID}" ]]; then
  aws route53 update-health-check \
    --health-check-id "${HEALTH_CHECK_ID}" \
    --health-threshold 10 \
    --inverted > /dev/null
  echo "${HEALTH_CHECK_ID}" > /tmp/dr_health_check_id
  pass "Health check ${HEALTH_CHECK_ID} inverted (will report unhealthy)"
else
  log "Warning: Could not find primary health check — Route 53 will detect via ALB health"
fi

# ─── Step 3: Wait for Route 53 failover ──────────────────────────────────────

log "[Step 3] Waiting for Route 53 failover (up to 3 minutes)..."
FAILOVER_START=$(date +%s)
MAX_WAIT=180
POLL_INTERVAL=15
FAILED=false

while true; do
  ELAPSED=$(( $(date +%s) - FAILOVER_START ))
  if [[ ${ELAPSED} -ge ${MAX_WAIT} ]]; then
    FAILED=true
    break
  fi

  HTTP_STATUS=$(curl -sf -o /dev/null -w "%{http_code}" \
    --max-time 10 \
    "https://${API_DOMAIN}/health" 2>/dev/null || echo "000")

  ACTIVE_REGION=$(curl -sf --max-time 10 \
    "https://${API_DOMAIN}/health" 2>/dev/null | \
    python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('region','unknown'))" 2>/dev/null || echo "unknown")

  log "  [${ELAPSED}s] HTTP ${HTTP_STATUS} — serving region: ${ACTIVE_REGION}"

  if [[ "${HTTP_STATUS}" == "200" && "${ACTIVE_REGION}" == "${SECONDARY_REGION}" ]]; then
    break
  fi

  sleep "${POLL_INTERVAL}"
done

FAILOVER_DURATION=$(( $(date +%s) - FAILOVER_START ))

if [[ "${FAILED}" == "true" ]]; then
  fail "Failover did not complete within ${MAX_WAIT}s — check Route 53 health checks and ALB configuration"
fi

pass "Failover completed in ${FAILOVER_DURATION} seconds"

# ─── Step 4: Verify secondary health ─────────────────────────────────────────

log "[Step 4] Running post-failover verification..."
bash "$(dirname "$0")/verify_failover.sh"

# ─── Summary ─────────────────────────────────────────────────────────────────

log ""
log "=== CHAOS TEST RESULTS ==="
log "  Failover RTO: ${FAILOVER_DURATION}s"
log "  Active region: ${SECONDARY_REGION}"
log ""
log "To restore primary region, run: ./chaos/restore-primary.sh"
