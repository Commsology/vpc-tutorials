#!/usr/bin/env bash
# Checks that the lab holds what series N of the estate must have produced, by hand or from
# terraform/estate. The list is tools/estate-expected.txt. Usage: estate-check.sh N [--inventory FILE]
# Without --inventory it collects one with collect-inventory.sh (read-only, both regions).
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
usage() { echo "usage: estate-check.sh N [--inventory FILE]   (N is 1 to 9)" >&2; exit 2; }

n=${1:-}; shift || true
[[ "$n" =~ ^[1-9]$ ]] || usage
inventory=""
while [ $# -gt 0 ]; do
  case "$1" in --inventory) inventory=${2:-}; shift 2 ;; *) usage ;; esac
done
if [ -z "$inventory" ]; then
  inventory=$(mktemp); trap 'rm -f "$inventory"' EXIT
  "$here/collect-inventory.sh" > "$inventory" || { echo "estate-check: collection failed" >&2; exit 2; }
fi
jq -e '.regions | type == "object"' "$inventory" > /dev/null 2>&1 || { echo "estate-check: not a usable inventory: $inventory" >&2; exit 2; }

missing=0; total=0
while read -r series region type name; do
  [ "$series" -le "$n" ] || continue
  total=$((total + 1))
  case "$type" in
    vpc) path=".regions[\"$region\"].vpcs" ;;
    subnet) path=".regions[\"$region\"].subnets" ;;
    sg) path=".regions[\"$region\"].security_groups" ;;
    acl) path=".regions[\"$region\"].network_acls" ;;
    instance) path=".regions[\"$region\"].instances" ;;
    tgw) path=".transit_gateways" ;;
    *) echo "estate-check: unknown type $type in the expected list" >&2; exit 2 ;;
  esac
  if [[ "$name" == *\* ]]; then
    found=$(jq -r --arg p "${name%\*}" "[($path // [])[] | select(.name | startswith(\$p))] | length" "$inventory")
  else
    found=$(jq -r --arg n "$name" "[($path // [])[] | select(.name == \$n)] | length" "$inventory")
  fi
  if [ "$found" = 0 ]; then echo "MISSING $region $type $name"; missing=$((missing + 1)); fi
done < <(grep -vE '^(#|$)' "$here/estate-expected.txt")

if [ "$missing" = 0 ]; then echo "estate-check: series $n: all present ($total items)"; exit 0; fi
echo "estate-check: series $n: $missing of $total items missing"; exit 1
