# Revoking client certificates on VPN servers and ALBs
<!-- evidence: executed -->
<!-- style: v1 -->

Revoke a client certificate, check that a VPN server and an application load balancer (ALB) refuse it, and learn the set-up mistakes that let it in.

This is chapter 67 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 6, Private access and security. It reads ahead: the VPN server comes from chapter 72 and the load balancer from chapters 50 and 51. A revoked certificate is one that its CA has withdrawn before it expired, for example because a laptop was lost. Two VPC services check client certificates, and each needs the revocation list set up in its own way.

By the end you can do six things:

- Build a VPN server that refuses a revoked certificate within two minutes, using a Secrets Manager private CA.
- Say what happens to a VPN session that was already connected when the certificate was revoked.
- Give a VPN server that uses your own CA a revocation list, replace it and remove it.
- Give a load balancer listener a revocation list and know what an update does to open connections.
- Name the set-up mistakes that let a revoked certificate in, or lock every client out, and the symptom of each.
- Say what happens to a VPN server and its clients when the secret that names its client CA expires, is rotated or is revoked.

![Two client certificates, vpct-vpn-good-cert and vpct-vpn-revoked-cert, in the account-wide services row. A client with each certificate connects to the VPN server vpct-prod-vpnserver-rev in the VPC vpct-prod. The revoked certificate is refused by the VPN server and by the HTTPS listener on port 8445 of the load balancer vpct-prod-web-alb.](images/67/revoked-certificate.drawio.svg)

[Download the diagram](images/67/revoked-certificate.drawio.svg) to open and edit it in draw.io.

The diagram shows what this chapter builds. Grey labels were built in earlier chapters; bold labels are created here.

1. Two client certificates come from the Secrets Manager private CA: `vpct-vpn-good-cert`, which stays valid, and `vpct-vpn-revoked-cert`, which is revoked in Step 4.
2. The VPN server `vpct-prod-vpnserver-rev` has the client pool 172.16.4.0/22. Its client CA is a Secrets Manager private certificate secret.
3. An HTTPS listener on port 8445 of the load balancer `vpct-prod-web-alb` holds a CRL.
4. The dashed arrows show that both services refuse the revoked certificate.

## Terms used in this tutorial

- **Revoked certificate**: a certificate that its CA marked as no longer valid before its expiry date.
- **CRL**: certificate revocation list. A file signed by a CA that lists the serial numbers of the certificates it revoked, with a date after which the list itself is out of date (its next-update date).
- **CRL distribution point**: a web address written into a certificate that says where the CA's CRL is published.
- **Client CA**: the CA that a service trusts to sign client certificates. The VPN server and the load balancer each take it as a Secrets Manager secret.
- **mTLS**: mutual TLS. The client proves its identity with a certificate, as the server does.
- **Existing session**: a connection that was open before the certificate was revoked.

## Before you begin

- Chapter 72 done up to Step 4, and its OpenVPN client from Step 5: the Secrets Manager private CA and template (`vpct-vpn-template`), the security group `vpct-prod-vpnserver-sg` and the subnet `vpct-prod-vpn-z1`. Step 1 of this chapter makes the client certificates again.
- For Step 7, chapters 50 and 51: the load balancer `vpct-prod-web-alb` with the pool `vpct-prod-web-pool`, a server certificate for it and the authorization that lets load balancers read Secrets Manager.
- A client with OpenVPN, `curl` and `openssl`.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Client certificates | `vpct-vpn-good-cert` (stays valid), `vpct-vpn-revoked-cert` (revoked in Step 4) |
| VPN server | `vpct-prod-vpnserver-rev`, client pool `172.16.4.0/22` |
| Load balancer listener | HTTPS on port 8445 of `vpct-prod-web-alb` |

## What IBM says about revocation

- With a Secrets Manager private CA, IBM says to turn on both CRL building and CRL distribution points, and says: "A revoked certificate is no longer trusted by the applications after one hour".
- For the VPN server IBM says: "The CA CRL works only if you don't upload a certificate revocation list when you create a VPN server".
- For a load balancer listener the CRL is optional PEM text, and IBM says: "The load balancer applies the new CRL immediately for subsequent connections". IBM's page does not say whether the load balancer reads the CRL distribution point of a certificate.

Both pages are listed at the end. The steps that follow show what each service did.

## Step 1: Make two client certificates

The CA, the intermediate CA and the template are the ones from chapter 72, Step 1, Recipe A. Both CAs need `crl_disable` set to `false` and `crl_distribution_points_encoded` and `issuing_certificates_urls_encoded` set to `true`, as that recipe sets them. A CA built without the distribution points writes no CRL address into its certificates, and nothing can refuse them (see the mistakes section).

Issue one certificate that stays valid and one that you will revoke:

```sh
ibmcloud secrets-manager secret-create --secret-prototype='{"name":"vpct-vpn-good-cert","secret_type":"private_cert","certificate_template":"vpct-vpn-template","common_name":"good.vpct.internal","ttl":"500h","rotation":{"auto_rotate":false}}'
ibmcloud secrets-manager secret-create --secret-prototype='{"name":"vpct-vpn-revoked-cert","secret_type":"private_cert","certificate_template":"vpct-vpn-template","common_name":"revoked.vpct.internal","ttl":"500h","rotation":{"auto_rotate":false}}'
```

Each command returns the secret's ID. Build one OpenVPN profile for each certificate as chapter 72, Step 5 does, with the certificate, its key and the intermediate CA certificate in the `<cert>` and `<key>` sections.

## Step 2: Create the VPN server with a private certificate as the client CA

**The client CA of the VPN server must be a Secrets Manager private certificate secret**, here the secret of the certificate that stays valid. With an imported CA secret as the client CA, the server never used the CRL that Secrets Manager publishes.

```sh
ibmcloud is vpn-server-create --name vpct-prod-vpnserver-rev --vpc vpct-prod --subnet vpct-prod-vpn-z1 --client-ip-pool 172.16.4.0/22 --cert <server-cert-crn> --client-auth-methods certificate --client-ca <crn-of-the-vpct-vpn-good-cert-secret> --sg vpct-prod-vpnserver-sg --enable-split-tunnel true --resource-group-name vpct-lab
```

Upload no CRL here. The server became `stable` about 100 seconds after the create. <!-- ev: vpn-create -->
Add the route to `vpct-prod` as chapter 72, Step 4 does.

## Step 3: Connect with both certificates

Connect once with each profile before revoking anything, so that a later refusal is the revocation and not a faulty profile:

```sh
sudo openvpn --config <profile>.ovpn --verb 4
```

A connection succeeded when the log shows `Initialization Sequence Completed` and a ping to the tunnel gateway answers. A probe script that ran this command printed one line per attempt:

```text
RESULT good: CONNECTED after 1s (15:46:13Z)
[15:49:26Z] revoked-cert: CONNECTED
```
<!-- ev: vpn-connect -->

## Step 4: Revoke a certificate

Revoke the secret `vpct-vpn-revoked-cert` with a secret action:

```sh
ibmcloud secrets-manager secret-action-create --id <vpct-vpn-revoked-cert-id> --secret-action-type private_cert_action_revoke_certificate
```

```text
Action Type               private_cert_action_revoke_certificate
Revocation Time Seconds   1794584968
```
<!-- ev: vpn-revoke -->

The CA rebuilt and published its CRL within 6 seconds. You do not rotate anything. <!-- ev: vpn-crl -->

## Step 5: Check that the revoked certificate is refused

Connect with the revoked certificate's profile every few seconds, and with the good profile once. In two runs the revoked certificate was refused within 100 seconds of the revocation, and the good certificate connected throughout. The probe printed the time at which each attempt ended, and a refused attempt takes about 40 seconds to fail:

```text
[15:49:26Z] revoked-cert: CONNECTED
[15:50:45Z] revoked-cert: TIMEOUT
```
<!-- ev: vpn-refused -->

The refused attempt began 38 seconds after the revocation. IBM's page says an hour. With this set-up, refusal took under two minutes.

**The server never says no.** It stops answering, and the client gives up after 60 seconds:

```text
TLS Error: TLS key negotiation failed to occur within 60 seconds (check your network connectivity)
TLS Error: TLS handshake failed
```
<!-- ev: vpn-refusal-log -->

The first line also appeared when the CRL was out of date, so it alone does not say which cause it is. No server-side log of the VPN server was available.

### What happens to a session that is already connected

A session that was open when the certificate was revoked stayed up. One session was still passing traffic almost 30 minutes after its certificate was revoked, with no packet loss. On another server, a session whose certificate was added to an uploaded CRL kept passing traffic until its TLS keys ran out: the server stopped answering the key renegotiation 60 minutes before the session ended, and the session ended 75 minutes after the CRL was applied. <!-- ev: vpn-sessions -->

No way to end such a session was run. Deleting the VPN client and changing the server were not tried.

## Step 6: Give a VPN server that uses your own CA a revocation list

A CA that you run yourself, for example with `openssl` as in chapter 72, Recipe B, has no CRL distribution point that Secrets Manager serves. A VPN server whose client CA secret holds your own CA therefore never reads a list from the CA. You give the server the list yourself: make a CA that can write a list, revoke the certificate in that CA, write the list and upload it to the server.

**Make a CA that can write a list.** `openssl ca` keeps a database of the certificates it issued in the file `index.txt`, takes the number of the next certificate from `serial` and the number of the next list from `crlnumber`. Make those three files and a folder for issued certificates:

```sh
mkdir newcerts
: > index.txt
echo 1000 > serial
echo 1000 > crlnumber
```

Write the configuration file `ca.cnf`. `database`, `new_certs_dir`, `serial` and `crlnumber` name the files and the folder made by the commands before this file, `certificate` and `private_key` name the CA that signs, and `default_crl_days` sets the next-update date of each list to 7 days after it is written. The section `client_ext` marks a certificate as one that identifies a client:

```text
[ca]
default_ca = own_ca

[own_ca]
dir               = .
database          = $dir/index.txt
new_certs_dir     = $dir/newcerts
serial            = $dir/serial
crlnumber         = $dir/crlnumber
certificate       = $dir/ca.crt
private_key       = $dir/ca.key
default_md        = sha256
default_days      = 30
default_crl_days  = 7
policy            = policy_any
copy_extensions   = none

[policy_any]
commonName = supplied

[client_ext]
basicConstraints = CA:FALSE
keyUsage         = digitalSignature
extendedKeyUsage = clientAuth
```

Make the CA, a certificate that stays valid and a certificate that you will revoke. The first command makes a self-signed CA certificate (`ca.crt`) and its key (`ca.key`) with the key usages that let it sign certificates and lists. The loop makes a key and a certificate request for each client, and `openssl ca` signs each request and records it in `index.txt`:

```sh
openssl req -x509 -newkey rsa:2048 -nodes -keyout ca.key -out ca.crt -days 30 -subj "/CN=vpct-own-ca" -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign"
for n in good revoked; do
  openssl req -new -newkey rsa:2048 -nodes -keyout $n.key -out $n.csr -subj "/CN=$n.vpct.internal"
  openssl ca -config ca.cnf -batch -in $n.csr -out $n.crt -extensions client_ext -notext
done
```

**Make the client CA secret and the VPN server.** A secret that holds the root CA certificate alone is refused when the VPN server is created, with `Can not get the mandatory property 'intermediate' in the certificate instance`. Import the CA certificate as the certificate and again as its intermediate:

```sh
ibmcloud secrets-manager secret-create --secret-name vpct-own-vpn-client-ca --secret-type imported_cert --imported-cert-certificate "$(cat ca.crt)" --imported-cert-intermediate "$(cat ca.crt)"
```

Create the VPN server as in Step 2, with this secret's CRN as `--client-ca`, and no CRL. Build a profile for `good` and one for `revoked` as chapter 72, Step 5 does, with `good.crt` and `good.key`, or `revoked.crt` and `revoked.key`. Both certificates connect, because no list names either.

**Revoke the certificate and write the list.** `openssl ca -revoke` marks the certificate's serial number as revoked in `index.txt`. `openssl ca -gencrl` writes a signed list of the revoked serial numbers. `openssl crl` prints the list's issuer, the date it was written, its next-update date and its number:

```sh
openssl ca -config ca.cnf -revoke revoked.crt
openssl ca -config ca.cnf -gencrl -out crl.pem
openssl crl -in crl.pem -noout -issuer -lastupdate -nextupdate -crlnumber
openssl crl -in crl.pem -noout -text | grep -A2 "Revoked Certificates"
```

```text
Using configuration from ca.cnf
Revoking Certificate 1001.
Database updated
Using configuration from ca.cnf
issuer=CN = vpct-own-ca
lastUpdate=Nov 13 18:28:40 2026 GMT
nextUpdate=Nov 20 18:28:40 2026 GMT
crlNumber=0x1000
Revoked Certificates:
    Serial Number: 1001
        Revocation Date: Nov 13 18:28:40 2026 GMT
```
<!-- ev: own-crl-commands -->

After the next-update date the VPN server refuses every client, so write a new list with `openssl ca -config ca.cnf -gencrl -out crl.pem` before then and upload it again.

**Upload the list.** Use the CLI. **Give `--client-ca` as well.** Without it the CLI returns success and stores nothing:

```sh
ibmcloud is vpn-server-update <server> --vpc vpct-prod --client-auth-methods certificate --client-ca <client-ca-crn> --client-crl @crl.pem
```

The server is then `stable` and the REST API shows that it holds a CRL. With this command, the revoked certificate connected at an attempt that began 26 seconds after the command and was refused at an attempt that began 36 seconds after it, and the good certificate connected throughout. <!-- ev: own-vpn-crl-result -->

The same command without `--client-ca` also ends with `Status stable` and exit code 0, but the REST API shows no CRL:

```text
Status                       stable
{"lifecycle_state":"stable","auth":{"method":"certificate","has_crl":false,"has_ca":true}}
```
<!-- ev: own-ca-trap -->

The CLI has no option that removes a CRL. `--client-crl ""` and `--client-crl -` were accepted and changed nothing. Use the REST API for that. A PATCH to the server's `href` needs an `If-Match` header that holds the `ETag` of a GET of the server; without it the API answers `vpn_server_if_match_header_missed`. This body removes the CRL:

```json
{"client_authentication":[{"method":"certificate","client_ca":{"crn":"<client-ca-crn>"},"crl":null}]}
```

```text
{"lifecycle_state":"updating","auth":{"method":"certificate","has_crl":false,"crl_len":0},"errors":null}
```
<!-- ev: own-ca-remove -->

Leaving `crl` out of the body did not remove it. These times were measured on a server with its own CA:

- A new CRL that listed the certificate refused it within 74 seconds of the REST update.
- After the CRL was removed, the revoked certificate connected again within 23 seconds.
- Two sessions of revoked certificates were cut within 19 seconds of the CRL being applied. A session of a good certificate stayed up. This differs from the Secrets Manager CA servers in Step 5, and the reason is not known.

<!-- ev: own-ca-timing -->

## Step 7: Give a load balancer listener a revocation list

The load balancer does not read the CRL distribution point. With a Secrets Manager CA and no CRL on the listener, the revoked certificate was accepted for the whole time it was checked, 2 hours. Upload the CRL to the listener with `--client-auth-crl`. <!-- ev: alb-cdp -->

**Make the load balancer's client CA secret.** The secret that `--client-auth-ca-crn` names holds the CA certificate and nothing else: no intermediate certificate and no private key. **Use a CA of one tier**, a root that signs the client certificates, such as the CA that Step 6 made. Import its certificate alone:

```sh
ibmcloud secrets-manager secret-create --secret-name vpct-own-alb-client-ca --secret-type imported_cert --imported-cert-certificate "$(cat ca.crt)"
```

```text
Name                    vpct-own-alb-client-ca
Secret Type             imported_cert
State Description       active
Common Name             vpct-own-ca
Intermediate Included   false
Issuer                  vpct-own-ca
Private Key Included    false
```
<!-- ev: alb-ca-secret-command -->

The command prints the secret's ID. The secret's CRN is `crn:v1:bluemix:public:secrets-manager:us-east:a/<account-id>:<instance-id>:secret:<secret-id>`, where `<instance-id>` is the ID of the Secrets Manager instance.

Create the listener with the CA and the CRL from Step 6. Port 8445 stands for any free port; open it in the load balancer's security group as chapter 51, Step 4 does:

```sh
ibmcloud is load-balancer-listener-create vpct-prod-web-alb --protocol https --port 8445 --default-pool $POOL --certificate-instance-crn $CERT_CRN --client-auth-ca-crn <client-ca-crn> --client-auth-crl @crl.pem --vpc vpct-prod
```

After you revoke a certificate, make a new list and update the listener:

```sh
ibmcloud is load-balancer-listener-update vpct-prod-web-alb <listener-id> --client-auth-crl @crl-new.pem --vpc vpct-prod
```

```text
Provision status               update_pending
```
<!-- ev: alb-update -->

Check from the client. The good certificate gets the page and the revoked one gets a TLS alert:

```sh
curl -k --cert <chain>.pem --key <key>.pem https://<alb-host-name>:8445/
```

```text
vpct-backend
curl: (56) OpenSSL SSL_read: OpenSSL/3.0.13: error:0A000414:SSL routines::sslv3 alert certificate revoked, errno 0
```
<!-- ev: alb-refused -->

A listener that held the secret from this step and the list from Step 6 gave the same two results. A listener that held the secret and no list accepted both certificates; after the list was added by an update, the revoked certificate was refused at the next check, 11 seconds after the update command. A request with no client certificate got `tlsv13 alert certificate required`.

What the load balancer did:

- New connections with the revoked certificate were refused 19 to 24 seconds after the update command. The listener stayed `update_pending` for about 80 seconds.
- **Every open connection on the listener was cut by an update**, and a connection with a good certificate was cut as well. It ended 23 or 24 seconds after the command. A client of this listener has to reconnect after each update.
- An update that gave only `--client-auth-ca-crn` kept the CRL that the listener already held.
- The listener refused a private certificate secret as its client CA, with `listener_invalid_certificate`.

<!-- ev: alb-behaviour -->

The alert tells the cause. What curl printed for each cause on the load balancer:

| Cause | curl error |
|---|---|
| Certificate in the CRL | `sslv3 alert certificate revoked` |
| CRL cannot be used with the chain | `tlsv1 alert unknown ca` |
| CRL past its next-update date | `sslv3 alert certificate expired` |
| No client certificate sent | `tlsv13 alert certificate required` |

<!-- ev: alb-errors -->

### Two tiers of CA

A CRL on the listener with a two-tier CA (a root and an intermediate that signs the clients) refused every client, the good ones too, with `unknown ca`. The same chain with no CRL worked, and a one-tier CA with a CRL worked. A file with both CAs' lists in it was refused with `listener_invalid_crl_format`. Without a CRL, a two-tier chain worked only when the client CA secret held the root certificate alone; with the intermediate in the secret, every client was refused even before any revocation. So for a load balancer the path that worked was a one-tier CA. <!-- ev: alb-two-tier -->

## What happens when the client CA secret expires, is rotated or is revoked

Steps 1 and 2 use a Secrets Manager certificate secret as the VPN server's client CA. Revoking a client certificate stays effective through the three events that can happen to that secret. In each case a good client certificate connected, a revoked client certificate was refused, and the VPN server stayed `stable` with health state `ok`:

| Event on the client CA secret | What a revoked client certificate got | What to do |
|---|---|---|
| It expired | Refused, before and after the expiry date | Point the server at another certificate secret (the `vpn-server-update` command after this table) |
| It was rotated with `secret-version-create` | Refused. A certificate issued after the rotation and then revoked was refused within 63 seconds | Nothing |
| It was revoked | Refused, as before | Point the server at another certificate secret |

The secret was destroyed by Secrets Manager within five minutes of its expiry date, and the VPN service refuses to create a server with an expired secret (`vpn_server_certificate_expired`). Chapter 72 gives the full results. To point a running server at a different client CA secret, issue a client certificate secret from the template and update the server:

```sh
ibmcloud is vpn-server-update <server> --vpc vpct-prod --client-auth-methods certificate --client-ca <new-client-ca-crn>
```

The server was `stable` with health state `ok` 17 to 19 seconds after the command. <!-- ev: client-ca-lifecycle -->

## Set-up mistakes and what they look like

The mistakes and the symptom of each:

| Mistake | Symptom |
|---|---|
| Imported CA secret as the VPN client CA | The revoked certificate connected after 75 minutes and after 120 minutes, on a new server and after a CRL rotation. No error |
| `vpn-server-update --client-crl` without `--client-ca` | `Status stable`, exit code 0, no CRL stored. The revoked certificate still connects |
| CRL from the wrong CA in the chain, for example the root's list for a certificate that the intermediate signed | The VPN server accepted the list and the revoked certificate still connected. It was refused 58 seconds after the intermediate's list was applied |
| CA without CRL distribution points | The VPN server took the CA without an error, and the revoked certificate connected 37 minutes after it was revoked |
| CRL past its next-update date | Every client is refused, the good certificate too. On the VPN server the handshake stalls with no alert. On the load balancer the alert is `certificate expired` |
| Two-tier CA with a CRL on a load balancer listener | Every client is refused with `unknown ca` |
| No CRL on a load balancer listener, relying on the distribution point | The revoked certificate connected |

<!-- ev: mistakes -->

A Secrets Manager CA sets the life of its CRL with `crl_expiry`. The default is 72 hours, and the service refused a value of less than one hour. An uploaded CRL that was past its next-update date refused every client, on both services.

## Next steps

To remove what this chapter made, delete the VPN server, the listener and the two certificate secrets, and delete local key files:

```sh
ibmcloud is vpn-server-delete vpct-prod-vpnserver-rev -f
ibmcloud is load-balancer-listener-delete vpct-prod-web-alb <listener-id> --vpc vpct-prod -f
ibmcloud secrets-manager secret-delete --id <vpct-vpn-good-cert-id> -f
ibmcloud secrets-manager secret-delete --id <vpct-vpn-revoked-cert-id> -f
rm -f <profile>.ovpn <key>.pem
```

The next chapter of the series is chapter 70, which builds a simulated on-premises site.

## Where these come from

- [Setting up client-to-site authentication](https://cloud.ibm.com/docs/vpc?topic=vpc-client-to-site-authentication): CRL building and distribution points, the one-hour statement, the upload warning.
- [Creating a load balancer listener with mutual TLS](https://cloud.ibm.com/docs/vpc?topic=vpc-alb-mtls-listener): the optional CRL, `--client-auth-crl`, the immediate update.
