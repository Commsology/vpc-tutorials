# Connecting administrators with a client-to-site VPN
<!-- evidence: executed -->
<!-- style: v1 -->

Create a client-to-site VPN server in vpct-prod with a certificate from Secrets Manager, connect from a laptop with OpenVPN, and reach a private server.

This is chapter 72 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 7, Connecting VPCs and sites. It starts after chapter 71. Administrators reach `vpct-prod` over the internet through the bastion. This chapter gives them a VPN into the VPC instead.

By the end you can do six things:

- Make a certificate authority, a server certificate and a client certificate, with Secrets Manager or with Easy-RSA.
- Put the certificates in Secrets Manager and authorize the VPN service to read them.
- Create a VPN server with a client address pool and a route to `vpct-prod`.
- Download the client profile and connect with OpenVPN.
- Reach a private server by its private address.
- Say what the VPN does to the address a server sees.

![A laptop on the public network connects with OpenVPN to the VPN server vpct-prod-vpnserver in the subnet vpct-prod-vpn-z1 of the VPC vpct-prod. A VPN route delivers its traffic to a private server in the VPC. The certificates are in Secrets Manager, in the account-wide services row.](images/72/client-to-site-vpn.drawio.svg)

[Download the diagram](images/72/client-to-site-vpn.drawio.svg) to open and edit it in draw.io.

The diagram shows what this chapter builds. Grey labels were built in earlier chapters; bold labels are created here.

1. The certificates are the CA `vpct-ca`, the server certificate `vpn-server.vpct.internal` and the client certificate `client1.vpct.internal`, held in Secrets Manager.
2. An authorization lets the Client VPN for VPC service read `vpct-secrets` with the role SecretsReader.
3. The subnet `vpct-prod-vpn-z1` and the security group `vpct-prod-vpnserver-sg` are created for the VPN server.
4. The VPN server `vpct-prod-vpnserver` has the client pool 172.16.0.0/22.
5. The VPN route `vpct-prod-vpnserver-to-prod` delivers traffic for 10.20.0.0/16 into the VPC, so a client reaches a private server.

## Terms used in this tutorial

- **Client-to-site VPN server**: a VPC service that accepts OpenVPN connections from individual clients.
- **Client IP pool**: the range the server hands out to connected clients. Here `172.16.0.0/22`.
- **VPN route**: a rule on the server that says where traffic for a destination goes. The action `deliver` sends it into the VPC. The action `translate` also changes its source address.
- **Split tunnel**: a client setting that sends only the VPC's traffic through the VPN. Off by default.
- **Secrets Manager**: IBM's store for certificates. The VPN server reads its certificate from there.
- **Rotation**: Secrets Manager issues a new version of a certificate secret, with a new key and serial number, under the same secret ID.
- **Health state**: a field of the VPN server, `ok` or `faulted`, separate from its lifecycle state `stable`.

## Before you begin

- Chapter 51 done: the Secrets Manager instance `vpct-secrets`. If you deleted it, create it as chapter 51 does.
- Chapter 71 also creates a subnet named `vpct-prod-vpn-z1` with the range 10.20.3.0/24. Run the removal commands in chapter 71's "Next steps" before this chapter. If you keep that subnet, skip the subnet create in Step 3 and use it.
- A client with `openssl` and an OpenVPN client. Easy-RSA is needed only for Recipe B if you follow IBM's steps.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Certificates | CA `vpct-ca`, server `vpn-server.vpct.internal`, client `client1.vpct.internal` |
| Secret | `vpct-vpn-server-cert` in `vpct-secrets` |
| Authorization | Client VPN for VPC to `vpct-secrets`, SecretsReader |
| Security group | `vpct-prod-vpnserver-sg` |
| VPN server | `vpct-prod-vpnserver`, client pool `172.16.0.0/22` |
| VPN route | `vpct-prod-vpnserver-to-prod`, to `10.20.0.0/16` |

## What IBM says about the VPN server

- Authentication is by certificate, by user ID and passcode, or both. Certificates are managed through Secrets Manager.
- The client pool must not overlap any address prefix of the VPC, and must not overlap `127.0.0.0/8`, `161.26.0.0/16`, `166.8.0.0/14`, `169.254.0.0/16` or `224.0.0.0/4`. The prefix length is between /9 and /22.
- The VPN server can use up to two subnets, in different zones for high availability.
- The default port is 443 and the default protocol is UDP.
- If a packet matches no VPN route, the server drops it.
- An imported certificate that you update in Secrets Manager is not seen by the VPN server. Import it again with a different CRN and update the server.
- A server certificate needs the certificate, the private key and the intermediate certificate. A client certificate used for authentication needs the certificate and the intermediate certificate.

## Other options

How administrators reach private servers:

| Option | When to pick it | Notes |
|---|---|---|
| Client-to-site VPN (this chapter) | Many administrators, access to a whole VPC range | Certificates and a client |
| Bastion host (chapter 27) | A few servers | One SSH hop |
| Site-to-site VPN (chapter 71) | A site, not a person | Chapter 71 |

## Step 1: Make the certificates

The VPN server needs a server certificate, and a client certificate for each administrator, signed by a CA the server trusts. There are two recipes. Use the first. The second is IBM's own, and the right one if you already run Easy-RSA.

### Recipe A: Secrets Manager issues the certificates (recommended)

Secrets Manager can be the certificate authority. The keys stay in the service and it can renew the certificates. Build a root CA, an intermediate CA that the root signs, and a template. **Switch on `issuing_certificates_urls_encoded` and `crl_distribution_points_encoded` on both CAs.** Without them the VPN server refuses the certificate with `vpn_server_parent_ca_url_missing`. A template cannot be attached to the root CA directly (the error is `certificate authority ... couldn't be found for this template`), and a certificate cannot live longer than its CA:

```sh
ibmcloud secrets-manager config set service-url https://$SM_ID.us-east.secrets-manager.appdomain.cloud
ibmcloud secrets-manager configuration-create --configuration-prototype='{"config_type":"private_cert_configuration_root_ca","name":"vpct-root-ca","common_name":"vpct-ca","max_ttl":"720h","crl_disable":false,"crl_distribution_points_encoded":true,"issuing_certificates_urls_encoded":true}'
ibmcloud secrets-manager configuration-create --configuration-prototype='{"config_type":"private_cert_configuration_intermediate_ca","name":"vpct-intermediate-ca","common_name":"vpct-intermediate-ca","max_ttl":"700h","signing_method":"internal","issuer":"vpct-root-ca","crl_disable":false,"crl_distribution_points_encoded":true,"issuing_certificates_urls_encoded":true}'
ibmcloud secrets-manager configuration-action-create --name vpct-root-ca --config-type private_cert_configuration_root_ca --config-action-prototype '{"action_type":"private_cert_configuration_action_sign_intermediate","intermediate_certificate_authority":"vpct-intermediate-ca","common_name":"vpct-intermediate-ca","ttl":"650h"}'
ibmcloud secrets-manager configuration-create --configuration-prototype='{"config_type":"private_cert_configuration_template","name":"vpct-vpn-template","certificate_authority":"vpct-intermediate-ca","allowed_domains":["vpct.internal"],"allow_subdomains":true,"server_flag":true,"client_flag":true,"max_ttl":"600h","ttl":"600h"}'
```

```text
$ ibmcloud secrets-manager configuration-create --configuration-prototype='{"config_type":"private_cert_configuration_root_ca","name":"vpct-root-ca","common_name":"vpct-ca","max_ttl":"720h","crl_disable":false,"crl_distribution_points_encoded":true,"issuing_certificates_urls_encoded":true}'
Name                                vpct-root-ca
Crl Distribution Points Encoded     true
Status                              configured
Issuing Certificates Urls Encoded   true
$ ibmcloud secrets-manager configuration-create --configuration-prototype='{"config_type":"private_cert_configuration_intermediate_ca","name":"vpct-intermediate-ca","common_name":"vpct-intermediate-ca","max_ttl":"700h","signing_method":"internal","issuer":"vpct-root-ca","crl_disable":false,"crl_distribution_points_encoded":true,"issuing_certificates_urls_encoded":true}'
Name                                vpct-intermediate-ca
Crl Distribution Points Encoded     true
Status                              signing_required
Issuing Certificates Urls Encoded   true
$ ibmcloud secrets-manager configuration-action-create --name vpct-root-ca --config-type private_cert_configuration_root_ca --config-action-prototype '{"action_type":"private_cert_configuration_action_sign_intermediate","intermediate_certificate_authority":"vpct-intermediate-ca","common_name":"vpct-intermediate-ca","ttl":"650h"}'
{"action_type":"private_cert_configuration_action_sign_intermediate","common_name":"vpct-intermediate-ca","intermediate_certificate_authority":"vpct-intermediate-ca"}
$ ibmcloud secrets-manager configuration-create --configuration-prototype='{"config_type":"private_cert_configuration_template","name":"vpct-vpn-template","certificate_authority":"vpct-intermediate-ca","allowed_domains":["vpct.internal"],"allow_subdomains":true,"server_flag":true,"client_flag":true,"max_ttl":"600h","ttl":"600h"}'
Name                                 vpct-vpn-template
Server Flag                          true
Client Flag                          true
$ ibmcloud secrets-manager configurations --output json | jq -c ".configurations[] | {name, status}"
{"name":"vpct-intermediate-ca","status":"configured"}
{"name":"vpct-root-ca","status":"configured"}
{"name":"vpct-vpn-template","status":null}
```
<!-- ev: out1 -->

Issue the server and the client certificate from the template:

```sh
ibmcloud secrets-manager secret-create --secret-prototype='{"name":"vpct-vpn-server-cert-sm","secret_type":"private_cert","certificate_template":"vpct-vpn-template","common_name":"vpn-server.vpct.internal","ttl":"500h","rotation":{"auto_rotate":false}}'
ibmcloud secrets-manager secret-create --secret-prototype='{"name":"vpct-vpn-client1-cert","secret_type":"private_cert","certificate_template":"vpct-vpn-template","common_name":"client1.vpct.internal","ttl":"500h","rotation":{"auto_rotate":false}}'
```

```text
$ ibmcloud secrets-manager secret-create --secret-prototype='{"name":"vpct-vpn-server-cert-sm","secret_type":"private_cert","certificate_template":"vpct-vpn-template","common_name":"vpn-server.vpct.internal","ttl":"500h","rotation":{"auto_rotate":false}}'
{"name":"vpct-vpn-server-cert-sm","id":"00000170-0000-4000-8000-000000000170","secret_type":"private_cert","common_name":"vpn-server.vpct.internal","state_description":"active","expiration_date":"2026-11-21T08:48:46.000Z"}
$ ibmcloud secrets-manager secret-create --secret-prototype='{"name":"vpct-vpn-client1-cert","secret_type":"private_cert","certificate_template":"vpct-vpn-template","common_name":"client1.vpct.internal","ttl":"500h","rotation":{"auto_rotate":false}}'
{"name":"vpct-vpn-client1-cert","id":"00000171-0000-4000-8000-000000000171","secret_type":"private_cert","common_name":"client1.vpct.internal","state_description":"active","expiration_date":"2026-11-21T08:48:48.000Z"}
```
<!-- ev: out2 -->

The VPN server also needs a client CA, the CA it trusts for client certificates. **Use the secret of a client certificate, here `vpct-vpn-client1-cert`, as the client CA.** The server then reads the revocation list that the CA publishes, and refuses a certificate that is revoked. Use a certificate that you will not revoke; chapter 67 revokes a different one. <!-- ev: client-ca-private -->

`intermediate-ca.crt` is the `issuing_ca` field of a client certificate secret. The client keeps its own certificate, its key and the intermediate CA certificate. Take them from the client secret's `certificate`, `private_key` and `issuing_ca` fields.

### Recipe B: Easy-RSA, or openssl

IBM's steps clone OpenVPN Easy-RSA and run `easyrsa build-ca`, `build-server-full` and `build-client-full`. The steps on this page make the same three certificates with `openssl` instead (a CA, then a server and a client certificate with the usual extended key usages and a subject alternative name for the server). The server certificate, its key and the CA are then imported as one secret. A client CA secret imported from the root alone fails with `Can not get the mandatory property 'intermediate'`, so import the intermediate CA with the root as its intermediate. With your own CA the VPN server does not read a revocation list from the CA, so revoking a certificate needs a CRL uploaded to the server; chapter 67 shows how:

```text
$ openssl x509 -in ca.crt -noout -subject -enddate     (and the same for the server and client certificates)
ca.crt: subject=CN=vpct-ca notAfter=Nov 30 12:34:43 2026 GMT
vpn-server.crt: subject=CN=vpn-server.vpct.internal notAfter=Nov 30 12:34:43 2026 GMT
client1.crt: subject=CN=client1.vpct.internal notAfter=Nov 30 12:34:43 2026 GMT
```

The commands use no passphrase on the keys, so keep them in a folder only you can read, and delete them in the clean-up.

## Step 2: Import the server certificate and authorize the VPN service

With Recipe A the server certificate is already a secret and you skip the import. With Recipe B, import the certificate, its key and the CA:

```sh
ibmcloud secrets-manager secret-create --secret-name vpct-vpn-server-cert --secret-type imported_cert --imported-cert-certificate "${certificate}" --imported-cert-private-key "${private_key}" --imported-cert-intermediate "${intermediate}"
```

```text
$ ibmcloud secrets-manager secret-create --secret-name vpct-vpn-server-cert --secret-type imported_cert --imported-cert-certificate "${certificate}" --imported-cert-private-key "${private_key}" --imported-cert-intermediate "${intermediate}"
ID                      00000172-0000-4000-8000-000000000172
crn:v1:bluemix:public:secrets-manager:us-east:a/<redacted>:000000f2-0000-4000-8000-0000000000f2:secret:00000172-0000-4000-8000-000000000172
```
<!-- ev: out4 -->

Let the VPN service read the secrets. Look at the existing authorizations first, because other teams share the account. The account already held two that let any VPN server read from Secrets Manager, so a scoped one proves nothing here. It is still the safe one to keep:

```sh
ibmcloud iam authorization-policies --output json | jq -c '.[] | select(.resources[0].attributes[]?.value=="secrets-manager") | {id, roles: [.roles[].display_name]}'
ibmcloud iam authorization-policy-create is secrets-manager SecretsReader --source-resource-type vpn-server --target-service-instance-id $SM_ID
```

```text
$ ibmcloud iam authorization-policy-create is secrets-manager SecretsReader --source-resource-type vpn-server --target-service-instance-id $SM_ID
Creating authorization policy
OK
Authorization policy 00000173-0000-4000-8000-000000000173 was created.

ID:                        00000173-0000-4000-8000-000000000173
Source service name:       is
Source service instance:   All instances
Source resource type:      vpn-server
Target service name:       secrets-manager
Target service instance:   000000f2-0000-4000-8000-0000000000f2
Roles:                     SecretsReader
```
<!-- ev: out5 -->

## Step 3: Make the security group and the server

The VPN server's group allows UDP 443 in, and everything out. A new group allows nothing out:

```sh
ibmcloud is subnet-create vpct-prod-vpn-z1 vpct-prod --ipv4-cidr-block 10.20.3.0/24 --resource-group-name vpct-lab
ibmcloud is security-group-create vpct-prod-vpnserver-sg vpct-prod --resource-group-name vpct-lab
ibmcloud is security-group-rule-add vpct-prod-vpnserver-sg inbound udp --port-min 443 --port-max 443 --remote 0.0.0.0/0 --name vpnserver-udp443-in --vpc vpct-prod
ibmcloud is security-group-rule-add vpct-prod-vpnserver-sg outbound all --remote 0.0.0.0/0 --name vpnserver-all-out --vpc vpct-prod
ibmcloud is vpn-server-create --name vpct-prod-vpnserver --vpc vpct-prod --subnet vpct-prod-vpn-z1 \
  --client-ip-pool 172.16.0.0/22 --cert <server-secret-crn> --client-auth-methods certificate \
  --client-ca <client-ca-secret-crn> --sg vpct-prod-vpnserver-sg --resource-group-name vpct-lab
```

```text
$ ibmcloud is vpn-server-create --name vpct-prod-vpnserver --vpc vpct-prod --subnet vpct-prod-vpn-z1 --client-ip-pool 172.16.0.0/22 --cert <secret-crn> --client-auth-methods certificate --client-ca <secret-crn> --sg vpct-prod-vpnserver-sg --resource-group-name vpct-lab
Creating VPN server vpct-prod-vpnserver in resource group vpct-lab

ID                           r014-00000174-0000-4000-8000-000000000174
Name                         vpct-prod-vpnserver
CRN                          crn:v1:bluemix:public:is:us-east:a/<redacted>::vpn-server:r014-00000174-0000-4000-8000-000000000174
Status                       pending
Protocol                     udp
Host name                    <id>.us-east.vpn-server.appdomain.cloud
Port                         443
Subnets                      ID                                          Name
                             0757-00000175-0000-4000-8000-000000000175   vpct-prod-vpn-z1

VPC                          ID                                          Name
                             r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Certificate                  crn:v1:bluemix:public:secrets-manager:us-east:a/<redacted>:000000f2-0000-4000-8000-0000000000f2:secret:00000172-0000-4000-8000-000000000172
Client IP pool               172.16.0.0/22
Client authentication        Method        Identity provider   Client CA
                             certificate   -                   crn:v1:bluemix:public:secrets-manager:us-east:a/<redacted>:000000f2-0000-4000-8000-0000000000f2:secret:00000172-0000-4000-8000-000000000172

Client auto delete           true
Client auto delete timeout   1
Client idle timeout          600
Client DNS IPs
Enable split tunneling       false
Health state                 inapplicable
Security groups              ID                                          Name
                             r014-00000176-0000-4000-8000-000000000176   vpct-prod-vpnserver-sg

Resource group               vpct-lab
```
<!-- ev: out6 -->

The server was `stable` and healthy about 100 seconds after the create. `--client-ca` takes a secret of its own, the client CA from Step 1; it is not the server certificate. With Recipe A, point the server at the new secrets instead, with `vpn-server-update` and the same options plus `--client-auth-methods certificate`:

```sh
ibmcloud is vpn-server-update vpct-prod-vpnserver --vpc vpct-prod --cert <server-secret-crn> --client-auth-methods certificate --client-ca <client-cert-secret-crn>
```

```text
$ ibmcloud is vpn-server-update vpct-prod-vpnserver --vpc vpct-prod --cert $SERVER_CERT_CRN --client-auth-methods certificate --client-ca $CLIENT_CA_CRN
Name                         vpct-prod-vpnserver
Status                       updating
```
<!-- ev: out7 -->

The inbound rule is open to the internet on UDP 443.

The pool `172.16.0.0/22` is the one in the address plan. It does not overlap any VPC range.

## Step 4: Add the route

```sh
ibmcloud is vpn-server-route-create vpct-prod-vpnserver --vpc vpct-prod --destination 10.20.0.0/16 --action deliver --name vpct-prod-vpnserver-to-prod
```

```text
$ ibmcloud is vpn-server-route-create vpct-prod-vpnserver --vpc vpct-prod --destination 10.20.0.0/16 --action deliver --name vpct-prod-vpnserver-to-prod
Name               vpct-prod-vpnserver-to-prod
Action             deliver
Destination        10.20.0.0/16
Lifecycle reason   -
Lifecycle state    pending
```
<!-- ev: out8 -->

The default routing table of `vpct-prod` already accepted routes from `vpn_server` in this lab, so the replies to the pool found their way back. Check `accept_routes_from` on the table in your VPC. IBM says traffic that matches no route is dropped, so only `10.20.0.0/16` is reachable.

## Step 5: Connect

Turn on the split tunnel so the client sends only the VPC's traffic through the VPN. Without it the client's default route goes into the tunnel, and an SSH session to the client itself is lost:

```sh
ibmcloud is vpn-server-update vpct-prod-vpnserver --vpc vpct-prod --enable-split-tunnel true
ibmcloud is vpn-server-client-configuration vpct-prod-vpnserver --vpc vpct-prod --file vpct.ovpn
```

```text
$ ibmcloud is vpn-server-update vpct-prod-vpnserver --vpc vpct-prod --enable-split-tunnel true
Name                         vpct-prod-vpnserver
Status                       updating
$ ibmcloud is vpn-server-client-configuration vpct-prod-vpnserver --vpc vpct-prod --file vpct.ovpn
Getting OpenVPN client configuration for VPN server vpct-prod-vpnserver
OpenVPN client configuration was saved to run/r72/vpct.ovpn
$ grep -vE "^(#|;|$)" vpct.ovpn
client
dev tun
proto udp
port 443
remote <id>.us-east.vpn-server.appdomain.cloud
resolv-retry infinite
remote-cert-tls server
nobind
auth SHA256
cipher AES-256-GCM
verb 3
<ca>
<the CA certificate, included by the server>
</ca>
reneg-sec 0
```
<!-- ev: out9 -->

Add the client certificate and key to the profile, each in its own section. **The downloaded file does not end with a newline**, so add one first, or OpenVPN reads `0<cert>` and stops with `Cannot parse argument '0<cert>' as non-negative integer`:

```sh
{ cat vpct.ovpn; echo; echo "<cert>"; cat client1.crt <intermediate-ca.crt>; echo "</cert>"; echo "<key>"; cat client1.key; echo "</key>"; } > client.ovpn
```

The run used a lab server as the client instead of a laptop, so nothing on a personal machine changed. The client's group needs UDP 443 out; before that the log stopped after `UDPv4 link remote` with no reply:

```text
$ sudo apt-get install -y openvpn   (on vpct-onprem-dns-z1-01, which stands in for the laptop)
Setting up openvpn (2.7.0-1ubuntu1.4) ...
OpenVPN 2.7.0 x86_64-pc-linux-gnu [SSL (OpenSSL)] [LZO] [LZ4] [EPOLL] [PKCS11] [MH/PKTINFO] [AEAD] [DCO]
$ ibmcloud is security-group-rule-add vpct-onprem-servers-sg outbound udp --port-min 443 --port-max 443 --remote 0.0.0.0/0 --name onprem-vpn-udp443-out --vpc vpct-onprem   (the client's group allows nothing out by default)
Direction              outbound
Protocol               udp
Name                   onprem-vpn-udp443-out
```

Start OpenVPN and check the tunnel. With Recipe B:

```text
$ sudo openvpn --config /tmp/client.ovpn --daemon --log /tmp/ovpn.log; ip -4 addr show tun0
3: tun0    inet 172.16.0.130/25 brd 172.16.0.255 scope global tun0\       valid_lft forever preferred_lft forever
---
10.20.0.0/16 via 172.16.0.129 dev tun0 metric 200 
172.16.0.0/22 via 172.16.0.129 dev tun0 metric 200 
172.16.0.128/25 dev tun0 proto kernel scope link src 172.16.0.130 
---
2026-10-31 12:41:24 PUSH: Received control message: 'PUSH_REPLY,explicit-exit-notify,inactive 600,route 172.16.0.0 255.255.252.0,route 10.20.0.0 255.255.0.0,route-gateway 172.16.0.129,topology subnet,ping 10,ping-restart 120,ifconfig 172.16.0.130 255.255.255.128,peer-id 0,cipher AES-256-GCM,protocol
2026-10-31 12:41:24 Initialization Sequence Completed
```

And with the certificate from Recipe A:

```text
$ sudo pkill openvpn; sudo openvpn --config /tmp/client2.ovpn --daemon --log /tmp/ovpn2.log; ip -4 addr show tun0   (the profile now holds the client certificate and key from Secrets Manager)
6: tun0    inet 172.16.0.2/25 brd 172.16.0.127 scope global tun0\       valid_lft forever preferred_lft forever
2026-10-31 12:50:19 Initialization Sequence Completed
Connection to 10.20.0.29 22 port [tcp/ssh] succeeded!
```

Check the address and reach a private server. The security group and the network ACL of the target have to allow the pool, in both directions:

```sh
ibmcloud is security-group-rule-add <target-group> inbound tcp --port-min 22 --port-max 22 --remote 172.16.0.0/22 --name <target>-ssh-from-vpnpool --vpc vpct-prod
ibmcloud is network-acl-rule-add <target-acl> allow inbound tcp 172.16.0.0/22 10.20.0.0/16 --destination-port-min 22 --destination-port-max 22 --name allow-vpnpool-ssh-in --before-rule-id <deny-all-in-id> --vpc vpct-prod
ibmcloud is network-acl-rule-add <target-acl> allow outbound tcp 10.20.0.0/16 172.16.0.0/22 --source-port-min 22 --source-port-max 22 --name allow-vpnpool-ssh-replies-out --before-rule-id <deny-all-out-id> --vpc vpct-prod
ssh ubuntu@<target-address> 'echo $SSH_CONNECTION; hostname'
```

```text
$ ssh ubuntu@$PROD_IP 'who am i; echo $SSH_CONNECTION'   (from the client over the tunnel; the client's own key is used)
Connection to 10.20.0.29 22 port [tcp/ssh] succeeded!
10.20.0.29 via 172.16.0.129 dev tun0 src 172.16.0.130 uid 1000 
```
<!-- ev: out10 -->

The target saw the client's pool address, `172.16.0.130`, as the source. The route action `deliver` does not change it; `translate` would.

## What can go wrong

- The client connects and nothing passes. The route is missing, the routing table does not accept the pool's routes, or a security group or ACL denies it. A network ACL needs a rule for each direction.
- The VPN server rejects the certificate. The CAs do not encode their issuing URLs, or the client CA secret has no `intermediate`.
- The server certificate changed in Secrets Manager. The VPN server does not see it; import it again and update the server.
- The `translate` action hides the client's address. A server then sees the address of the VPN server's VPC, not the pool. Security groups must allow that address.

## What happens when the client CA secret expires, is rotated or is revoked

The client CA secret of Step 1 is a client certificate that Secrets Manager issued. It has its own expiry date, can be rotated, and can be revoked. A VPN server whose client CA is a secret like this one was tested with each event. In none of the three were clients locked out or revoked clients let in. In every case a client with a good certificate connected, a client with a revoked certificate was refused, and the server stayed `stable` with health state `ok` and no error. A session that was open when the event happened stayed open.

- **Expiry.** The secret was issued with a `ttl` of 25 minutes. After its expiry date, Secrets Manager changed the secret's state from `active` to `destroyed` within five minutes, and the secret then returned no certificate and no private key. The server went on accepting good certificates. Two commands that name the secret behaved differently. `vpn-server-create` with the expired secret as `--client-ca` was refused with `vpn_server_certificate_expired`. `vpn-server-update` of the existing server (an unrelated option) was accepted, and the server then showed health state `faulted` with no reason for up to 34 seconds before it returned to `ok`. A good certificate connected while the state was `faulted`.
- **Rotation.** This command rotates the secret:

  ```sh
  ibmcloud secrets-manager secret-version-create --secret-id <client-ca-secret-id> --secret-version-prototype='{}'
  ```

  The secret kept its ID and CRN and gained a second version with a new serial number and a new expiry date. The server's `client_ca` did not change. The certificates of the old and the new version, and a certificate issued after the rotation, all connected as client certificates. A certificate issued after the rotation and revoked afterwards was refused within 63 seconds.
- **Revocation.** `secret-action-create --secret-action-type private_cert_action_revoke_certificate` on the client CA secret changed its state to `deactivated`. Clients with other certificates from the same template, issued before or after, still connected. The revoked certificate of the secret itself, used as a client certificate, was refused within 26 seconds, as any revoked client certificate is. The VPN service accepted the revoked secret as `--client-ca` when a server was created and when one was updated.

In these runs the validity of the client CA secret did not change which client certificates the server accepted. The runs did not show whether a restart of the server by IBM, long after the secret expired, would still work.

To replace the client CA secret, issue another client certificate secret from the template and point the server at it. The server was `stable` with health state `ok` 17 to 19 seconds after the command, and the clients of the server were not refused. After one of the two updates, a session that was open on the server was reset by the server and reconnected by itself:

```sh
ibmcloud is vpn-server-update vpct-prod-vpnserver --vpc vpct-prod --client-auth-methods certificate --client-ca <new-client-ca-secret-crn>
```
<!-- ev: client-ca-lifecycle -->

## Next steps

Chapter 73 joins the VPCs with a Transit Gateway. To remove what this chapter made, delete the VPN server, its group and subnet, the secrets and configurations (the template first, then the intermediate CA, then the root), the authorization, the two network ACL rules, and the local certificate files:

```sh
ibmcloud is vpn-server-delete vpct-prod-vpnserver -f
ibmcloud is security-group-delete vpct-prod-vpnserver-sg --vpc vpct-prod -f
ibmcloud is subnet-delete vpct-prod-vpn-z1 --vpc vpct-prod -f
ibmcloud secrets-manager secret-delete --id <secret-id> -f
ibmcloud secrets-manager configuration-delete --name vpct-vpn-template -f
ibmcloud secrets-manager configuration-delete --name vpct-intermediate-ca -f
ibmcloud secrets-manager configuration-delete --name vpct-root-ca -f
ibmcloud iam authorization-policy-delete <policy-id> -f
```

```text
$ ibmcloud is vpn-server-delete vpct-prod-vpnserver -f
Deletion request for VPN server vpct-prod-vpnserver has been accepted.
(gone after 41s)
$ ibmcloud is security-group-delete vpct-prod-vpnserver-sg --vpc vpct-prod -f
Security group vpct-prod-vpnserver-sg is deleted.
$ ibmcloud is subnet-delete vpct-prod-vpn-z1 --vpc vpct-prod -f
Subnet vpct-prod-vpn-z1 is deleted.
$ ibmcloud secrets-manager secret-delete --id <vpct-vpn-server-cert> -f
OK
$ ibmcloud secrets-manager secret-delete --id <vpct-vpn-server-cert-sm> -f
OK
$ ibmcloud secrets-manager secret-delete --id <vpct-vpn-client1-cert> -f
OK
$ ibmcloud secrets-manager secret-delete --id <vpct-vpn-client-ca> -f
OK
$ ibmcloud secrets-manager configuration-delete --name vpct-vpn-template -f
OK
$ ibmcloud secrets-manager configuration-delete --name vpct-intermediate-ca -f
OK
$ ibmcloud secrets-manager configuration-delete --name vpct-root-ca -f
OK
$ ibmcloud iam authorization-policy-delete 00000173-0000-4000-8000-000000000173 -f
Authorization policy 00000173-0000-4000-8000-000000000173 is deleted successfully
```
<!-- ev: out11 -->

The VPN server was gone after 41 seconds.

## Where these come from

- [Setting up client-to-site authentication](https://cloud.ibm.com/docs/vpc?topic=vpc-client-to-site-authentication): the authorization, Easy-RSA, the import, the certificate rules.
- [Configuring route propagation for VPN servers](https://cloud.ibm.com/docs/vpc?topic=vpc-vpn-client-to-site-route-propagation): the pool and the routing table setting (title and description only).
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `vpn-server-create`, `vpn-server-route-create`, `vpn-server-client-configuration`.
