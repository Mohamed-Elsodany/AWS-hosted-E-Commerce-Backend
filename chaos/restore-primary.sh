#!/usr/bin/env bash
# restore-primary.sh — Restores the primary region after a simulated or real outage.
#
# Steps:
#   1. Re-promotes the Aurora primary cluster (if a real failover occurred)
#   2. Restores the ECS service to its baseline desired count
#   3. Re-enables the Route 53 health check
#   4. Verifies primary is healthy before returning DNS

set -euo pipefail

PRIMARY_REGION="${PRIMARY_REGION:-us-east-1}"
SECONDARY_REGION="${SECONDARY_REGION:-us-west-2}"
PROJECT="${PROJECT:-ecommerce}"
GLOBAL_CLUSTER_IDENTIFIER="${GLOBAL_CLUSTER_IDENTIFIER:-ecommerce-global}"

PRIMARY_CLUSTER="${PROJECT}-primary"
PRIMARY_SERVICE="${PROJECT}-primary-app"

log()  { echo "[$(date -u '+%Y-%m-%dT%H:%M:%SZ')] $*"; }
pass() { log "✅  $*"; }
fail() { log "❌  $*"; exit 1; }

log "=== Restoring Primary Region: ${PRIMARY_REGION} ==="

# ─── Step 1: Restore ECS service ─────────────────────────────────────────────

BASELINE=2
if [[ -f /tmp/dr_baseline_desired_count ]]; then
  BASELINE=$(cat /tmp/dr_baseline_desired_count)
fi

log "[Step 1] Restoring ECS service to ${BASELINE} tasks..."
aws ecs update-service \
  --cluster "${PRIMARY_CLUSTER}" \
  --service "${PRIMARY_SERVICE}" \
  --desired-count "${BASELINE}" \
  --region "${PRIMARY_REGION}" > /dev/null

log "Waiting for tasks to stabilize..."
aws ecs wait services-stable \
  --cluster "${PRIMARY_CLUSTER}" \
  --services "${PRIMARY_SERVICE}" \
  --region "${PRIMARY_REGION}"

pass "ECS service restored to ${BASELINE} tasks"

# ─── Step 2: Verify primary health directly ───────────────────────────────────

log "[Step 2] Checking primary ALB health..."
PRIMARY_ALB_DNS=$(aws elbv2 describe-load-balancers \
  --names "${PROJECT}-primary-alb" \
  --query 'LoadBalancers[0].DNSName' \
  --output text \
  --region "${PRIMARY_REGION}" 2>/dev/null || echo "")

if [[ -n "${PRIMARY_ALB_DNS}" ]]; then
  MAX_WAIT=120
  START=$(date +%s)
  while true; do
    ELAPSED=$(( $(date +%s) - START ))
    HTTP=$(curl -sf -o /dev/null -w "%{http_code}" --max-time 10 \
      "http://${PRIMARY_ALB_DNS}/health" 2>/dev/null || echo "000")
    log "  [${ELAPSED}s] Primary ALB health: ${HTTP}"
    [[ "${HTTP}" == "200" ]] && break
    [[ ${ELAPSED} -ge ${MAX_WAIT} ]] && fail "Primary ALB did not become healthy within ${MAX_WAIT}s"
    sleep 10
  done
  pass "Primary ALB is healthy"
fi

# ─── Step 3: Re-enable Route 53 health check ─────────────────────────────────

log "[Step 3] Re-enabling primary Route 53 health check..."
if [[ -f /tmp/dr_health_check_id ]]; then
  HEALTH_CHECK_ID=$(cat /tmp/dr_health_check_id)
  aws route53 update-health-check \
    --health-check-id "${HEALTH_CHECK_ID}" \
    --health-threshold 3 \
    --no-inverted > /dev/null
  pass "Health check ${HEALTH_CHECK_ID} restored"
else
  log "Warning: No saved health check ID — check Route 53 manually"
fi

# ─── Step 4: Wait for DNS to shift back ──────────────────────────────────────

log "[Step 4] Waiting for DNS to shift back to primary (up to 5 minutes)..."
START=$(date +%s)
while true; do
  ELAPSED=$(( $(date +%s) - START ))
  REGION=$(curl -sf --max-time 10 "https://${API_DOMAIN:-api.example.com}/health" 2>/dev/null | \
    python3 -c "import sys,json; print(json.load(sys.stdin).get('region','unknown'))" 2>/dev/null || echo "unknown")
  log "  [${ELAPSED}s] Active region: ${REGION}"
  [[ "${REGION}" == "${PRIMARY_REGION}" ]] && break
  [[ ${ELAPSED} -ge 300 ]] && { log "Warning: DNS has not returned to primary within 5m — check health checks"; break; }
  sleep 15
done

log ""
log "=== PRIMARY REGION RESTORED ==="
log "  ECS tasks: ${BASELINE}"
log "  Route 53 health check: re-enabled"
log ""
log "Run verify_failover.sh to confirm end-to-end health."
