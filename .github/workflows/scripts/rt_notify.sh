#!/usr/bin/env bash
# Posts one release-train event to the Slack Workflow webhook in RT_SLACK_WEBHOOK, as the JSON fields
#   {event, title, repo, version, status, reason, link}
# that the OpenJD release train's other repositories send. A run outside the upstream organization (a fork) prefixes
# the title with "[fork test]".
#
# Usage: rt_notify.sh <event> <title> <version> <status> <reason> <link>
#
# A notification never fails the release: every outcome exits 0 with a one-line note. The webhook URL is never
# printed and never on a command line (curl reads it from stdin).
set -uo pipefail

event="${1:-}" title="${2:-}" version="${3:-}" status="${4:-}" reason="${5:-}" link="${6:-}"
note() { echo "Slack notification ${event:-unknown}: $1"; exit 0; }

case "$event" in
  release_pr_opened | released | workflow_error) ;;
  *) note "not sent: not a release-train event" ;;
esac
url="${RT_SLACK_WEBHOOK:-}"
[ -n "$url" ] || note "not sent: no Slack webhook is configured"
[[ "$url" == https://* && "$url" != *[[:space:]\"\\]* ]] || note "not sent: the Slack webhook is not an https URL"

owner="${GITHUB_REPOSITORY_OWNER:-${GITHUB_REPOSITORY%%/*}}"
if [ "${owner,,}" != "openjobdescription" ]; then
  title="[fork test] $title"
fi

body=$(jq -cn --arg event "$event" --arg title "$title" --arg repo "${GITHUB_REPOSITORY:-}" \
  --arg version "$version" --arg status "$status" --arg reason "$reason" --arg link "$link" \
  '{event: $event, title: $title, repo: $repo, version: $version, status: $status, reason: $reason, link: $link}') ||
  note "not sent: the fields are not valid"

code=$(printf 'url = "%s"\n' "$url" |
  curl -K - --silent --output /dev/null --write-out '%{http_code}' --max-time 10 \
    --header 'Content-Type: application/json' --user-agent 'openjd-release-train (+https://github.com/OpenJobDescription)' \
    --data "$body" 2>/dev/null) || note "not sent: the request failed"
if [[ "$code" =~ ^2[0-9][0-9]$ ]]; then
  note "sent (HTTP $code)"
fi
note "not sent: HTTP $code"
