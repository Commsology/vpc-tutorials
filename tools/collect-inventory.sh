#!/usr/bin/env bash
# Prints one JSON inventory of the lab on stdout, for hygiene-check.sh and cost-guard.sh. Read-only.
# Every call goes through tools/ic, so IBMCLOUD_HOME must be your own folder. IC= overrides the
# command (the tests use a stub). Targeting a region changes the target in your own folder only.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
ic=${IC:-$here/ic}

REGIONS="us-east us-south"
LAB_GROUP="vpct-lab"
# inventory key : ibmcloud is subcommand
VPC_TYPES="vpcs:vpcs subnets:subnets security_groups:security-groups network_acls:network-acls
 public_gateways:public-gateways floating_ips:floating-ips instances:instances volumes:volumes
 virtual_network_interfaces:virtual-network-interfaces load_balancers:load-balancers
 vpn_gateways:vpn-gateways vpn_servers:vpn-servers bare_metal_servers:bare-metal-servers
 dedicated_hosts:dedicated-hosts shares:shares snapshots:snapshots keys:keys"

die() { echo "collect-inventory: $*" >&2; exit 1; }

work=$(mktemp -d); trap 'rm -rf "$work"' EXIT

run() { # run a command through ic; stdout is the JSON, any failure stops the collection
  "$ic" "$@" || die "failed: ic $*"
}

# Results go through files, not shell variables: a search over a shared account is bigger than
# the argument limit that jq --argjson would hit.
# combine DIR: one JSON object from DIR/*.json, each file's name (minus .json) becoming a key.
combine() { jq -n 'reduce inputs as $v ({}; .[input_filename | sub(".*/"; "") | sub("\\.json$"; "")] = $v)' "$1"/*.json; }

mkdir "$work/top" "$work/regions"
run resource groups --output json > "$work/top/resource_groups.json" || exit 1
lab_id=$(jq -r --arg g "$LAB_GROUP" '.[] | select(.name == $g) | .id' "$work/top/resource_groups.json")

for region in $REGIONS; do
  run target -r "$region" > /dev/null || exit 1
  d="$work/$region"; mkdir "$d"
  for pair in $VPC_TYPES; do
    key=${pair%%:*}; sub=${pair#*:}
    run is "$sub" --output json > "$d/$key.json" || exit 1
  done
  echo '[]' > "$d/routing_tables.json"
  for vpc in $(jq -r '.[] | "\(.id):\(.name)"' "$d/vpcs.json"); do
    run is vpc-routing-tables "${vpc%%:*}" --output json > "$d/rt.tmp" || exit 1
    jq --arg n "${vpc#*:}" --slurpfile new "$d/rt.tmp" '. + ($new[0] | map(. + {vpc: {name: $n}}))' "$d/routing_tables.json" > "$d/rt.out" || die "bad routing table JSON"
    mv "$d/rt.out" "$d/routing_tables.json"; rm -f "$d/rt.tmp"
  done
  combine "$d" > "$work/regions/$region.json"
done
combine "$work/regions" > "$work/top/regions.json"

# Tags and service instances: everything named vpct-, tagged for us, or in the lab group.
query="name:vpct-* OR tags:\"project:vpc-tutorials\""
[ -n "$lab_id" ] && query="$query OR resource_group_id:$lab_id"
run resource search "$query" --output json > "$work/search.raw" || exit 1
jq '.items // .' "$work/search.raw" > "$work/top/search.json" || die "bad search JSON"
run tg gateways --output json > "$work/top/transit_gateways.json" || exit 1

combine "$work/top"
