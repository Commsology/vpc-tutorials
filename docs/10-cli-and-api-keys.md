# Install the IBM Cloud CLI and create an API key

<!-- evidence: executed -->
<!-- style: v1 -->

Install the IBM Cloud CLI and the VPC plug-in, create an API key with the CLI, log in with it, and target the us-east region for the later chapters.

This is chapter 10 of the series, the first chapter of series 1. At the end, `ibmcloud` is installed with the plug-ins the series uses. It is logged in with the user API key `vpct-lab-cli`, and it targets region `us-east`. The resource group `vpct-lab` does not exist yet. Chapter 11 creates it and targets it.

![A workstation holding the ibmcloud CLI with the vpc-infrastructure plug-in and a private .env file with the API key vpct-lab-cli. The CLI logs in with the key and targets region us-east.](images/10/cli-and-api-key.drawio.svg)

[Download the diagram](images/10/cli-and-api-key.drawio.svg) to open and edit it in draw.io.

Bold labels are created in this chapter. Nothing was built before this chapter.

1. The ibmcloud CLI with the vpc-infrastructure plug-in.
2. The .env file that holds the user API key vpct-lab-cli.
3. The target region us-east, set when the CLI logs in with the key.

## Terms used in this tutorial

- **CLI (command-line interface)**: A program that you run by typing commands. `ibmcloud` is the IBM Cloud CLI.
- **Plug-in**: An add-on that gives the CLI the commands for one service. The VPC commands (`ibmcloud is ...`) come from the `vpc-infrastructure` plug-in.
- **API key**: A secret string that identifies you to IBM Cloud, in place of your password. A user API key inherits the access of the user who created it.
- **IAM (Identity and Access Management)**: The IBM Cloud service that decides who can do what. API keys, service IDs and trusted profiles are IAM identities.
- **Service ID**: An identity for a program, not a person. It has its own API keys and its own access.
- **Trusted profile**: An identity that a person or a compute resource takes on for a session, without a stored API key.
- **One-time passcode**: A code that you copy from IBM Cloud into the CLI to log in once, without a stored key. `ibmcloud login --sso` asks for it.
- **Resource group**: A named container for resources in an account. Chapter 11 creates `vpct-lab`.
- **Target**: The account, region and resource group that `ibmcloud` uses when a command does not name them.
- **`.env` file**: A plain text file that holds the API key as a `NAME=value` line. Only you read it. It is never committed to git.

## Before you begin

- An IBM Cloud account, and a user in it that can create API keys. By default, a user can create their own API keys. The account setting *Restrict API key creation* blocks everyone in the account from creating keys unless they are assigned explicit access.
- macOS or Linux, with `curl` installed. For Windows, use the [installation page for the stand-alone CLI](https://cloud.ibm.com/docs/cli?topic=cli-install-ibmcloud-cli).
- A web browser, to get the one-time passcode in step 4.
- `jq`, used to read the key file in step 6 and to list the key in the clean-up.
- A folder that is not under version control, or that lists `.env` in its `.gitignore`. These steps use `~/vpct`.

## Step 1: Install the IBM Cloud CLI

Run the installer for your operating system. For macOS:

```sh
curl -fsSL https://clis.cloud.ibm.com/install/osx | sh
```

For Linux, and for WSL2 on Windows:

```sh
curl -fsSL https://clis.cloud.ibm.com/install/linux | sh
```

Check the installation:

```sh
ibmcloud version
```

```text
ibmcloud 2.48.1 (38ea1e00d-2026-10-21T16:03:06+00:00) 
Copyright IBM Corp. 2014, 2026
```

<!-- ev: ibmcloud-version -->

The output shows the CLI version number. To update an installed CLI later, run `ibmcloud update`.

## Step 2: Give this session its own CLI folder

Set `IBMCLOUD_HOME` to a folder of your own. IBM documents this variable for running several CLI sessions at the same time, each with its own directory for session metadata:

```sh
mkdir -p ~/vpct/cli-home
export IBMCLOUD_HOME=~/vpct/cli-home
```

The CLI creates its `.bluemix` folder the first time it runs. Run it once, then list the folder and the `.bluemix` folder inside it:

```sh
ibmcloud version >/dev/null
echo IBMCLOUD_HOME=$IBMCLOUD_HOME; ls -la $IBMCLOUD_HOME $IBMCLOUD_HOME/.bluemix
```

```text
IBMCLOUD_HOME=<home>/vpct/cli-home
<home>/vpct/cli-home:
total 0
drwxr-xr-x  3 <user>  wheel   96 Oct 29 06:57 .
drwxr-xr-x  3 <user>  wheel   96 Oct 29 06:57 ..
drwx------@ 4 <user>  wheel  128 Oct 29 06:57 .bluemix

<home>/vpct/cli-home/.bluemix:
total 8
drwx------@ 4 <user>  wheel   128 Oct 29 06:57 .
drwxr-xr-x  3 <user>  wheel    96 Oct 29 06:57 ..
-rw-------@ 1 <user>  wheel  1621 Oct 29 06:57 config.json
drwx------@ 3 <user>  wheel    96 Oct 29 06:57 plugins
```

<!-- ev: ibmcloud-home -->

The CLI creates and uses the `.bluemix` folder inside `IBMCLOUD_HOME`. It holds `config.json` and the `plugins` folder. The CLI does not read the plug-ins in `~/.bluemix`, so step 3 downloads every plug-in again, about 200 MB in all. Set `IBMCLOUD_HOME` again in every new command line window before you use `ibmcloud`.

## Step 3: Install the plug-ins

The `vpc-infrastructure` plug-in gives the CLI its VPC commands. The other eight plug-ins are for the other services in the series.

Plug-ins used in the series, and the command each adds:

| Plug-in | Command | Service |
|---|---|---|
| `vpc-infrastructure` | `ibmcloud is` | Virtual Private Cloud |
| `tg-cli` | `ibmcloud tg` | Transit Gateway |
| `cloud-dns-services` | `ibmcloud dns` | DNS Services |
| `schematics` | `ibmcloud sch` | Schematics |
| `key-protect` | `ibmcloud kp` | Key Protect |
| `secrets-manager` | `ibmcloud sm` | Secrets Manager |
| `cloud-object-storage` | `ibmcloud cos` | Cloud Object Storage |
| `dl-cli` | `ibmcloud dl` | Direct Link |
| `backup-recovery` | `ibmcloud br` | IBM Cloud Backup and Recovery |

<!-- ev: plugin-namespaces -->

Install them in one command:

```sh
ibmcloud plugin install vpc-infrastructure tg-cli cloud-dns-services schematics key-protect secrets-manager cloud-object-storage dl-cli backup-recovery -f
```

??? example "Output of the plug-in install"

    ```text
    Looking up 'vpc-infrastructure' from repository 'IBM Cloud'...
    Plug-in 'vpc-infrastructure[infrastructure-service/is] 17.3.1' found in repository 'IBM Cloud'
    Attempting to download the binary file...

    34481312 bytes downloaded
    Installing binary...
    OK
    Plug-in 'vpc-infrastructure 17.3.1' was successfully installed into <scratch>/ich-tester/.bluemix/plugins/vpc-infrastructure. Use 'ibmcloud plugin show vpc-infrastructure' to show its details.
    Looking up 'tg-cli' from repository 'IBM Cloud'...
    Plug-in 'tg-cli[tg] 0.8.29' found in repository 'IBM Cloud'
    Attempting to download the binary file...

    21632272 bytes downloaded
    Installing binary...
    OK
    Plug-in 'tg-cli 0.8.29' was successfully installed into <scratch>/ich-tester/.bluemix/plugins/tg-cli. Use 'ibmcloud plugin show tg-cli' to show its details.
    Looking up 'cloud-dns-services' from repository 'IBM Cloud'...
    Plug-in 'cloud-dns-services[dns] 0.8.7' found in repository 'IBM Cloud'
    Attempting to download the binary file...

    23054080 bytes downloaded
    Installing binary...
    OK
    Plug-in 'cloud-dns-services 0.8.7' was successfully installed into <scratch>/ich-tester/.bluemix/plugins/cloud-dns-services. Use 'ibmcloud plugin show cloud-dns-services' to show its details.
    Looking up 'schematics' from repository 'IBM Cloud'...
    Plug-in 'schematics[sch] 1.12.32' found in repository 'IBM Cloud'
    Attempting to download the binary file...

    26545024 bytes downloaded
    Installing binary...
    OK
    Plug-in 'schematics 1.12.32' was successfully installed into <scratch>/ich-tester/.bluemix/plugins/schematics. Use 'ibmcloud plugin show schematics' to show its details.
    Looking up 'key-protect' from repository 'IBM Cloud'...
    Plug-in 'key-protect[kp] 0.12.3' found in repository 'IBM Cloud'
    Attempting to download the binary file...

    12564144 bytes downloaded
    Installing binary...
    OK
    Plug-in 'key-protect 0.12.3' was successfully installed into <scratch>/ich-tester/.bluemix/plugins/key-protect. Use 'ibmcloud plugin show key-protect' to show its details.
    Looking up 'secrets-manager' from repository 'IBM Cloud'...
    Plug-in 'secrets-manager[sm] 2.0.20' found in repository 'IBM Cloud'
    Attempting to download the binary file...

    18398416 bytes downloaded
    Installing binary...
    OK
    Plug-in 'secrets-manager 2.0.20' was successfully installed into <scratch>/ich-tester/.bluemix/plugins/secrets-manager. Use 'ibmcloud plugin show secrets-manager' to show its details.
    Looking up 'cloud-object-storage' from repository 'IBM Cloud'...
    Plug-in 'cloud-object-storage[cos] 1.11.2' found in repository 'IBM Cloud'
    Attempting to download the binary file...

    23172560 bytes downloaded
    Installing binary...
    OK
    Plug-in 'cloud-object-storage 1.11.2' was successfully installed into <scratch>/ich-tester/.bluemix/plugins/cloud-object-storage. Use 'ibmcloud plugin show cloud-object-storage' to show its details.
    Looking up 'dl-cli' from repository 'IBM Cloud'...
    Plug-in 'dl-cli[dl] 0.5.11' found in repository 'IBM Cloud'
    Attempting to download the binary file...

    14233104 bytes downloaded
    Installing binary...
    OK
    Plug-in 'dl-cli 0.5.11' was successfully installed into <scratch>/ich-tester/.bluemix/plugins/dl-cli. Use 'ibmcloud plugin show dl-cli' to show its details.
    Looking up 'backup-recovery' from repository 'IBM Cloud'...
    Plug-in 'backup-recovery[br] 1.5.0' found in repository 'IBM Cloud'
    Attempting to download the binary file...

    30059952 bytes downloaded
    Installing binary...
    OK
    Plug-in 'backup-recovery 1.5.0' was successfully installed into <scratch>/ich-tester/.bluemix/plugins/backup-recovery. Use 'ibmcloud plugin show backup-recovery' to show its details.
    ```

<!-- ev: plugin-install -->

The install took about one minute. List the installed plug-ins:

```sh
ibmcloud plugin list
```

```text
Listing installed plug-ins...

Plugin Name                                     Version   Status   Private endpoints supported
backup-recovery[br]                             1.5.0              true
cloud-dns-services[dns/dns-svcs]                0.8.7              true
cloud-object-storage                            1.11.2             true
dl-cli                                          0.5.11             true
key-protect[kp]                                 0.12.3             true
schematics[sch]                                 1.12.32            true
secrets-manager[sm]                             2.0.20             true
tg-cli[tg]                                      0.8.29             true
vpc-infrastructure[infrastructure-service/is]   17.3.1             true
```

<!-- ev: plugin-list -->

The `Plugin Name` column lists all nine plug-ins. Seven show a short name in square brackets. Your version numbers can be higher than these. To update the plug-ins later, run `ibmcloud plugin update`.

## Step 4: Log in once to create the key

The CLI needs one login before it can create a key. Log in with a one-time passcode and target the us-east region:

```sh
ibmcloud login --sso -r us-east
```

The CLI prints a URL. Open it in a browser, copy the one-time passcode, and paste it at the `One Time Code` prompt. IBM's page for federated IDs documents `--sso`, and the CLI help for the option reads "Use a one-time password to log in". If you have an IBMid and no federation, `ibmcloud login` asks for your credentials. IBM's getting-started page tells users with a federated ID to use `--sso`.

This login lasts one session. The next steps replace it with a login that uses the API key.

## Step 5: Create the user API key in a file

A user API key logs the CLI in as you. Create the key so that it goes into a file and never onto the screen. First make a private folder:

```sh
mkdir -p ~/vpct && chmod 700 ~/vpct
```

The command prints nothing. Create the key. The `--file` option saves the key information to the file, and `>/dev/null` discards the command's normal output:

```sh
ibmcloud iam api-key-create vpct-lab-cli -d "CLI key for the VPC tutorials" --file ~/vpct/key.json >/dev/null && echo created
```

```text
created
```

<!-- ev: key-create-file -->

Make the key file readable by you only:

```sh
chmod 600 ~/vpct/key.json
ls -l ~/vpct/key.json
```

The mode at the start of the line is `-rw-------`.

<!-- ev: key-file-mode -->

!!! warning
    The key is shown only at the time of creation. If you lose the file, you create a new key. A user API key inherits all the access that your user has. Whether that access works outside the account where the key was created depends on the External Identity Interactions setting, which defaults to **Limited** for new accounts. Treat the key like a password and never share it. [IBM: Managing user API keys](https://cloud.ibm.com/docs/iam?topic=iam-userapikey)

## Step 6: Save the key in a private `.env` file

Put the key in a file that only you read, and keep that file out of git. The variable is `IBMCLOUD_API_KEY`, the name that the `ibmcloud login` help gives. Write the line from the key file, with the file mode set before the file is written:

```sh
(umask 077; jq -r '"IBMCLOUD_API_KEY=" + .apikey' ~/vpct/key.json > ~/vpct/.env)
```

The command prints nothing. Check that the file has one line that starts `IBMCLOUD_API_KEY=`, without printing the key:

```sh
cut -d= -f1 ~/vpct/.env; ls -l ~/vpct/.env
```

The first line of the output is `IBMCLOUD_API_KEY`, and the mode of the file is `-rw-------`.

<!-- ev: env-check -->

Delete the key file, so that the key is in one file only:

```sh
rm ~/vpct/key.json
```

If `~/vpct` is a git repository, list `.env` in its `.gitignore`. From here on, the `.env` file of your series folder holds `IBMCLOUD_API_KEY`. Your shell history does not hold the key, because it is in files and not in a command.

## Step 7: Log in with the key and target us-east

Load the file into the current session, then log in. The `-r` option sets the region in the same command:

```sh
set -a; source ~/vpct/.env; set +a
ibmcloud login -r us-east
```

```text
API endpoint: https://cloud.ibm.com
Logging in with API key from environment variable...
Authenticating...
Retrieving API key token...
OK

Targeted account <redacted> (<redacted>) <-> <redacted>

Targeted region us-east


API endpoint:     https://cloud.ibm.com
Region:           us-east
User:             <redacted>
Account:          <redacted> (<redacted>) <-> <redacted>
Resource group:   No resource group targeted, use 'ibmcloud target -g RESOURCE_GROUP'
```

<!-- ev: login-key -->

The output shows `Logging in with API key from environment variable...`, then the account and the region `us-east`. If you have more than one account, `ibmcloud login` prompts you to select one. When a newer CLI version exists, the login ends with `Do you want to update? [y/N] >`. Answer `N` to continue, or run `ibmcloud config --check-version=false` to stop the check. Chapter 11 creates the `vpct-lab` resource group and targets it. This chapter sets no resource group.

## Step 8: Check the account and region

Show the target:

```sh
ibmcloud target
```

```text
API endpoint:     https://cloud.ibm.com
Region:           us-east
User:             <redacted>
Account:          <redacted> (<redacted>) <-> <redacted>
Resource group:   No resource group targeted, use 'ibmcloud target -g RESOURCE_GROUP'
```

<!-- ev: target-no-rg -->

The `Region` field shows `us-east`. Show the account:

```sh
ibmcloud account show
```

```text
Retrieving account <redacted> of <redacted>...
OK

Account Name:                       <redacted>
Account ID:                         <redacted>
Account Owner:                      <redacted>
Account Type:                       PAYG
Account Status:                     ACTIVE
Linked Softlayer Account:           <redacted>
VRF Enabled:                        true
Service Endpoint Enabled:           true
EU Supported                        false
PoC (Commercial Proof of Concept)   false
HIPAA Supported                     false
```

<!-- ev: account-show -->

Check that the account is the one you meant to use. Every later chapter creates resources in the account that these commands show. The `Account Owner` and `Linked Softlayer Account` lines hold other people's details when the account is shared, so do not paste this output into a ticket or a chat.

## Step 9: Check the VPC plug-in

List the zones in the targeted region:

```sh
ibmcloud is zones
```

```text
Listing zones in target region us-east under account <redacted> as user <redacted>...
Name        Region    Status      Data center   Universal name
us-east-1   us-east   available   WDC04         us-east-wdc04-a
us-east-2   us-east   available   WDC06         us-east-wdc06-a
us-east-3   us-east   available   WDC07         us-east-wdc07-a
```

<!-- ev: zones -->

The output lists the zones `us-east-1`, `us-east-2` and `us-east-3`.

## Other options

A user API key is one of the credentials that the CLI accepts. This chapter uses the user API key.

Credentials for the IBM Cloud CLI:

| Option | When to pick it | Notes |
|---|---|---|
| User API key | One person working in the CLI | Inherits the access of the user. Used in this chapter |
| Service ID API key | An application inside or outside IBM Cloud | Inherits the policy of the service ID, not of a person |
| Trusted profile | A virtual server in a VPC that runs the CLI | No stored key. Needs the Instance Metadata service enabled on the server and the server linked to a trusted profile. The session lasts 60 minutes |

IBM states that you cannot create a user API key if you apply a trusted profile. [IBM: Managing user API keys](https://cloud.ibm.com/docs/iam?topic=iam-userapikey) For a service ID, the commands are `ibmcloud iam service-id-create` and `ibmcloud iam service-api-key-create`. For the trusted profile login, which uses `ibmcloud login --vpc-cri`, see [Logging in as a Virtual Server Instance Compute Resource Identity](https://cloud.ibm.com/docs/cli?topic=cli-vsi-cri-login).

### Create the key in the console instead

IBM documents the console route for a user API key. Use it in place of step 5, then write the key into `.env` yourself and continue at step 7.

1. In the IBM Cloud console, go to **Manage > Access (IAM) > API keys**.
1. Click **Create +**.
1. Enter the name `vpct-lab-cli`, and the description `CLI key for the VPC tutorials`.
1. Leave **Leaked action**, **API key expiration** and **Session management** at their defaults: **Disable the leaked key**, **Set expiration** cleared, and **No**.

![The Create IBM Cloud API key form with the name vpct-lab-cli, the description CLI key for the VPC tutorials, Disable the leaked key selected, Set expiration cleared and Session management set to No](images/10/iam-create-api-key-form-vpct-lab-cli.png)

<!-- ev: create-api-key-form -->

1. Click **Create**.
1. Copy the key. IBM's page offers **Show**, **Copy** and **Download** for the dialog that follows.

The dialog that follows shows the key, so do not take a screenshot of it.

## Next steps

Keep the key for the whole series. Delete it when you finish the last chapter, or when you stop using the lab.

List the key by name:

```sh
ibmcloud iam api-keys --output JSON | jq -r ".[] | select(.name==\"vpct-lab-cli\") | [.name,.description,.locked,.created_at] | @tsv"
```

```text
vpct-lab-cli	CLI key for the VPC tutorials	false	2026-10-28T16:36+0000
```

<!-- ev: key-list -->

The `locked` value is `false`. A locked key cannot be deleted until it is unlocked. Delete the key. The `-f` option deletes without asking for confirmation:

```sh
ibmcloud iam api-key-delete vpct-lab-cli -f
```

```text
Deleting API key vpct-lab-cli under account <redacted> as <redacted>...
OK
API key vpct-lab-cli is deleted
```

<!-- ev: key-delete -->

Check that no key of that name is left:

```sh
ibmcloud iam api-keys --output JSON | jq -r "[.[] | select(.name==\"vpct-lab-cli\")] | length"
```

```text
0
```

<!-- ev: key-delete-check -->

Then delete the `.env` file, or remove its `IBMCLOUD_API_KEY` line.

The next chapter, chapter 11, creates the `vpct-lab` resource group and an access group, and targets the resource group. It uses the same API key.

## Where these come from

- [Logging in with a federated ID](https://cloud.ibm.com/docs/iam?topic=iam-federated_id)
- [Installing the stand-alone IBM Cloud CLI](https://cloud.ibm.com/docs/cli?topic=cli-install-ibmcloud-cli)
- [Getting started with the IBM Cloud CLI](https://cloud.ibm.com/docs/cli?topic=cli-getting-started)
- [Extending IBM Cloud CLI with plug-ins](https://cloud.ibm.com/docs/cli?topic=cli-plug-ins)
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference)
- [Working with multiple sessions with the IBM Cloud CLI](https://cloud.ibm.com/docs/cli?topic=cli-ibmcloud-home)
- [IBM Cloud CLI (ibmcloud) environment variables](https://cloud.ibm.com/docs/cli?topic=cli-ibmcloud_env_var)
- [Managing user API keys](https://cloud.ibm.com/docs/iam?topic=iam-userapikey)
- [Understanding API keys](https://cloud.ibm.com/docs/iam?topic=iam-manapikey)
- [Managing service ID API keys](https://cloud.ibm.com/docs/iam?topic=iam-serviceidapikeys)
- [Identity types for users, services, and workloads](https://cloud.ibm.com/docs/iam?topic=iam-identity-overview)
- [Logging in as a Virtual Server Instance Compute Resource Identity](https://cloud.ibm.com/docs/cli?topic=cli-vsi-cri-login)
