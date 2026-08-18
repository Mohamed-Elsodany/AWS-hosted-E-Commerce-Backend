#!/usr/bin/env bash
# verify_failover.sh — Validates that the secondary region is serving traffic
# after a simulated or real regional outage.

set -euo pipefail

PRIMARY_REGION="${PRIMARY_REGION:-us-east-1}"
SECONDARY_REGION="${SECONDARY_REGION:-us-west-2}"
PROJECT="${PROJECT:-ecommerce}"
API_DOMAIN="${API_DOMAIN:-api.example.com}"

log()    { echo "[$(date -u '+%Y-%m-%dT%H:%M:%SZ')] $*"; }
pass()   { log "✅  $*"; }
fail()   { log "❌  $*"; FAILURES=$((FAILURES+1)); }

FAILURES=0

log "=== Failover Verification ==="

# ─── 1. Health endpoint returns 200 ──────────────────────────────────────────

log "[Check 1] API health endpoint..."
HEALTH_RESPONSE=$(curl -sf --max-time 10 "https://${API_DOMAIN}/health" 2>/dev/null || echo '{}')
HTTP_CODE=$(curl -sf -o /dev/null -w "%{http_code}" --max-time 10 "https://${API_DOMAIN}/health" 2>/dev/null || echo "000")

if [[ "${HTTP_CODE}" == "200" ]]; then
  pass "Health endpoint returned 200"
else
  fail "Health endpoint returned ${HTTP_CODE}"
fi

# ─── 2. Serving from secondary region ────────────────────────────────────────

log "[Check 2] Verifying serving region..."
ACTIVE_REGION=$(echo "${HEALTH_RESPONSE}" | python3 -c "import sys,json; print(json.load(sys.stdin).get('region','unknown'))" 2>/dev/null || echo "unknown")

if [[ "${ACTIVE_REGION}" == "${SECONDARY_REGION}" ]]; then
  pass "Traffic routed to secondary region (${SECONDARY_REGION})"
else
  fail "Expected secondary region ${SECONDARY_REGION}, got: ${ACTIVE_REGION}"
fi

# ─── 3. Database connectivity in secondary ────────────────────────────────────

log "[Check 3] Database status from secondary..."
DB_STATUS=$(echo "${HEALTH_RESPONSE}" | python3 -c "import sys,json; print(json.load(sys.stdin).get('database','unknown'))" 2>/dev/null || echo "unknown")

if [[ "${DB_STATUS}" == "connected" ]]; then
  pass "Secondary DB is connected"
else
  fail "Secondary DB status: ${DB_STATUS}"
fi

# ─── 4. Route 53 health check status ─────────────────────────────────────────

log "[Check 4] Route 53 health check statuses..."
CHECKS=$(aws route53 list-health-checks \
  --query 'HealthChecks[*].[Id,HealthCheckConfig.FullyQualifiedDomainName]' \
  --output text 2>/dev/null || echo "")

while IFS=$'\t' read -r check_id fqdn; do
  STATUS=$(aws route53 get-health-check-status \
    --health-check-id "${check_id}" \
    --query 'HealthCheckObservations[0].StatusReport.Status' \
    --output text 2>/dev/null || echo "unknown")
  log "  Health check ${check_id} (${fqdn}): ${STATUS}"
done <<< "${CHECKS}"

# ─── 5. Aurora Global DB replication lag ─────────────────────────────────────

log "[Check 5] Aurora Global DB replication lag..."
SECONDARY_CLUSTER="${PROJECT}-secondary"
LAG=$(aws cloudwatch get-metric-statistics \
  --namespace AWS/RDS \
  --metric-name AuroraGlobalDBReplicationLag \
  --dimensions Name=DBClusterIdentifier,Value="${SECONDARY_CLUSTER}" \
  --start-time "$(date -u -d '5 minutes ago' '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || date -u -v-5M '+%Y-%m-%dT%H:%M:%SZ')" \
  --end-time "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" \
  --period 300 \
  --statistics Maximum \
  --region "${SECONDARY_REGION}" \
  --query 'Datapoints[0].Maximum' \
  --output text 2>/dev/null || echo "N/A")

log "  Last replication lag before failover: ${LAG}ms"
if [[ "${LAG}" != "N/A" && "${LAG}" != "None" ]]; then
  LAG_INT=${LAG%.*}
  if [[ ${LAG_INT} -lt 30000 ]]; then
    pass "Replication lag was within acceptable range (${LAG}ms < 30000ms)"
  else
    fail "Replication lag exceeded threshold: ${LAG}ms"
  fi
fi

# ─── 6. ECS service running in secondary ─────────────────────────────────────

log "[Check 6] ECS service status in secondary region..."
RUNNING=$(aws ecs describe-services \
  --cluster "${PROJECT}-secondary" \
  --services "${PROJECT}-secondary-app" \
  --region "${SECONDARY_REGION}" \
  --query 'services[0].runningCount' \
  --output text 2>/dev/null || echo "0")

if [[ "${RUNNING}" -gt 0 ]]; then
  pass "Secondary ECS service has ${RUNNING} running tasks"
else
  fail "Secondary ECS service has 0 running tasks"
fi

# ─── Summary ─────────────────────────────────────────────────────────────────

log ""
log "=== VERIFICATION SUMMARY ==="
if [[ ${FAILURES} -eq 0 ]]; then
  log "✅  ALL CHECKS PASSED — secondary region is serving traffic correctly"
  exit 0
else
  log "❌  ${FAILURES} CHECK(S) FAILED — review output above"
  exit 1
fi
