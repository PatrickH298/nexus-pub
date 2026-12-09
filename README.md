# nexus-pub

Nexus's public compose stacks, one directory each. infra-ansible deploys them
on Nexus from its inventory (`inventory/host_vars/nexus.yml` in
[PatrickH298/infra-ansible](https://github.com/PatrickH298/infra-ansible)),
after the internal Traefik from
[PatrickH298/traefik-internal](https://github.com/PatrickH298/traefik-internal).
Nexus's private stacks are in infra-private.

| Stack | What | Reached at |
| --- | --- | --- |
| [`apprise`](apprise/compose.yaml) | Apprise: the applications' notifications, to Pushover, end-to-end encrypted ([below](#notifications)) | The applications, each on its own network |
| [`authentik-proxy-outpost`](authentik-proxy-outpost/compose.yaml) | authentik's proxy outpost, behind Traefik's `authentik@file` | Traefik only |
| [`baikal`](baikal/compose.yaml) | Baïkal: CalDAV and CardDAV | baikal.holderhub.net |
| [`beszel`](beszel/compose.yaml) | Beszel's hub, and its agent on Nexus (host, disks, ZFS, containers) | beszel.holderhub.net |
| [`bytedav`](bytedav/compose.yaml) | Read-only WebDAV of the bb-media dataset (Apache httpd) | bytedav.holderhub.net |
| [`cloudflareddns`](cloudflareddns/compose.yaml) | nexus.holderhub.net's A and AAAA records, kept at the home connection's addresses | Nothing reaches it |
| [`forgejo`](forgejo/compose.yaml) | Forgejo: git, with infra-private and the other private repositories | forgejo.holderhub.net |
| [`ha`](ha/compose.yaml) | Home Assistant | ha.holderhub.net |
| [`immich`](immich/compose.yaml) | Immich: photos and videos | immich.holderhub.net |
| [`ipvalet`](ipvalet/compose.yaml) | ip-valet's admin dashboard, which signs people in with authentik, and its UniFi worker (the router's allow lists) | ipvalet-admin.holderhub.net |
| [`komga`](komga/compose.yaml) | Komga: comics, manga and books, from bb-media and its own replicated dataset | read.holderhub.net |
| [`librespeed`](librespeed/compose.yaml) | LibreSpeed: the LAN speed test | speed.holderhub.net |
| [`minecraft`](minecraft/compose.yaml) | Minecraft (Better Create Aeronautics modpack) | Port 25565, from the internet |
| [`paperless`](paperless/compose.yaml) | Paperless-ngx: documents, with authentik sign-in | paperless.holderhub.net |
| [`renovate`](renovate/compose.yaml) | Renovate for the repositories on Forgejo, every hour ([below](#renovate)) | Nothing reaches it |
| [`step-ca`](step-ca/compose.yaml) | The holderhub certificate authority (Smallstep step-ca) | step.holderhub.net:9000, LAN only |
| [`suwayomi`](suwayomi/compose.yaml) | Suwayomi: manga reader and downloader, behind authentik | suwayomi.holderhub.net |
| [`syncthing`](syncthing/compose.yaml) | Syncthing: folders kept in sync with your devices, which connect on TCP 22000 | syncthing.holderhub.net (its GUI); port 22000, from the internet |
| [`uptime-kuma`](uptime-kuma/compose.yaml) | Uptime Kuma, with a read-only Docker socket proxy | uptime.holderhub.net |
| [`vaultwarden`](vaultwarden/compose.yaml) | Vaultwarden: passwords | vaultwarden.holderhub.net |

Every name under holderhub.net goes through Traefik, on 443 behind the LAN
allowlists and on the mtls entry point (48000) with a client certificate.

## How Nexus runs these stacks

Each stack's entry in the inventory names this repository, a ref (`main`) and
the stack's directory (`path`). On every deployment, Pi copies that directory
to `/opt/stacks/<stack>` on Nexus, writes `.env`, places the files the entry
lists, writes its secrets, and runs `docker compose up --detach --wait` there
under the stack's name as its Compose project. infra-ansible's
`roles/stacks/README.md` explains every key, and the daily run's steps.

So, for every stack here:

- **The directory is rebuilt from git** on every deployment: no state beside
  the compose file.
- **State lives on ZFS datasets.** Every named volume is a bind into the
  stack's own dataset, `nvmepool/encrypted-parent/docker-volumes/<stack>`, or
  its own datasets under `hddpool/encrypted-parent/group-replicated` (Immich's
  library, Komga's replicated manga, Suwayomi's downloads, Syncthing's
  folders), or a shared dataset made by hand (`bb-media`). One exception:
  Syncthing's `hddpool/bitwarden-backups`, outside `encrypted-parent` and
  unencrypted on purpose, since it holds Bitwarden's exports, encrypted
  themselves. The inventory lists each stack's datasets, as they are named
  on Nexus. Nexus backs up its datasets, not `/var/lib/docker`, so a plain
  named volume would hold state no backup sees: `ci/check-compose.sh` refuses
  one.
- **Temporary data can go on the scratch disk,** `/mnt/scratch`: not ZFS, no
  snapshots, no backup. A stack binds its own directory there,
  `/mnt/scratch/<stack>/…`, with the long syntax and `create_host_path: false`
  (never a named volume). Its inventory entry lists `mounts: [/mnt/scratch]`
  and the directories under `host_dirs`. If the disk is not mounted, a run
  stops before anything is stopped, a start leaves the stack down, and Docker,
  after a reboot, does not start its containers: nothing writes to the root
  disk in its place.
- **No secrets here, and no `.env`.** Secrets come from infra-private's vault
  as files under `/srv/secrets` on Nexus: env files (`env_file`, required), or
  files the stack reads through a link the inventory places in its
  `secrets/` (each stack's `secrets/README.md` names them).
- **Traefik's networks:** each routed stack joins `traefik-<app>`, a network
  Traefik shares with it alone and creates itself, from Nexus's networks file
  in infra-ansible (`files/nexus/traefik/compose.override.yaml`). They have no
  route out: a stack that needs one has its own network too. Two have a fixed
  subnet, so Traefik's address on them can be trusted for X-Forwarded-For:
  `traefik-ha` (172.18.200.0/24, Traefik at 172.18.200.2) and
  `traefik-ipvalet` (172.18.201.0/24, at 172.18.201.2). 172.18.200.0 to
  172.18.250.255 is reserved for this repository's fixed subnets.
- **Apprise's networks:** each application that sends notifications joins
  `apprise-<app>`, a network it shares with Apprise alone, which the apprise
  stack creates ([Notifications](#notifications)). They have no route out
  either.
- **Container names** are `<stack>-<service>-1`. Where something reached a
  container by its old `container_name`, a network alias keeps that name:
  `dockerproxy-kuma` (Uptime Kuma's Docker host) and `authentik-proxy-outpost`
  (Traefik's `AUTHENTIK_OUTPOST_URL`). Forgejo, once `forgejo`, keeps that name on
  `forgejo-apps`, the network Renovate reaches it on.
- **A merged change reaches Nexus** at the next daily run (05:00
  America/New_York), or at once with `infra-run sync nexus` on Pi. A sync gives
  a stack whose secrets changed new containers, which read them.

### The vault

Each in infra-private's `inventory/host_vars/nexus/vault.yml`; the inventory
writes them to `/srv/secrets`:

| Variable | Stack | What |
| --- | --- | --- |
| `vault_apprise_pushover_token` | apprise | The token of the Pushover application Nexus's applications send through ([Notifications](#notifications)). The user key and E2EE key are Pi's: `vault_pushover_user` and `vault_pushover_e2ee_key`, in `group_vars/all` |
| `vault_authentik_outpost_token` | authentik-proxy-outpost | The outpost's token, from authentik (Outposts) |
| `vault_bytedav_htpasswd` | bytedav | The whole htpasswd file (`htpasswd -nB <user>`) |
| `vault_cloudflare_ddns_token` | cloudflareddns | A Cloudflare token for this only: Zone / Zone / Read and Zone / DNS / Edit on holderhub.net |
| `vault_immich_db_password` | immich | The database password (DB_PASSWORD and POSTGRES_PASSWORD) |
| `vault_ipvalet_dashboard_api_key` | ipvalet | The dashboard's admin key |
| `vault_ipvalet_dashboard_oidc_client_secret` | ipvalet | The client secret of the dashboard's provider in authentik |
| `vault_ipvalet_dashboard_oidc_allowed_groups` | ipvalet | The authentik groups whose members may sign in to the dashboard: comma-separated, names exact, no single quote |
| `vault_ipvalet_unifi_worker_key` | ipvalet | The UniFi worker's key |
| `vault_ipvalet_unifi_controller_key` | ipvalet | A UniFi Network API key for the router |
| `vault_paperless_db_password` | paperless | The database password (PAPERLESS_DBPASS and POSTGRES_PASSWORD) |
| `vault_paperless_secret_key` | paperless | PAPERLESS_SECRET_KEY |
| `vault_paperless_oidc_providers` | paperless | PAPERLESS_SOCIALACCOUNT_PROVIDERS: the JSON with authentik's client id and secret |
| `vault_renovate_token` | renovate | The Renovate bot's Forgejo access token ([Renovate](#renovate)) |
| `vault_renovate_github_com_token` | renovate | A GitHub token that reads public repositories only (fine-grained, *Public repositories*), for versions and release notes on GitHub |

A database password must keep matching its database: POSTGRES_PASSWORD only
applies when the database is created.

## Moving from the hand-built stacks

The hand-built stacks ran from directories named as these, so their Compose
projects already have the inventory's names, and their volumes bind to the
same dataset paths. Ansible's first daily run on Nexus stops each project by
that name and starts the new one in its place, on the same data. The steps are
infra-ansible's README, "Taking over a host at home". Before the first run:

1. **The vault entries** above. Copy today's values exactly:
   - Immich's database password, from today's compose file;
   - Paperless's database password is `paperless` today (its default): keep
     it, or change it first in the database
     (`ALTER USER paperless PASSWORD '...'`);
   - Paperless's sign-in: a new provider and application in authentik (the
     old one is deleted), then its client id and secret in
     `vault_paperless_oidc_providers`;
   - bytedav's htpasswd file, as it is beside today's compose file.
2. **Home Assistant**, in its `configuration.yaml` on the dataset: trust
   Traefik's new address, 172.18.200.2 (`ha/compose.yaml` shows the lines).
   Otherwise it refuses every request through Traefik.
3. **The step-ca image's publisher:** in the package's settings on GitHub
   (ghcr.io/patrickh298/step-ca-uid, *Manage Actions access*), give this
   repository *Write*, so the workflow can publish.
4. **Forgejo** runs today as the Compose project in its directory, which
   must be named `forgejo` for the takeover (`docker compose ls`): take it
   down by hand otherwise. Its data stays where it is; its container becomes
   `forgejo-server-1`. Pi clones infra-private from it, so check Pi's
   `git -C ~/infra-private pull` after the first run on Nexus.

Afterwards:

- **Uptime Kuma's Docker monitors** name containers, and every container has
  a new name: pick each one again.
- **The old Traefik networks** (`traefik_traefik-<app>`) are unused once
  traefik-internal runs: remove them (traefik-internal's
  `docs/deploying.md`).
- **This repository's `develop` branch** still holds a secret in its history
  (Paperless's old client secret, revoked): delete the branch.

## Notifications

The apprise stack sends the applications' notifications to Pushover,
end-to-end encrypted: Pushover's servers see a notification's priority and
sound, but not its title, text or link. Pushover's apps decrypt them with the
key entered there.

- **Each application has its own network to Apprise,** `apprise-<app>`,
  internal, which the apprise stack creates. On one shared network, every
  application could reach every other on any port, around Traefik's
  allowlists and sign-in. An application posts JSON or a form with `body`
  and, optionally, `title` to `http://apprise:8000/notify`.
- **Apprise sends to Pushover only** (`APPRISE_ALLOW_SERVICES`). A caller may
  pass URLs of its own, but any other service's are refused: no application
  can use Apprise to reach the LAN or the internet.
- **It stores nothing.** Every notification goes to the URL in
  `APPRISE_STATELESS_URLS`, which infra-ansible writes from the vault. No
  caller can read it or replace it: Apprise refuses `/add` and `/get`, and has
  no web interface. Nothing on disk belongs to it.
- **No attachments:** Pushover's encryption does not cover them.
- **Nothing is queued.** A notification sent while Nexus cannot reach
  Pushover (the internet or Panda's DNS is down) is lost; the application logs
  the failure. Gotify kept them.
- **Encryption needs the key and a package.** Without `key=` in its URL, or
  without its image's `cryptography` package, Apprise sends plain text, with
  only a warning in its log. The inventory always builds the URL with the
  key, and the smoke test sends a notification through the image's own
  Apprise and decrypts it, so an image without the package fails CI.

Nexus's applications send through a Pushover application of their own
(pushover.net, *Create an Application/API Token*), whose token is
`vault_apprise_pushover_token`: a noisy application cannot use up Pi's monthly
messages, and the token can be revoked alone. The user key and E2EE key are
Pi's, so the notifications reach the same devices.

### Connecting an application

1. **Its network,** in [`apprise/compose.yaml`](apprise/compose.yaml): under
   the apprise service's `networks`, and at the top level with
   `name: apprise-<app>` and `internal: true`. A private stack's goes in
   infra-private's `files/nexus/apprise/compose.private.yaml` instead, the same
   way; the inventory places it beside the compose file.
2. **In the application's compose file,** that network, external, by that
   name. Apprise's network gives no route out: an application that needs one
   keeps a network of its own for it.
3. **Its notification settings,** pointed at `http://apprise:8000/notify`.

The apprise stack starts before the applications here, and the private stacks
start after every stack here, so each network exists before its application
starts. Settings that work:

| Application | Setting |
| --- | --- |
| Beszel | Settings, Notifications, a webhook URL: `generic://apprise:8000/notify?template=json&messagekey=body&disabletls=yes` (Shoutrrr's generic webhook, with the text under `body`) |
| Uptime Kuma | A *Webhook* notification: Post URL `http://apprise:8000/notify?:msg=body`, Request Body *Preset - application/json*, Additional Headers `{"X-Apprise-Title": "Uptime Kuma"}`. `?:msg=body` has Apprise read the text from the payload's `msg` |

### Retiring Gotify

Apprise replaces the alert stack (Gotify). Before the change reaches Nexus:

1. **The Pushover application** and its token in the vault,
   `vault_apprise_pushover_token`.
2. **infra-private:** `files/nexus/apprise/compose.private.yaml`, which must
   exist even with no private stack on it (`networks: {}` then). No private
   stack may still join `alert-apps`: it would not start.
3. **Merge this repository's change and infra-ansible's together.** Each names
   the other's stacks; a run with only one of them fails before it stops
   anything.

After the first run that deploys it:

1. **Beszel and Uptime Kuma:** replace each Gotify notification with Apprise's
   (the table above), and send a test.
2. **The old networks:** `docker network ls` on Nexus, then
   `docker network rm alert-apps`, and `traefik-alert` if it is still there.
   Gotify stops before Beszel and Uptime Kuma leave `alert-apps`, so Compose
   cannot remove it then; nothing uses either afterwards.
3. **Gotify's data** stays on `nvmepool/encrypted-parent/docker-volumes/alert`,
   which Ansible never destroys. Destroy it by hand once nothing in it is
   needed.
4. **`alert.holderhub.net`:** its DNS record, and any monitor of it in Uptime
   Kuma, can go.

## Renovate

The renovate stack runs Renovate for the repositories on Forgejo; those on
GitHub keep the Renovate app. infra-ansible deploys it with the other stacks,
after Forgejo. Before its first run:

1. **The bot's account** in Forgejo: an ordinary user (not an admin), say
   `renovate-bot`, with a full name and e-mail. Its commits carry them.
2. **Its token**, made as that user (Settings, Applications), with these
   permissions and no others: *repository* read and write, *issue* read and
   write, *user* read, *organization* read, *misc* read. CI's smoke test runs
   Renovate with exactly these. It goes in the vault as `vault_renovate_token`.
3. **A GitHub token** for `vault_renovate_github_com_token`: fine-grained,
   *Public repositories* (read-only), nothing else.
4. **Each repository** it should keep current: the bot as a collaborator with
   *Write*, a `renovate.json`, and branch protection on `main` that requires
   its CI checks first, since Renovate merges CI tooling updates itself.

Renovate does a pass every hour (`RUN_EVERY_SECONDS`), and logs each one:
`docker logs renovate-renovate-1` on Nexus. A pass that runs over two hours
shows the container as unhealthy.

Renovate refuses requests to private addresses
(`RENOVATE_INTERNAL_HOST_ACCESS: block`), so no repository's settings or
package files can point it at a service on the LAN. Its Forgejo endpoint is
always allowed, and so is each host `RENOVATE_HOST_RULES` names:
`forgejo.holderhub.net`, Forgejo's registry, which resolves to Nexus's LAN
address. An image on another LAN host needs its name added there. Until then,
Renovate logs `Blocked HTTP request to an internal host` and leaves that
image alone.

## Updates

Renovate ([`renovate.json`](renovate.json)) keeps every image pinned by tag
and digest, and proposes each update as a pull request: one per stack.
**No image update merges itself**; only CI tooling does. Major updates wait for
approval on the dependency dashboard.

- **Updates wait 3 days** after their release, so a broken release is
  usually replaced before it reaches a pull request. Only Docker Hub tells
  Renovate when an image was published, and a tag pushed there again starts
  the 3 days again: the Minecraft server's `latest`, rebuilt often, can take
  longer. Images on GHCR, lscr.io and codeberg.org have no date. Renovate 42
  and later would hold them back for good, under *Pending Status Checks* on
  the dependency dashboard; `minimumReleaseAgeBehaviour: timestamp-optional`
  has Renovate propose them as soon as it finds them instead. To wait on
  one, leave its pull request open.
- **Renovate pushes its branches with git**, not through GitHub's API
  (`platformCommit: disabled`). This repository's commit IDs are SHA-256.
  Renovate's API path reads them with a pattern made for 40-character IDs,
  finds no changed file, and creates no branch: every update would stay
  under *Other Branches* on the dependency dashboard and never become a pull
  request. The cost is small: Renovate's own commits lose GitHub's
  *Verified* mark, but the squash merge onto `main` is still signed by
  GitHub. Remove the setting once Renovate reads SHA-256 IDs there.
- **Images with no version tag for what Nexus runs** are pinned by digest on
  their moving tag (`latest`, or `main` for ip-valet): Baïkal, LibreSpeed,
  cloudflare-ddns, the Minecraft server and ip-valet. Each new digest is a
  pull request.
- **Immich's server and machine learning** move together; its database image
  only by hand, with Immich's release notes.
- **Postgres** never jumps a major version: that needs a dump and restore.
- **The authentik outpost** follows authentik itself: merge
  authentik-server's update first.
- **step-ca's image** is [`step-ca/Dockerfile`](step-ca/Dockerfile): Renovate
  proposes new step-ca releases there, and
  [`step-ca-image.yml`](.github/workflows/step-ca-image.yml) publishes the
  image when the change reaches `main`. It checks that step-ca runs with no
  capabilities and `no-new-privileges`, the reason the image exists.
- **Forgejo**: a major version waits for approval like any other; read its
  release notes first, as its first start migrates the database.
- **Renovate's own image** is proposed once a week, on Monday morning: it
  releases several times a day.

## Adding a stack

1. A directory with its `compose.yaml`, following "Compose Stacks for
   infra-ansible" and the checks in
   [`ci/check-compose.sh`](ci/check-compose.sh), which pick up any directory
   with a compose file. A container that holds a secret, or whose image
   runs as 1000, gets a uid and gid of its own: the next in infra-ansible's
   AGENTS.md ("Service uids"), listed there and in `own_uid` in
   `ci/check-compose.sh`, and owning its datasets' directories. Set by
   `user:`, it mounts its volumes with `nocopy`: Docker would give an empty
   dataset directory the image's owner.
2. Its smoke test: add it to the matrix in
   [`.github/workflows/ci.yml`](.github/workflows/ci.yml), and checks of
   what it does to [`ci/smoke-test.sh`](ci/smoke-test.sh).
3. Behind Traefik: its network in Nexus's networks file in infra-ansible,
   declared external here. Sending notifications: its network to Apprise
   ([Connecting an application](#connecting-an-application)).
4. Its entry in Nexus's inventory, with `path: <directory>` and its datasets
   (on the scratch disk: `mounts` and `host_dirs`), then
   `infra-run sync nexus`. infra-ansible's `docs/firewall.md` gets any new
   connection in the same change.

## CI

Every pull request runs [`.github/workflows/ci.yml`](.github/workflows/ci.yml),
whose checks `Lint`, `Compose config` and `Smoke test` are the required ones
in [`.github/rulesets/main.json`](.github/rulesets/main.json):

- **Lint**: yamllint, shellcheck, actionlint and zizmor, at the versions and
  hashes pinned in [`ci/requirements.txt`](ci/requirements.txt).
- **Compose config**: [`ci/check-compose.sh`](ci/check-compose.sh), static
  checks of every stack. Seconds; starts nothing.
- **Smoke test**: [`ci/smoke-test.sh`](ci/smoke-test.sh), one job per stack:
  it deploys the stack as infra-ansible does (dataset directories, secrets as
  files, Traefik's networks), waits until every container is healthy, checks
  there is no anonymous volume and that Traefik's network reaches each routed
  service, checks what the stack is for, and stops it. Three stacks need what
  only Nexus reaches (authentik, Cloudflare with a real token, ip-valet's API
  and the router) and are checked statically only:
  authentik-proxy-outpost, cloudflareddns and ipvalet. Where a runner lacks
  Nexus's hardware, `ci/overlays/<stack>.yaml` takes it out (GPU, disks), and
  Minecraft runs a plain server instead of the modpack. Apprise's overlay
  stands in for the private stacks' networks. Renovate's starts
  Forgejo first, with a bot, its token and a repository holding an old image,
  and checks that a pass opens a pull request there.

Locally, with Docker, on a disposable machine only (the smoke test writes
under `/mnt` and `/srv/secrets`, and refuses where `/mnt/nvmepool` is not its
own):

```bash
ci/check-compose.sh
```

```bash
ci/smoke-test.sh apprise bytedav
```

`KEEP_RUNNING=1` leaves the stacks running, `SKIP_PULL=1` uses the images
already present, and `DOCKERHUB_MIRROR=mirror.gcr.io` pulls Docker Hub's
images (same digests) from a mirror when Docker Hub rate-limits the machine.
