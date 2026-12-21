#!/usr/bin/env bash
# Stop/start the project EC2 instances to save AWS credits when not demoing.
# Usage: ./scripts/stop-start-aws.sh <stop|start|status>
# Env:   APP_INSTANCE_ID, MONITORING_INSTANCE_ID (at least one required;
#        from `terraform output`), AWS_REGION (required)
# Explicit subcommand required — running with no argument only prints usage.
# Stopped instances do not consume compute credits (EBS still draws a little).
# NOTE: public IPs may change after start (unless Elastic IPs are used) —
# re-check Terraform outputs / the console and update ansible/inventory.ini.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: ./scripts/stop-start-aws.sh <stop|start|status>

  stop    Stop app + monitoring EC2 instances (save credits when not demoing)
  start   Start them again (public IPs may change — re-check outputs)
  status  Show instance state

Environment:
  AWS_REGION              AWS region (required)
  APP_INSTANCE_ID         App EC2 instance ID, e.g. i-0123... (from terraform output)
  MONITORING_INSTANCE_ID  Monitoring EC2 instance ID (from terraform output)
                          At least one of the two IDs must be set.
EOF
}

case "${1:-}" in
  -h|--help|"") usage; [ -n "${1:-}" ] && exit 0 || exit 1 ;;
  stop|start|status) ACTION="$1" ;;
  *) echo "ERROR: unknown subcommand '${1}'" >&2; usage >&2; exit 1 ;;
esac

: "${AWS_REGION:?Set AWS_REGION}"
command -v aws >/dev/null 2>&1 || { echo "ERROR: aws CLI not found" >&2; exit 1; }

IDS=()
[ -n "${APP_INSTANCE_ID:-}" ] && IDS+=("$APP_INSTANCE_ID")
[ -n "${MONITORING_INSTANCE_ID:-}" ] && IDS+=("$MONITORING_INSTANCE_ID")
if [ "${#IDS[@]}" -eq 0 ]; then
  echo "ERROR: set APP_INSTANCE_ID and/or MONITORING_INSTANCE_ID (see terraform output)" >&2
  exit 1
fi

case "$ACTION" in
  stop)
    echo "Stopping instances: ${IDS[*]}"
    aws ec2 stop-instances --region "$AWS_REGION" --instance-ids "${IDS[@]}" \
      --query 'StoppingInstances[].{Id:InstanceId,State:CurrentState.Name}' --output table
    echo "Stopped. Compute credits are no longer consumed (EBS still draws a little)."
    ;;
  start)
    echo "Starting instances: ${IDS[*]}"
    aws ec2 start-instances --region "$AWS_REGION" --instance-ids "${IDS[@]}" \
      --query 'StartingInstances[].{Id:InstanceId,State:CurrentState.Name}' --output table
    echo "Wait for 'running', then re-check public IPs (they may have changed)"
    echo "and update ansible/inventory.ini before redeploying."
    ;;
  status)
    aws ec2 describe-instances --region "$AWS_REGION" --instance-ids "${IDS[@]}" \
      --query 'Reservations[].Instances[].{Id:InstanceId,Type:InstanceType,State:State.Name,PublicIp:PublicIpAddress}' \
      --output table
    ;;
esac
