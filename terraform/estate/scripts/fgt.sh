#!/usr/bin/env bash
# Installs or removes the FortiGate cross-zone pair, the way chapters 85 and 88 do.
# The offering's Terraform source is in an IBM-internal repository that a workspace made by
# Terraform cannot read (tested 1 November 2026: "Template doesn't exist"). The catalogue
# install can, so Terraform calls it.
#   fgt.sh install   reads FGT_VALUES (JSON), FGT_RG_ID, FGT_VERSION_LOCATOR, FGT_TAGS
#   fgt.sh destroy
# Needs IBMCLOUD_HOME of your own and a logged-in CLI. Uses tools/ic.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
ic="$here/../../../tools/ic"
WS_NAME="${FGT_WS_NAME:-vpct-hub-fgt-ha-ws}"
REGION="${FGT_REGION:-us-east}"
PREFIX="${FGT_PREFIX:-vpct-hub-fgt}"

ws_id() { "$ic" schematics workspace list --output json | python3 -c "
import json,sys
for w in json.load(sys.stdin).get('workspaces',[]):
    if w['name']=='$WS_NAME': print(w['id'])"; }

ws_status() { "$ic" schematics workspace get --id "$1" --output json | python3 -c "import json,sys;print(json.load(sys.stdin)['status'])"; }

wait_for() { # $1 workspace id, $2 the end states, as a pattern. Right after an install the status
  # is INACTIVE until the apply starts, so install waits for ACTIVE or FAILED only.
  for _ in $(seq 1 90); do
    s=$(ws_status "$1")
    if [[ "$s" =~ ^($2)$ ]]; then echo "$s"; return 0; fi
    sleep 10
  done
  echo TIMEOUT; return 1
}

tidy() { # Tags what the tile made and names its boot volumes. Floating IPs and log disks stay in
  # the Default group: the tile ignores the resource group for them (chapter 88) and they cannot be moved.
  local crn name
  for i in 1 2; do
    n=$("$ic" is instances --output json | python3 -c "
import json,sys
for x in json.load(sys.stdin):
    if x['name'].startswith('$PREFIX-fortigate$i'): print(x['name'], x['boot_volume_attachment']['volume']['id'], x['boot_volume_attachment']['volume']['crn'])")
    if [ -n "$n" ]; then
      read -r _ vid vcrn <<< "$n"
      "$ic" is volume-update "$vid" --name "$PREFIX-fortigate$i-boot" >/dev/null
      # The search index lags behind the rename, so tag the boot volume directly.
      "$ic" resource tag-attach --resource-id "$vcrn" --tag-names "$FGT_TAGS" >/dev/null
    fi
  done
  "$ic" resource search "name:$PREFIX*" --output json | python3 -c "
import json,sys
for r in json.load(sys.stdin).get('items',[]): print(r['crn'])" | while read -r crn; do
    "$ic" resource tag-attach --resource-id "$crn" --tag-names "$FGT_TAGS" >/dev/null 2>&1 || echo "fgt: could not tag $crn" >&2
  done
}

secure_key() { # The install stores IBMCLOUD_API_KEY as plain text (chapter 85). Mark it secure.
  # The update replaces the whole variable list, so every input is sent again. Nothing is printed.
  local d f
  d=$(mktemp -d); f="$d/vars.json"
  "$ic" schematics workspace get --id "$1" --output json | python3 -c "
import json,sys
w=json.load(sys.stdin)
vs=w['template_data'][0]['variablestore']
out=[]
for v in vs:
    e={'name':v['name'],'value':v.get('value',''),'type':v.get('type','string')}
    if v['name']=='IBMCLOUD_API_KEY': e['secure']=True
    out.append(e)
t=w['template_data'][0]['type']  # the workspace reports terraform_1.6; an update wants terraform_v1.6
t=t.replace('terraform_','terraform_v') if not t.startswith('terraform_v') else t
json.dump({'template_data':[{'type':t,'variablestore':out}]},open('$f','w'))" || { rm -rf "$d"; return 1; }
  "$ic" schematics workspace update --id "$1" --file "$f" >/dev/null || { rm -rf "$d"; return 1; }
  rm -rf "$d"
  # Check: the key must read as sensitive and the other inputs must still be there.
  "$ic" schematics workspace get --id "$1" --output json | python3 -c "
import json,sys
vs={v['name']:v for v in json.load(sys.stdin)['template_data'][0]['variablestore']}
assert vs['IBMCLOUD_API_KEY'].get('secure') is True, 'key is not secure'
assert 'REGION' in vs and 'VPC' in vs, 'inputs were lost'
print('fgt: IBMCLOUD_API_KEY is secure,', len(vs), 'inputs kept')"
}

sgrule() { # security-group-rule-add that accepts a rule already there, so a rerun is safe
  local out
  out=$("$ic" is security-group-rule-add "$@" 2>&1) && return 0
  echo "$out" | grep -q validation_unique_failed && return 0
  echo "$out" >&2; return 1
}

vnis() { "$ic" is virtual-network-interfaces --output json; }

configure() { # What chapters 88 and 91 do by hand once the pair is up:
  # IP spoofing on both nodes' port2 interfaces, the admin and spoke rules on the tile's
  # security groups, and the FortiGate's static routes and accept policy.
  # Needs FGT_SSH_KEY_FILE, FGT_GATEWAY (the port2 subnet gateway), FGT_ROUTE_DSTS and
  # FGT_SPOKE_CIDRS (comma lists), FGT_ADMIN_CIDRS (comma list, may be empty).
  : "${FGT_SSH_KEY_FILE:?}" "${FGT_GATEWAY:?}" "${FGT_ROUTE_DSTS:?}" "${FGT_SPOKE_CIDRS:?}"
  local gw kh i id c n p sg_priv sg_pub fip cfg mode done_cfg=0 all
  all=$(vnis)
  # Each firewall's host key is pinned on first contact and kept for this run only.
  kh=$(mktemp); trap 'rm -f "$kh"' RETURN
  for i in 1 2; do
    id=$(echo "$all" | python3 -c "
import json,sys
for v in json.load(sys.stdin):
    if v['name'].startswith('$PREFIX-fgt$i-interface2-'): print(v['id'])")
    [ -n "$id" ] || { echo "fgt: no port2 interface for node $i" >&2; return 1; }
    "$ic" is virtual-network-interface-update "$id" --allow-ip-spoofing true >/dev/null || return 1
  done
  echo "fgt: IP spoofing on for the port2 interfaces of both nodes"

  sg_priv=$("$ic" is security-groups --output json | python3 -c "
import json,sys
for g in json.load(sys.stdin):
    if g['name'].startswith('$PREFIX-sg-private-'): print(g['id'])")
  sg_pub=$("$ic" is security-groups --output json | python3 -c "
import json,sys
for g in json.load(sys.stdin):
    if g['name'].startswith('$PREFIX-sg-public-'): print(g['id'])")
  [ -n "$sg_priv" ] && [ -n "$sg_pub" ] || { echo "fgt: tile security groups not found" >&2; return 1; }
  for c in ${FGT_SPOKE_CIDRS//,/ }; do
    sgrule "$sg_priv" inbound tcp --remote "$c" --name "fgt-tcp-from-${c//[.\/]/-}" >/dev/null || return 1
  done
  sgrule "$sg_priv" outbound all --remote 10.0.0.0/8 --name fgt-out-estate >/dev/null || return 1
  sgrule "$sg_priv" inbound icmp --remote 10.0.0.0/8 --name fgt-icmp-from-estate >/dev/null || return 1
  for c in ${FGT_ADMIN_CIDRS//,/ }; do
    for p in 22 443; do
      sgrule "$sg_pub" inbound tcp --remote "$c" --port-min $p --port-max $p --name "fgt-admin-$p-${c//[.\/]/-}" >/dev/null || return 1
    done
  done
  echo "fgt: security group rules added"

  # Static routes belong to each node: node 2 is in zone 2, so its port2 gateway differs (found on
  # 2 November 2026: routes set on the primary did not appear on the secondary). The policy
  # replicates from the primary.
  routes_cfg() { # $1 the port2 gateway of the node
    local r="config router static" k=1 d
    for d in ${FGT_ROUTE_DSTS//,/ }; do
      k=$((k + 1))
      r="$r
edit $k
set dst ${d%/*} 255.255.0.0
set gateway $1
set device \"port2\"
next"
    done
    printf '%s\nend\n' "$r"
  }
  cfg='config firewall policy
edit 1
set name "spokes-inspect"
set srcintf "port2"
set dstintf "port2"
set srcaddr "all"
set dstaddr "all"
set action accept
set schedule "always"
set service "ALL"
set logtraffic all
next
end'
  # A pair that has just booted may not have elected a primary yet: go round again until one answers.
  for _round in $(seq 1 12); do
  for i in 1 2; do
    # The tile puts its floating IPs in the Default group (chapter 88), a group other teams use too.
    # So take only the floating IP whose target is this node's port4 interface, and only if exactly one.
    id=$(echo "$all" | python3 -c "
import json,sys
for v in json.load(sys.stdin):
    if v['name'].startswith('$PREFIX-fgt$i-interface4-'): print(v['id'])")
    fip=$("$ic" is floating-ips --resource-group-name Default --output json | VNI="$id" python3 -c "
import json,os,sys
m=[f['address'] for f in json.load(sys.stdin) if os.environ['VNI'] and (f.get('target') or {}).get('id')==os.environ['VNI']]
print(m[0] if len(m)==1 else '')")
    [ -n "$fip" ] || { echo "fgt: no floating IP on port4 of node $i" >&2; return 1; }
    mode=""
    for _ in $(seq 1 30); do
      mode=$(ssh -i "$FGT_SSH_KEY_FILE" -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$kh" -o ConnectTimeout=8 admin@"$fip" "get system status" 2>/dev/null | grep -oE "\\((Primary|Secondary)\\)" | head -1 || true)
      [ -n "$mode" ] && break
      sleep 10
    done
    [ -n "$mode" ] || { echo "fgt: node $i did not answer over SSH" >&2; return 1; }
    echo "fgt: node $i: $mode"
    gw=$FGT_GATEWAY; [ "$i" = 2 ] && gw=${FGT_GATEWAY_2:?}
    routes_cfg "$gw" | ssh -i "$FGT_SSH_KEY_FILE" -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$kh" admin@"$fip" >/dev/null || return 1
    echo "fgt: routes set on node $i through $gw"
    if echo "$mode" | grep -qi primary; then
      printf '%s\n' "$cfg" | ssh -i "$FGT_SSH_KEY_FILE" -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$kh" admin@"$fip" >/dev/null || return 1
      done_cfg=1
      echo "fgt: policy applied on node $i (primary)"
    fi
  done
  [ "$done_cfg" = 1 ] && break
  sleep 10
  done
  [ "$done_cfg" = 1 ] || { echo "fgt: no node reported itself primary" >&2; return 1; }
}

case "${1:-}" in
install)
  : "${FGT_VALUES:?}" "${FGT_RG_ID:?}" "${FGT_VERSION_LOCATOR:?}" "${FGT_TAGS:?}"
  # The CLI reads the file type from the extension, so the file must end in .json.
  d=$(mktemp -d); f="$d/values.json"; trap 'rm -rf "$d"' EXIT
  printf '%s' "$FGT_VALUES" > "$f"
  "$ic" target -r "$REGION" >/dev/null
  if [ -z "$(ws_id)" ]; then
  "$ic" catalog install --version-locator "$FGT_VERSION_LOCATOR" --override-values "$f" \
    --workspace-name "$WS_NAME" --workspace-region "$REGION" --workspace-rg-id "$FGT_RG_ID" \
    --workspace-tags "$FGT_TAGS" --wait false || exit 1
  fi
  sleep 15
  id=$(ws_id); [ -n "$id" ] || { echo "fgt: workspace $WS_NAME not found" >&2; exit 1; }
  st=$(wait_for "$id" 'ACTIVE|FAILED'); echo "fgt: workspace $id is $st"
  [ "$st" = ACTIVE ] || exit 1
  secure_key "$id" || { echo "fgt: could not mark the key secure" >&2; exit 1; }
  tidy
  ;;
configure)
  # The two pairs are in two regions and share one CLI target, so they take turns.
  lock="${IBMCLOUD_HOME:?}/.fgt-configure.lock"
  until mkdir "$lock" 2>/dev/null; do sleep 5; done
  trap 'rmdir "$lock"' EXIT
  "$ic" target -r "$REGION" >/dev/null; configure ;;
secure) "$ic" target -r "$REGION" >/dev/null; secure_key "$(ws_id)" ;;
tidy) : "${FGT_TAGS:?}"; "$ic" target -r "$REGION" >/dev/null; tidy ;;
destroy)
  "$ic" target -r "$REGION" >/dev/null
  id=$(ws_id); [ -n "$id" ] || { echo "fgt: no workspace, nothing to destroy"; exit 0; }
  "$ic" schematics destroy --id "$id" --force || exit 1
  sleep 15
  st=$(wait_for "$id" 'INACTIVE|FAILED'); echo "fgt: after destroy the workspace is $st"
  # Chapter 85 found a destroy that ends FAILED with the firewall still there. Do not hide it.
  [ "$st" = INACTIVE ] || { echo "fgt: destroy did not finish cleanly; delete the leftovers by ID (chapter 88, step 1)" >&2; exit 1; }
  "$ic" schematics workspace delete --id "$id" --force
  ;;
*) echo "usage: fgt.sh install|configure|destroy" >&2; exit 2;;
esac
