# Adding an HTTPS listener with a Secrets Manager certificate
<!-- evidence: executed -->
<!-- style: v1 -->

Import a certificate into Secrets Manager, authorize the load balancer to read it, add an HTTPS listener to the chapter 50 load balancer, and redirect HTTP.

This is chapter 51 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 5, Load balancing and DNS. It starts where chapter 50 ends. The certificate is self-signed and covers the load balancer's own host name, so the chapter needs no domain name. A browser warns about it; `curl -k` ignores the warning.

By the end you can do five things:

- Create a Secrets Manager instance whose endpoints a load balancer can use.
- Import a certificate and its private key.
- Authorize the load balancer to read the certificate.
- Add an HTTPS listener that ends TLS at the load balancer.
- Redirect port 80 to port 443, and refresh the certificate on the load balancer after a change.

![The application load balancer vpct-prod-web-alb now takes HTTPS on port 443 from the internet. It reads its certificate, vpct-prod-web-alb-cert, from the Secrets Manager instance vpct-secrets, and sends plain HTTP to the pool vpct-prod-web-pool.](images/51/https-listener.drawio.svg)

[Download the diagram](images/51/https-listener.drawio.svg) to open and edit it in draw.io.

The diagram shows `vpct-prod` and Secrets Manager at the end of this chapter. Grey labels were built in earlier chapters; bold labels are created here.

1. The Secrets Manager instance `vpct-secrets` is created and the certificate `vpct-prod-web-alb-cert` is imported. An authorization with the Writer role lets the load balancer read it.
2. An HTTPS listener on port 443 is added to `vpct-prod-web-alb`. It ends TLS and passes plain HTTP to the pool `vpct-prod-web-pool`. The listener on port 80 redirects to it with status 301.
3. The rule `alb-https-in` in the security group `vpct-prod-web-alb-sg` allows inbound TCP 443.

## Terms used in this tutorial

- **Secrets Manager**: IBM Cloud's service for storing secrets, such as certificates, and managing their life.
- **Imported certificate**: a certificate you made or bought elsewhere and stored in Secrets Manager. Its type is `imported_cert`.
- **SSL offloading**: the load balancer ends the TLS connection and talks plain HTTP to the servers.
- **Certificate CRN**: the identifier of the stored certificate. The load balancer needs it.
- **Redirect listener**: a listener that answers requests on one port by sending the client to another listener.

## Before you begin

- Chapter 50 done, with `vpct-prod-web-alb` active.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

- The plug-in: `ibmcloud plugin install secrets-manager`.

## What this chapter builds

| What | Name |
|---|---|
| Secrets Manager instance | `vpct-secrets` |
| Imported certificate | `vpct-prod-web-alb-cert` |
| HTTPS listener | port 443 on `vpct-prod-web-alb` |

## Other options

Where the certificate comes from:

| Option | When to pick it | Notes |
|---|---|---|
| Imported self-signed certificate (this chapter) | A lab without a domain | Clients do not trust it |
| Imported certificate from a certificate authority | You already have a signed certificate | Rotate it by hand when it expires |
| Public certificate ordered through Secrets Manager | You own a domain and can prove it with a DNS record | Secrets Manager orders it from Let's Encrypt after domain validation. Automatic renewal is an option, but not with the manual DNS provider |
| Private certificate from a private authority | Clients that trust your private certificate authority | Issued by a certificate authority that you configure in Secrets Manager. Automatic rotation is an option |

IBM says an ALB cannot use a Secrets Manager instance with only a private endpoint for an HTTPS listener. The instance must allow public and private endpoints.

## Step 1: Create the Secrets Manager instance

```sh
ibmcloud resource service-instance-create vpct-secrets secrets-manager standard us-east -g vpct-lab -p '{"allowed_network": "public-and-private"}' --tags "project:vpc-tutorials,owner:<your-user-name>,series:5,chapter:51"
SM_ID=$(ibmcloud resource service-instance vpct-secrets --output json | jq -r '.[0].guid')
ibmcloud secrets-manager config set service-url https://$SM_ID.us-east.secrets-manager.appdomain.cloud
```

```text
Creating service instance vpct-secrets in resource group vpct-lab of account <redacted> as <redacted>...
OK
Service instance vpct-secrets was created.

Name:                   vpct-secrets
ID:                     crn:v1:bluemix:public:secrets-manager:us-east:a/<redacted>:000000f2-0000-4000-8000-0000000000f2::
GUID:                   000000f2-0000-4000-8000-0000000000f2
Location:               us-east
State:                  provisioning
Type:                   service_instance
Sub Type:
Allow Cleanup:          false
Locked:                 false
One-time credentials:   false
Created at:             2026-10-30T12:36:39Z
Updated at:             2026-10-30T12:36:43Z
Last Operation:
                        Status    create in progress
                        Message   Started create instance operation

OK
15s provisioning
26s provisioning
38s provisioning
49s provisioning
61s provisioning
72s provisioning
83s provisioning
95s provisioning
107s provisioning
118s provisioning
129s provisioning
141s provisioning
153s provisioning
164s provisioning
176s provisioning
187s provisioning
199s provisioning
210s provisioning
222s provisioning
233s provisioning
245s provisioning
257s provisioning
268s provisioning
279s provisioning
291s provisioning
302s provisioning
314s provisioning
327s provisioning
338s provisioning
350s active
```
<!-- ev: sm -->

## Step 2: Make and import the certificate

Read the load balancer's host name, make a certificate for it, and import it:

```sh
LB=$(ibmcloud is load-balancer vpct-prod-web-alb --vpc vpct-prod --output json | jq -r .hostname)
openssl req -x509 -newkey rsa:2048 -nodes -days 30 -keyout key.pem -out cert.pem -subj "/CN=$LB" -addext "subjectAltName=DNS:$LB"
certificate=$(cat cert.pem)
private_key=$(cat key.pem)
ibmcloud secrets-manager secret-create --secret-name vpct-prod-web-alb-cert --secret-type imported_cert --imported-cert-certificate "${certificate}" --imported-cert-private-key "${private_key}"
```

```text
.....+.....+++++++++++++++++++++++++++++++++++++++*.....+...........+.+........+......+.+..+......+..........+............+..+...+....+...+.....+......+.+...+...+.......................+.+......+..+...+....+...+..+.+..+......+...............+.......+++++++++++++++++++++++++++++++++++++++*.+...+....+..+...+.......+.....+.+...+..+.........+.+.....+.........+.+...+.....+.........+.+.................+.......+...+..+.+.....+....+.................+.+..+...............+..........+...........+....+..+...+.+..+....+.....+....+..+....+..................+.....+............+....+..+.........+.+..+..........+...+...+.........+..+......+.......+........+...+.+......+.....+....+......++++++
......................+.+...+++++++++++++++++++++++++++++++++++++++*........+....+.....+.+...+............+...+......+.....+.........+.......+.....+.+.....+.........+....+............+..................+.........+...+..+++++++++++++++++++++++++++++++++++++++*....+..+...+.........++++++
-----
...
OK

Created By              <redacted>
Created At              2026-10-30T12:43:23.000Z
Downloaded              true
ID                      000000f3-0000-4000-8000-0000000000f3
Locks Total             0
Name                    vpct-prod-web-alb-cert
Secret Group ID         default
Secret Type             imported_cert
State                   1
State Description       active
Updated At              2026-10-30T12:43:23.000Z
Versions Total          1
Expiration Date         2026-11-29T12:43:22.000Z
Signing Algorithm       SHA256-RSA
Alt Names               f935fd10-us-east.lb.appdomain.cloud
Common Name             f935fd10-us-east.lb.appdomain.cloud
Intermediate Included   false
Issuer                  f935fd10-us-east.lb.appdomain.cloud
Key Algorithm           RSA2048
Private Key Included    true
Serial Number           37:65:3c:0c:3c:29:33:d6:31:b0:96:92:7a:56:b7:9a:db:55:38:de
Validity
                        Not After    2026-11-29T12:43:22.000Z
                        Not Before   2026-10-30T12:43:22.000Z

Certificate             <PEM certificate, not shown>
Private Key             <removed from this capture: the command prints the key>
```
<!-- ev: cert -->

The `secret-create` and `secret` commands print the private key to the terminal. Do not paste their output into a ticket or a page. IBM says the certificate must be X.509 in PEM format, and the private key must be unencrypted. The CLI parses single-line PEM values, so IBM points to a troubleshooting page for converting files if the import fails.

Read the certificate's CRN:

```sh
CERT_CRN=$(ibmcloud secrets-manager secret --id <secret-id> --output json | jq -r .crn)
```

```text
crn:v1:bluemix:public:secrets-manager:us-east:a/<redacted>:000000f2-0000-4000-8000-0000000000f2:secret:000000f3-0000-4000-8000-0000000000f3
...
OK

Created By              <redacted>
Created At              2026-10-30T12:43:23.000Z
Retrieved At            2026-10-30T12:43:41.000Z
Downloaded              true
ID                      000000f3-0000-4000-8000-0000000000f3
Locks Total             0
Name                    vpct-prod-web-alb-cert
Secret Group ID         default
Secret Type             imported_cert
State                   1
State Description       active
Updated At              2026-10-30T12:43:23.000Z
Versions Total          1
Expiration Date         2026-11-29T12:43:22.000Z
Signing Algorithm       SHA256-RSA
Alt Names               f935fd10-us-east.lb.appdomain.cloud
Common Name             f935fd10-us-east.lb.appdomain.cloud
Intermediate Included   false
Issuer                  f935fd10-us-east.lb.appdomain.cloud
Key Algorithm           RSA2048
Private Key Included    true
Serial Number           37:65:3c:0c:3c:29:33:d6:31:b0:96:92:7a:56:b7:9a:db:55:38:de
Validity
                        Not After    2026-11-29T12:43:22.000Z
                        Not Before   2026-10-30T12:43:22.000Z

Certificate             <PEM certificate, not shown>
Private Key             <removed from this capture: the command prints the key>
```
<!-- ev: crn -->

Delete `key.pem` from your machine when the import is done.

## Step 3: Authorize the load balancer

IBM's authorization: source service VPC Infrastructure Services with the resource type Load Balancer for VPC, target Secrets Manager (all instances, or this one), role Writer:

```sh
ibmcloud iam authorization-policy-create is secrets-manager Writer --source-resource-type load-balancer --target-service-instance-id $SM_ID
```

```text
$ existing rules whose source is load-balancer:
{"id":"000000f4-0000-4000-8000-0000000000f4","roles":["Editor"]}
{"id":"000000f5-0000-4000-8000-0000000000f5","roles":["Manager"]}
$ ibmcloud iam authorization-policy-create is secrets-manager Writer --source-resource-type load-balancer --target-service-instance-id $SM_ID
Creating authorization policy under account <redacted> as <redacted>...
OK
Authorization policy 000000f6-0000-4000-8000-0000000000f6 was created.

ID:                        000000f6-0000-4000-8000-0000000000f6
Source service name:       is
Source service instance:   All instances
Source resource type:      load-balancer
Target service name:       secrets-manager
Target service instance:   000000f2-0000-4000-8000-0000000000f2
Roles:                     Writer
```
<!-- ev: auth -->

## Step 4: Add the HTTPS listener

```sh
POOL=$(ibmcloud is load-balancer-pool vpct-prod-web-alb vpct-prod-web-pool --vpc vpct-prod --output json | jq -r .id)
ibmcloud is load-balancer-listener-create vpct-prod-web-alb --protocol https --port 443 --default-pool $POOL --certificate-instance-crn $CERT_CRN --vpc vpct-prod
```

Open the port in the load balancer's security group:

```sh
ibmcloud is security-group-rule-add vpct-prod-web-alb-sg inbound tcp --port-min 443 --port-max 443 --name alb-https-in --vpc vpct-prod
```

```text
Creating listener of load balancer r014-000000ed-0000-4000-8000-0000000000ed under account <redacted> as user <redacted>...

ID                             r014-000000f7-0000-4000-8000-0000000000f7
Certificate instance           crn:v1:bluemix:public:secrets-manager:us-east:a/<redacted>:000000f2-0000-4000-8000-0000000000f2:secret:000000f3-0000-4000-8000-0000000000f3
Connection limit               -
Ports                          443
Idle connection timeout        50
Protocol                       https
Default pool                   r014-000000ee-0000-4000-8000-0000000000ee
Accept proxy protocol          false
Provision status               create_pending
Created                        0000-12-31T23:58:45-00:01
Client Authentication CA CRN   -
Client Authentication CRL      -
Direction              inbound
Protocol               tcp
Min destination port   443
Name                   alb-https-in
```
<!-- ev: listener -->

Wait until the load balancer is active again, then request the page:

```sh
curl -k -s -m 5 https://$LB/
curl -k -v -m 5 https://$LB/ 2>&1 | grep -E 'subject:|TLSv|issuer:'
```

```text
$ curl -k -s -m 5 https://$LB/
vpct-prod-web-z2-01
$ curl -k -v -m 5 https://$LB/ 2>&1 | grep -E subject:\|TLSv\|issuer:
* TLSv1.3 (OUT), TLS handshake, Client hello (1):
* TLSv1.3 (IN), TLS handshake, Server hello (2):
* TLSv1.3 (IN), TLS handshake, Encrypted Extensions (8):
* TLSv1.3 (IN), TLS handshake, Certificate (11):
* TLSv1.3 (IN), TLS handshake, CERT verify (15):
* TLSv1.3 (IN), TLS handshake, Finished (20):
* TLSv1.3 (OUT), TLS change cipher, Change cipher spec (1):
* TLSv1.3 (OUT), TLS handshake, Finished (20):
* SSL connection using TLSv1.3 / TLS_AES_256_GCM_SHA384 / x25519 / RSASSA-PSS
*  subject: CN=f935fd10-us-east.lb.appdomain.cloud
*  issuer: CN=f935fd10-us-east.lb.appdomain.cloud
* TLSv1.3 (IN), TLS handshake, Newsession Ticket (4):
* TLSv1.3 (IN), TLS handshake, Newsession Ticket (4):
```
<!-- ev: https -->

IBM says TLS 1.2 and 1.3 are supported and that 1.3 is used unless the client asks for 1.2. The pool is HTTP, so this is SSL offloading: the load balancer ends TLS and talks plain HTTP to the servers.

## Step 5: Redirect HTTP to HTTPS

Take the port 80 listener's id, and set it to redirect to the HTTPS listener:

```sh
ibmcloud is load-balancer-listeners vpct-prod-web-alb --vpc vpct-prod
ibmcloud is load-balancer-listener-update vpct-prod-web-alb <http-listener-id> --http-redirect-listener-id <https-listener-id> --http-redirect-status-code 301 --vpc vpct-prod
curl -s -I -m 5 http://$LB/
```

```text
$ ibmcloud is load-balancer-listeners vpct-prod-web-alb --vpc vpct-prod
Listing listeners of load balancer vpct-prod-web-alb under account <redacted> as user <redacted>...
ID                                          Certificate instance                                                                                           Connection limit   Port   Protocol   Default 
r014-000000f1-0000-4000-8000-0000000000f1   -                                                                                                              -                  80     http       r014-6eb
r014-000000f7-0000-4000-8000-0000000000f7   crn:v1:bluemix:public:secrets-manager:us-east:a/<redacted>:000000f2-0000-4000-8000-0000000000f2:secret:61efea72-32cb-f2e3-b73d-9bd3b4b
$ ibmcloud is load-balancer-listener-update vpct-prod-web-alb <http-listener-id> --http-redirect-listener-id <https-listener-id> --http-redirect-status-code 301 --vpc vpct-prod
Ports                          80
Protocol                       http
HTTP Redirect Target           HTTP Redirect Listener ID                   HTTP Redirect Status Code   HTTP Redirect URI
$ curl -s -I -m 5 http://$LB/
HTTP/1.1 301 Moved Permanently
content-length: 0
location: https://f935fd10-us-east.lb.appdomain.cloud:443/
```
<!-- ev: redirect2 -->

IBM allows the status codes 301, 302, 303, 307 and 308. The redirect needs no rules on the listener.

## Step 6: Refresh the certificate

IBM says updating a certificate in Secrets Manager does not update the load balancer. To make the load balancer read the new certificate, change a setting such as the health check interval and change it back. This chapter does not rotate the certificate. The practice run:

```sh
ibmcloud is load-balancer-pool-update vpct-prod-web-alb vpct-prod-web-pool --health-delay 6 --vpc vpct-prod
ibmcloud is load-balancer-pool-update vpct-prod-web-alb vpct-prod-web-pool --health-delay 5 --vpc vpct-prod
```

```text
$ ibmcloud is load-balancer-pool-update ... --health-delay 6
Health monitor                             Type   Port   Health monitor URL   Delay   Retries   Timeout   Request Body   Request Headers   Request Method   Response Body   Response Codes
                                           http   80     /                    6       2         2         -              -                 get              -               200
$ ibmcloud is load-balancer-pool-update ... --health-delay 5
Health monitor                             Type   Port   Health monitor URL   Delay   Retries   Timeout   Request Body   Request Headers   Request Method   Response Body   Response Codes
                                           http   80     /                    5       2         2         -              -                 get              -               200
```
<!-- ev: refresh -->

## Next steps

To remove what this chapter built, turn off the redirect, delete the HTTPS listener and delete the certificate. IBM refuses to delete a listener that another listener redirects to (`listener_cannot_delete_https_redirect`), and the load balancer takes one change at a time, so wait for `Provisioning status` `active` between the commands. Keep the Secrets Manager instance and the authorization for later chapters; remove the instance at the series' teardown.

```sh
ibmcloud is load-balancer-listener-update vpct-prod-web-alb <http-listener-id> --disable-http-redirect --vpc vpct-prod
ibmcloud is load-balancer-listener-delete vpct-prod-web-alb <https-listener-id> --vpc vpct-prod -f
ibmcloud secrets-manager secret-delete --id <secret-id> -f
rm -f key.pem cert.pem
```

```text
$ ibmcloud is load-balancer-listener-update vpct-prod-web-alb <http-listener-id> --disable-http-redirect --vpc vpct-prod
Ports                          80
Protocol                       http
$ ibmcloud is load-balancer-listener-delete vpct-prod-web-alb <https-listener-id> --vpc vpct-prod -f
Deleting listener r014-000000f7-0000-4000-8000-0000000000f7 from load balancer vpct-prod-web-alb under account <redacted> as user <redacted>...
OK
Deletion request for listener r014-000000f7-0000-4000-8000-0000000000f7 has been accepted.
$ ibmcloud secrets-manager secret-delete --id <secret-id> -f
...
OK
$ (afterwards) listeners
{"port":80,"protocol":"http"}
```
<!-- ev: teardown -->

When the instance holds no secrets, delete it by name, then the authorization that lets load balancers read it. Find the authorization's ID with `ibmcloud iam authorization-policies`; its source is the load balancer service and its target is `secrets-manager`:

```sh
ibmcloud resource service-instance-delete vpct-secrets -g vpct-lab -f
ibmcloud iam authorization-policy-delete <authorization-id> -f
```

```text
Service instance vpct-secrets with ID crn:v1:bluemix:public:secrets-manager:us-east:...: is deleted successfully
Authorization policy 000000f6-0000-4000-8000-0000000000f6 is deleted successfully
```

<!-- ev: cleanup-4nov -->

The instance does not disappear at once. `ibmcloud resource reclamations` lists it with the state `SCHEDULED` and a date seven days after the delete.

Next is chapter 52, the network load balancer.

## Where these come from

- [About application load balancers](https://cloud.ibm.com/docs/vpc?topic=vpc-load-balancers-about): SSL offloading, the authorization, TLS versions, redirect listeners, the refresh note, the private-only endpoint limit.
- [Importing SSL/TLS certificates](https://cloud.ibm.com/docs/secrets-manager?topic=secrets-manager-certificates): the import command and the format rules.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `load-balancer-listener-create`.
