#!/usr/bin/env bash
# Sets up the Edgegap side of the Photon Bolt demo through the Edgegap API, no dashboard needed:
#   registry -> short-lived credentials -> docker push -> app + version (UDP, default 5000)
#
#   export EDGEGAP_API_TOKEN="token <your API token>"        # dashboard: User Settings > Tokens
#   ./scripts/edgegap-setup.sh --image bolt-demo:local   # the image built from the Linux server build and Dockerfile
#
# Options: --image <local image>   push it and create the app version (omit to only prepare registry and app)
#          --tag <tag>             image tag and version name, default: UTC YYYYMMDD-HHMM
#          --app <name>            default: photon-bolt-demo
#          --port <udp port>       the port your Bolt server listens on, default 5000
# Needs curl and jq. Nothing is written to tracked files.
set -euo pipefail

IMAGE="${IMAGE:-}"; TAG="${EDGEGAP_TAG:-$(date -u +%Y%m%d-%H%M)}"; APP="${EDGEGAP_APP:-photon-bolt-demo}"; PORT="${EDGEGAP_PORT:-5000}"
while [ $# -gt 0 ]; do
  case "$1" in
    --image) IMAGE="$2"; shift 2;; --tag) TAG="$2"; shift 2;; --app) APP="$2"; shift 2;; --port) PORT="$2"; shift 2;;
    *) echo "Unknown option $1" >&2; exit 1;;
  esac
done
: "${EDGEGAP_API_TOKEN:?Set EDGEGAP_API_TOKEN (the value starts with \"token \").}"
AUTH="$EDGEGAP_API_TOKEN"; case "$AUTH" in token\ *|Bearer\ *) ;; *) AUTH="token $AUTH";; esac
API="${EDGEGAP_API_URL:-https://api.edgegap.com}"
command -v jq >/dev/null || { echo "jq is required (https://jqlang.github.io/jq/)" >&2; exit 1; }

# call METHOD PATH [JSON]: sets CODE and BODY; fails on >= 400 unless the status is in $OK
call() {
  local method="$1" path="$2" body="${3:-}" out
  if [ -n "$body" ]; then
    out="$(curl -sS -X "$method" "$API$path" -H "authorization: $AUTH" -H 'content-type: application/json' -d "$body" -w '\n%{http_code}')"
  else
    out="$(curl -sS -X "$method" "$API$path" -H "authorization: $AUTH" -w '\n%{http_code}')"
  fi
  CODE="${out##*$'\n'}"; BODY="${out%$'\n'*}"
  if [ "$CODE" -ge 400 ] && [[ " ${OK:-} " != *" $CODE "* ]]; then echo "$method $path -> $CODE ${BODY:0:400}" >&2; exit 1; fi
}

call POST /v3/container-registry
host="$(jq -r '.registry_host // "registry.edgegap.com"' <<<"$BODY")"; project="$(jq -r .project <<<"$BODY")"
echo "Registry: $host/$project"
OK=409 call POST /v1/app "$(jq -n --arg n "$APP" '{name:$n,is_active:true,image:"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="}')"
echo "App: $APP"
if [ -z "$IMAGE" ]; then echo "No --image given: registry and app are ready; run again with --image to push and create the version."; exit 0; fi

call POST /v3/container-registry/short-lived-credentials '{"label":"bolt-demo-setup"}'
cid="$(jq -r .id <<<"$BODY")"; cuser="$(jq -r .username <<<"$BODY")"; csecret="$(jq -r .secret <<<"$BODY")"
remote="$host/$project/$APP:$TAG"
cleanup() { OK=404 call DELETE "/v3/container-registry/short-lived-credentials/$cid" || true; docker logout "$host" >/dev/null 2>&1 || true; }
trap cleanup EXIT
docker tag "$IMAGE" "$remote"
for i in 1 2 3 4; do # new credentials can take a few seconds to be accepted
  printf '%s' "$csecret" | docker login "$host" --username "$cuser" --password-stdin
  docker push "$remote" && break
  [ "$i" = 4 ] && { echo "docker push failed" >&2; exit 1; }
  sleep 5
done
cleanup; trap - EXIT

tagonly="$(jq -n --arg t "$TAG" --arg i "$project/$APP" '{docker_tag:$t,docker_image:$i}')"
OK=404 call PATCH "/v1/app/$APP/version/$TAG" "$tagonly"
if [ "$CODE" = 404 ]; then
  call POST "/v1/app/$APP/version" "$(jq -n --arg t "$TAG" --arg h "$host" --arg i "$project/$APP" \
    '{name:$t,is_active:true,docker_repository:$h,registry_profile:"Edgegap",docker_tag:$t,docker_image:$i,req_cpu:1024,req_memory:2048,req_video:0,max_duration:60,
      ports:[{port:($PORT|tonumber),protocol:"UDP",to_check:false,tls_upgrade:false,name:"gameport"}]}')"
fi
echo "Version: $TAG (port gameport $PORT/UDP)"
echo
echo "Deploy it with POST $API/v1/deploy and {\"app_name\":\"$APP\",\"version_name\":\"$TAG\",\"ip_list\":[\"<a player's IP>\"]}, or from the dashboard."
