#!/usr/bin/env bash
# Lists resources tagged project:vpc-tutorials that cost money while they exist. Fails when any
# exists and tools/.chapter-in-progress does not. The tester creates that file at the start of a run
# and removes it at the end. Usage: cost-guard.sh [--inventory FILE]
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)

PROJECT_TAG="project:vpc-tutorials"
CHAPTER_FILE="$here/.chapter-in-progress"
# Inventory keys (see collect-inventory.sh) and the type name printed for each. The FortiGate is an instance.
COSTLY_KEYS="instances:instance bare_metal_servers:bare-metal-server dedicated_hosts:dedicated-host
 vpn_gateways:vpn-gateway vpn_servers:vpn-server load_balancers:load-balancer floating_ips:floating-ip
 public_gateways:public-gateway shares:file-share volumes:volume snapshots:snapshot"

inventory=""
while [ $# -gt 0 ]; do
  case "$1" in
    --inventory) inventory=${2:-}; shift 2 ;;
    *) echo "usage: cost-guard.sh [--inventory FILE]" >&2; exit 2 ;;
  esac
done

if [ -z "$inventory" ]; then
  inventory=$(mktemp); trap 'rm -f "$inventory"' EXIT
  "$here/collect-inventory.sh" > "$inventory" || { echo "cost-guard: collection failed" >&2; exit 2; }
fi
[ -f "$inventory" ] || { echo "cost-guard: inventory file not found: $inventory" >&2; exit 2; }
jq -e '.regions | type == "object"' "$inventory" > /dev/null 2>&1 || { echo "cost-guard: not a usable inventory: $inventory" >&2; exit 2; }

keymap=$(printf '%s\n' $COSTLY_KEYS | jq -R 'split(":") | {key: .[0], value: .[1]}' | jq -s 'from_entries')
found=$(jq -r --arg ptag "$PROJECT_TAG" --argjson keymap "$keymap" '
  ((.search // []) | map({(.crn): .tags}) | add // {}) as $tags
  | ( (.regions // {} | to_entries[] | .key as $region | .value | to_entries[]
        | select($keymap[.key]) | $keymap[.key] as $type | .value[]
        | {region: $region, type: $type, name: .name, crn: .crn}),
      ((.transit_gateways // [])[] | {region: "global", type: "transit-gateway", name: .name, crn: .crn}) )
  | select(($tags[.crn] // []) | index($ptag))
  | "\(.region) \(.type) \(.name)"' "$inventory") || { echo "cost-guard: could not read $inventory" >&2; exit 2; }

if [ -z "$found" ]; then
  echo "cost-guard: nothing costing money is tagged $PROJECT_TAG"
  exit 0
fi

echo "$found"
if [ -f "$CHAPTER_FILE" ]; then
  echo "cost-guard: chapter in progress: $(head -n1 "$CHAPTER_FILE")"
  exit 0
fi
echo "cost-guard: FAIL: these cost money and no chapter is in progress (tools/.chapter-in-progress is missing). Tear them down."
exit 1
