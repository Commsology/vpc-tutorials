#!/usr/bin/env bash
# Fails when a tutorial resource breaks the lab rules (research/2026-10-28-lab-and-address-plan.md,
# "The check"). Usage: hygiene-check.sh --inventory FILE   (the JSON that collect-inventory.sh builds)
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)

LAB_GROUP="vpct-lab"
NAME_PREFIX="vpct-"
PROJECT_TAG="project:vpc-tutorials"
REQUIRED_TAGS="$PROJECT_TAG owner: series: chapter:"   # an entry ending in ":" matches any value
# Types that take no tags and live in no resource group (lab finding, 28 Oct 2026).
UNTAGGABLE_TYPES="access-group apikey"
# Types that take tags but live in no resource group (lab finding, 28 Oct 2026): checked by name.
UNGROUPED_TYPES="serviceid"

inventory=""
while [ $# -gt 0 ]; do
  case "$1" in
    --inventory) inventory=${2:-}; shift 2 ;;
    *) echo "usage: hygiene-check.sh [--inventory FILE]" >&2; exit 2 ;;
  esac
done

if [ -z "$inventory" ]; then
  inventory=$(mktemp); trap 'rm -f "$inventory"' EXIT
  "$here/collect-inventory.sh" > "$inventory" || { echo "hygiene-check: collection failed" >&2; exit 2; }
fi
[ -f "$inventory" ] || { echo "hygiene-check: inventory file not found: $inventory" >&2; exit 2; }
jq -e '.regions | type == "object"' "$inventory" > /dev/null 2>&1 || { echo "hygiene-check: not a usable inventory: $inventory" >&2; exit 2; }

# Flatten the inventory to one record per resource. The resource group comes from the VPC API
# JSON; `resource search` shows "No resource group" for VPC resources, so it is never used for them.
jq -r --arg lab "$LAB_GROUP" --arg prefix "$NAME_PREFIX" --arg ptag "$PROJECT_TAG" \
  --argjson required "$(printf '%s\n' $REQUIRED_TAGS | jq -R . | jq -s .)" \
  --argjson untaggable "$(printf '%s\n' $UNTAGGABLE_TYPES | jq -R . | jq -s .)" \
  --argjson ungrouped "$(printf '%s\n' $UNGROUPED_TYPES | jq -R . | jq -s .)" '
  def kinds: {vpcs:"vpc", subnets:"subnet", security_groups:"security-group", network_acls:"network-acl",
             routing_tables:"routing-table", public_gateways:"public-gateway", floating_ips:"floating-ip",
             instances:"instance", volumes:"volume", virtual_network_interfaces:"virtual-network-interface",
             load_balancers:"load-balancer", vpn_gateways:"vpn-gateway", keys:"ssh-key"};
  (.resource_groups | map({(.id): .name}) | add // {}) as $groups
  | (.search // []) as $search
  | [.regions[][][] | .crn] as $apiCrns
  # Routing tables carry no resource group of their own: they take the group of their VPC.
  | ([.regions | to_entries[] | .key as $r | .value.vpcs[] | {key: "\($r)/\(.name)", value: .resource_group.name}] | from_entries) as $vpcGroups
  | ($search | map({(.crn): .tags}) | add // {}) as $tagsByCrn
  | [ (.regions | to_entries[] | .key as $region | .value | to_entries[]
        | kinds[.key] as $kind | .value[]
        | { region: $region, type: $kind, name: .name, crn: .crn,
            group: (.resource_group.name // $vpcGroups["\($region)/\(.vpc.name // "")"] // ""),
            vpc: (if $kind == "vpc" then .name else (.vpc.name // "") end) }),
      # Search names access groups family "iam", type "groups"; the rules call them access-group.
      ($search | map(select(.type != null)) | map(if .family == "iam" and .type == "groups" then .type = "access-group" else . end) | .[] as $s
        | select($apiCrns | index($s.crn) | not)
        | { region: "global", type: $s.type, name: $s.name, crn: $s.crn,
            group: (if $s.type == "resource-group" then $s.name else ($groups[$s.resource_group_id // ""] // "") end),
            vpc: "" }) ]
  | map(. + { tags: ($tagsByCrn[.crn] // []) })
  | map(.untaggable = (.type as $t | $untaggable | index($t) != null))
  | map(.ungrouped = (.type as $t | $ungrouped | index($t) != null))
  | . as $all
  | ( $all[] | select(.untaggable | not) | select(.ungrouped | not)
      | select((.name | startswith($prefix)) or (.tags | index($ptag)))
      | select(.group != $lab and .type != "resource-group")
      | "FAIL rule 1: \(.region) \(.type) \(.name) is in resource group \(.group | if . == "" then "(none/unknown)" else . end), not \($lab)" ),
    ( $all[] | select(.untaggable | not)
      | select(.group == $lab or (.vpc | startswith($prefix)))
      | select(.name | startswith($prefix) | not)
      | "FAIL rule 2: \(.region) \(.type) \(.name) does not start with \($prefix)" ),
    ( $all[] | select(.untaggable | not)
      | select(.group == $lab or (.ungrouped and (.name | startswith($prefix)))) | .tags as $tags
      | $required[] as $r
      | select(($tags | map(select(if ($r | endswith(":")) then startswith($r) else . == $r end)) | length) == 0)
      | "FAIL rule 3: \(.region) \(.type) \(.name) lacks \($r)" ),
    "COUNT \($all | length)"
' "$inventory" > "${inventory}.out" || { echo "hygiene-check: could not read $inventory" >&2; rm -f "${inventory}.out"; exit 2; }

grep -v '^COUNT' "${inventory}.out"
violations=$(grep -c '^FAIL' "${inventory}.out")
count=$(sed -n 's/^COUNT //p' "${inventory}.out")
rm -f "${inventory}.out"
echo "hygiene-check: $count resources checked, $violations violations"
[ "$violations" = 0 ]
