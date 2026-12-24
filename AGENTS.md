# AGENTS.md — Homelab

Guidance for AI agents working in this repository. This is infrastructure/config, not application source code. Keep it in sync when hosts, stacks, or workflows change.

## Ground rules

- **Ask before live or destructive changes.** Read-only inspection is fine when needed, but ask the user before SSHing to apply changes, restarting/stopping services, rebooting, deleting data/volumes, or running Terraform apply.
- **Do not commit unless the user asks.** When asked, use [Conventional Commits](https://www.conventionalcommits.org/) (`type(scope): summary`).
- **Never expose secrets.** `.env`, `terraform.tfvars`, Terraform state, and OCI keys must not be printed, copied into chat, or committed. Keep `.env.example` files as placeholder documentation.
- **Keep `AGENTS.md` current.** When adding, moving, retiring, or changing a stack/host, update the affected section here in the same change.
- **When in doubt, ask the user.** There are no blanket bans beyond the above; prefer a short question over guessing.
- **Timezones:** use `Europe/Brussels` where possible; otherwise use `UTC`.

## Repository layout

```
ansible/                 inventory, group vars, playbooks, pinned roles
<host>/<stack>/          Docker Compose stack (compose.yml + .env.example)
<host>/                  Per-server config directory
oracle-cloud-1/          Terraform and compose stacks for the remote Oracle Cloud VM
```

Server directories: `apollo/`, `aphrodite/`, `dionysus/`, `omoikane/`, `oracle-cloud-1/`, and `pterodactyl-node-1/` (`pnode1`).

Current in-repo compose stacks:

- `apollo/pterodactyl-panel`
- `apollo/shoka`
- `dionysus/kikoeru`
- `omoikane/glance`
- `oracle-cloud-1/authentik`
- `oracle-cloud-1/docker-proxy`
- `oracle-cloud-1/gatus`
- `oracle-cloud-1/ntfy`
- `oracle-cloud-1/open-webui`
- `oracle-cloud-1/traefik`
- `oracle-cloud-1/vikunja`
- `pterodactyl-node-1/docker-proxy`
- `pterodactyl-node-1/traefik-kop`
- `pterodactyl-node-1/wings`

`pterodactyl-node-1/old/` is legacy reference only — do not deploy or edit it.

Many running stacks are still maintained directly on the hosts (not yet in git). Deployments currently happen either by editing on the remote host or editing locally and copying with `scp`. The intended direction is to manage as much as possible through this repo. When editing a host-only stack, add its `compose.yml` (and `.env.example`, never `.env`) to this repo when practical.

## Hosts

| Host                               | Group     | SSH user | Role / running services                                                                                                                                                                                                                                          |
| ---------------------------------- | --------- | -------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `pve1` (192.168.50.2)              | `proxmox` | `root`   | Proxmox host                                                                                                                                                                                                                                                     |
| `pve2` (192.168.50.40)             | `proxmox` | `root`   | Proxmox host                                                                                                                                                                                                                                                     |
| `omoikane` (192.168.50.3)          | `homelab` | `jan`    | Traefik, Authelia (being replaced by `oracle-cloud-1`), Redis, socket-proxy, vaultwarden + backup, mealie, fireflyiii, speedtest-tracker, actualbudget, portainer (server), wallos, dozzle, glance, lanraragi, crontab-ui, it-tools, 4× cloudflare-ddns |
| `dionysus` (192.168.50.5)          | `homelab` | `jan`    | calibre, kikoeru, radarr, lidarr, bazarr, sonarr, jellyfin, jellyseerr, jackett, syncthing, portainer (agent), prowlarr, whisparr, 3× qbittorrent, lanraragi, stash, flaresolverr, 2× sabnzbd, traefik-kop, socket-proxy                                         |
| `aphrodite` (192.168.50.7)         | `homelab` | `jan`    | plex, tautulli, traefik-kop, socket-proxy                                                                                                                                                                                                                        |
| `apollo` (192.168.50.21)           | `homelab` | `jan`    | shoka, Pterodactyl panel, traefik-kop, socket-proxy                                                                                                                                                                                                              |
| `pnode1` (192.168.50.22)           | `homelab` | `jan`    | Pterodactyl Wings, traefik-kop, socket-proxy                                                                                                                                                                                                                     |
| `oracle` (141.144.207.253)         | `cloud`   | `ubuntu` | Old cloud VM; being replaced by `oracle-cloud-1`                                                                                                                                                                                                                 |
| `oracle-cloud-1` (141.148.233.201) | `cloud`   | `ubuntu` | Remote point for the homelab; stacks live under `/home/ubuntu/containers`. Running: Traefik, Authentik (PostgreSQL/server/worker), Open WebUI, Vikunja, ntfy, Gatus, socket-proxy. SSH/deploy via Tailscale `100.107.189.52`. |

## Networking, DNS, and auth

- Primary domain: `vanlook.dev`. `DDN=vanlook.dev` is set system-wide in `/etc/environment` by Ansible (not in each compose file) and interpolated into compose/Traefik rules.
- Public services use `<service>.vanlook.dev` and go through Cloudflare.
- `<service>.home.vanlook.dev` is LAN-only.
- Traefik currently runs on `omoikane` (Redis at `192.168.50.3:6379`). Non-`omoikane` hosts publish Traefik labels via `traefik-kop`; `apollo/pterodactyl-panel`, `dionysus`, `aphrodite`, and `pnode1` use this pattern.
- `omoikane` Traefik forward auth is currently `authelia@file` in its own labels.
- `oracle-cloud-1` is deployed: Traefik, Authentik (PostgreSQL/server/worker), Open WebUI, Vikunja, ntfy, Gatus, and socket-proxy run under `/home/ubuntu/containers/<stack>`. `auth.vanlook.dev`, `ai.vanlook.dev`, `todo.vanlook.dev`, `ntfy.vanlook.dev`, and `status.vanlook.dev` are publicly routed through Traefik/Cloudflare. SSH/deploy access is over Tailscale (`ubuntu@100.107.189.52`); the Ansible inventory still lists the public IP.
- `oracle-cloud-1` Traefik uses static `oracle-cloud-1/traefik/traefik.yml` plus dynamic `oracle-cloud-1/traefik/dynamic.yml` via the file provider. Dashboard/API are disabled; INFO and access logs are enabled. The `authentik-forward-auth` middleware calls `http://authentik-server-1:9000/outpost.goauthentik.io/auth/traefik`; protected routers reference `authentik-forward-auth@file`.
- Authentik forward auth needs a higher-priority router on the protected app host for `Host(...) && PathPrefix(/outpost.goauthentik.io/)` pointing to `authentik@docker` (ntfy uses priority 15 vs the app router's 10). Authentik redirects the browser to `/outpost.goauthentik.io/...` on the protected app's external host, not directly to `auth.vanlook.dev`; without that router the request hits the app or loops through forward auth.
- Authentik custom blueprints live in `oracle-cloud-1/authentik/blueprints/`, mounted read-only at `/blueprints/custom` in the worker. Use numeric filename prefixes for intended order, but keep dependent entries in one blueprint: worker discovery order is not guaranteed across files. `10-mfa.yaml` enforces TOTP/WebAuthn enrollment on the default authentication flow; `20-ntfy.yaml` creates the ntfy proxy provider/application and assigns the provider to `authentik Embedded Outpost`; `30-open-webui.yaml` creates the `open-webui` OAuth2/OIDC provider and application; `40-vikunja.yaml` creates the `vikunja` OAuth2/OIDC provider and application.
- Open WebUI is routed at `https://ai.${DDN}` and uses native Authentik OIDC, not the shared forward-auth middleware. Its provider client ID is `open-webui`; the blueprint does not set `client_secret` (Authentik generates it), so copy the generated secret from Authentik to `OAUTH_CLIENT_SECRET` in `oracle-cloud-1/open-webui/.env`. Redirect URI is `https://ai.${DDN}/oauth/oidc/callback`.
- Vikunja is routed at `https://todo.vanlook.dev` (LAN alias `vikunja.home.${DDN}`) and uses native Authentik OIDC, not the shared forward-auth middleware. `40-vikunja.yaml` creates provider/client ID `vikunja`; redirect URI is `https://todo.vanlook.dev/auth/openid/authentik`. The generated provider secret belongs in `VIKUNJA_OIDC_CLIENT_SECRET` in `oracle-cloud-1/vikunja/.env`; data uses named volumes `vikunja-files` and `vikunja-db`.
- Authentik bootstrap (`AUTHENTIK_BOOTSTRAP_EMAIL`, `AUTHENTIK_BOOTSTRAP_PASSWORD_HASH` on the worker) only runs during initial setup. Single-quote the hash in `.env` so Compose does not expand `$` sequences. Changing `.env` later does not update `akadmin`; apply a validated hash to the existing user via `PasswordDevice.set_password_from_hash` (or use a recovery key).
- ntfy v2.38.4 has no native OIDC/SSO support; Authentik forward auth is its SSO integration. The ntfy provider uses `skip_path_regex: ^/v1/.*` so `/v1/health` remains reachable for Gatus and API clients use ntfy auth. Removing that exception without updating Gatus and ntfy auth will break health checks.
- Traefik ACME caveat: Cloudflare rejects staging origin certificates with HTTP 526. Keep `caServer` set to production for Cloudflare-proxied hosts; existing valid production certificates in `/acme/acme.json` keep serving even if `caServer` is staging, so changing the config alone does not prove renewal works. New subdomains fail with 526 until a production certificate is issued. Archive `/acme/acme.json` before testing staging issuance.
- Remote Docker hosts use a restricted Docker socket proxy instead of bind-mounting `/var/run/docker.sock` into application containers. On `oracle-cloud-1`, Traefik and Authentik's worker use `DOCKER_HOST=tcp://socket-proxy:2375` over the `socket` network.

## Ansible

Run from `ansible/` (`ansible.cfg` points at `inventory.yml`, roles in `roles/`).

- Host aliases in `inventory.yml` intentionally match `~/.ssh/config`; the SSH identity is supplied by the user's SSH config, not committed here.
- Groups: `proxmox` (`root`), `homelab` (`jan`), `cloud` (`ubuntu`).
- `playbooks/update.yml` targets `all`, asserts Debian family, runs `apt` dist-upgrade/autoremove/autoclean, and checks `/var/run/reboot-required`. Reboots are opt-in: `-e update_reboot=true`. **Always use `--limit <host>` for single-host runs** unless the user asks for a fleet update.
- `playbooks/docker.yml` targets `homelab:cloud` (Proxmox hosts are deliberately excluded), installs Docker via the pinned `geerlingguy.docker` role, and sets `DDN=vanlook.dev` in `/etc/environment`. `docker_users` comes from `group_vars/homelab.yml` (`jan`) and `group_vars/cloud.yml` (`ubuntu`). Without `--limit`, it includes both `oracle` and `oracle-cloud-1`.
- Roles are installed with `ansible-galaxy role install -r requirements.yml` and are gitignored. Bump versions deliberately.

## Terraform / cloud VM

`oracle-cloud-1/main.tf` provisions the remote VM on Oracle Cloud Infrastructure (OCI):

- `VM.Standard.A1.Flex`, default 2 OCPU / 12 GB (Always Free maximum), Ubuntu 24.04, 50 GB boot volume, ephemeral public IP.
- Creates its own VCN/subnet/IGW/route table/security list: public TCP 80/443, SSH 22 only from `ssh_allowed_cidrs`.
- Provider credentials come from `~/.oci/config` or `OCI_*` environment variables. Required Terraform vars: `tenancy_ocid`, `ssh_public_key`; optional `compartment_ocid` and overrides live in `terraform.tfvars` (gitignored).
- State is local to the directory (gitignored). Never commit state, plans, or `terraform.tfvars`.
- OCI free-tier constraints to respect: 2 OCPU / 12 GB A1 total, 200 GB block storage, 10 TB/month egress, home region only, and Oracle can reclaim idle instances. Avoid resizing past free limits or replacing the VM without being asked.
- Deployment state on the VM: `/home/ubuntu/containers/<stack>` holds deployed compose files, configs, and `.env` files (mode `600`, not committed). Copy tracked files from this repo with `tar`/`scp`; preserve remote `.env` secrets.
- `DDN` is set in `/etc/environment`, not in the stack `.env` files. Non-login SSH commands must source it (`set -a; . /etc/environment; set +a`) before `docker compose`, otherwise interpolation can fail or produce empty values.
- Running stacks: `docker-proxy`, `traefik`, `authentik`, `open-webui`, `vikunja`, `ntfy`, and `gatus`.

## Conventions

- Compose services generally use `restart: unless-stopped`, `TZ=Europe/Brussels` (or explicit UTC), and `networks: [proxy]` where applicable. Traefik routing is defined with container labels, except shared middleware in `oracle-cloud-1/traefik/dynamic.yml` loaded via the file provider; `.home.${DDN}` is LAN-only.
- Keep `.env.example` in sync with required variables; all repo comments and docs are in English.
- Add comments only when absolutely necessary or for very important information (e.g. the host prerequisites in `pterodactyl-node-1/wings/compose.yml`); do not restate obvious configuration.
- Pterodactyl node order matters: start `docker-proxy` first (creates the external `socket` network), then `traefik-kop`, then `wings`. Wings uses the socket proxy via `DOCKER_HOST=tcp://dockerproxy:2375`.
- Portainer runs on `omoikane` (server) and `dionysus` (agent), but stack files are currently edited manually on hosts/scp; migrate toward git where practical.
- `pterodactyl-node-1/old/` is archival only.
- On `oracle-cloud-1`, start order is `docker-proxy` (creates the `socket` network), then `traefik` (creates the `proxy` network), then the remaining stacks.

## Validation

Use the lightest relevant check before finishing:

- Ansible: `ansible-lint` from `ansible/` when available; `ansible-playbook --syntax-check playbooks/<name>.yml`.
- Compose: `docker compose config` from the stack directory (with the local `.env` present if needed) — do not print resulting secrets. On `oracle-cloud-1`, source `/etc/environment` first (`set -a; . /etc/environment; set +a`) so `${DDN}` resolves.
- Authentik blueprints: validate with `Importer.from_string(yaml).validate()` via the server's `python /manage.py shell`; validation rolls back and does not mutate the DB. Deploy blueprint changes by copying files under `oracle-cloud-1/authentik/blueprints/` to the worker mount and restarting/waiting for the worker; verify `BlueprintInstance.status` is `successful`.
- Terraform: from `oracle-cloud-1/`, `terraform fmt -check -diff`, `terraform init -backend=false`, `terraform validate`; run `terraform plan` only when appropriate and never `apply` without asking.
- There is no application test suite in this repo.
