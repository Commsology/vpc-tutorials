#!/bin/zsh
# Keeps the spoke routes pointing at the active firewall node.
#
# The FortiGate connector moves the hub's ingress routes when the active node changes. It does not
# touch routes in other VPCs. This script reads where the connector put the hub route and, when a
# spoke route names the other node, updates the spoke route's next hop.
#
# usage: spoke-follow.sh [once]
# env:   HUB_VPC (vpct-hub)  HUB_TABLE (vpct-hub-tgw-ingress-rt)  HUB_ROUTE (vpct-hub-tgw-prod-to-fgt-rt)
#        SPOKE_ROUTES  space separated "vpc:table:route" entries
#        INTERVAL (5 seconds)
# The caller has logged in and targeted the region and resource group.
HUB_VPC=${HUB_VPC:-vpct-hub}
HUB_TABLE=${HUB_TABLE:-vpct-hub-tgw-ingress-rt}
HUB_ROUTE=${HUB_ROUTE:-vpct-hub-tgw-prod-to-fgt-rt}
SPOKE_ROUTES=${SPOKE_ROUTES:-"vpct-prod:vpct-prod-default-rt:vpct-prod-to-dev-via-fgt-rt vpct-dev:vpct-dev-default-rt:vpct-dev-to-prod-via-fgt-rt"}
INTERVAL=${INTERVAL:-5}

next_hop() { ibmcloud is vpc-routing-table-route "$1" "$2" "$3" --output json | python3 -c "import json,sys;print(json.load(sys.stdin)['next_hop']['address'])"; }

follow() {
  local want have vpc table route entry
  want=$(next_hop $HUB_VPC $HUB_TABLE $HUB_ROUTE) || return 1
  [ -n "$want" ] || return 1
  for entry in ${=SPOKE_ROUTES}; do
    IFS=: read -r vpc table route <<< "$entry"
    have=$(next_hop $vpc $table $route) || continue
    if [ "$have" != "$want" ]; then
      echo "$(date -u +%H:%M:%S) $route: $have -> $want"
      ibmcloud is vpc-routing-table-route-update $vpc $table $route --next-hop $want > /dev/null
    fi
  done
}

if [ "$1" = once ]; then follow; exit $?; fi
while true; do follow; perl -e "select(undef,undef,undef,$INTERVAL)"; done
