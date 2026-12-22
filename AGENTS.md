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
oracle-cloud-1/          Terraform and compose stacks for the remote Oracle Cloud VM
```

Current in-repo compose stacks:

- `apollo/pterodactyl-panel`
- `apollo/shoka`
- `dionysus/kikoeru`
- `oracle-cloud-1/authentik`
- `oracle-cloud-1/docker-proxy`
- `oracle-cloud-1/gatus`
- `oracle-cloud-1/ntfy`
- `oracle-cloud-1/traefik`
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
| `omoikane` (192.168.50.3)          | `homelab` | `jan`    | Traefik, Authelia (being replaced by `oracle-cloud-1`), Redis, socket-proxy, vikunja, vaultwarden + backup, mealie, fireflyiii, speedtest-tracker, actualbudget, portainer (server), wallos, dozzle, glance, lanraragi, crontab-ui, it-tools, 4× cloudflare-ddns |
| `dionysus` (192.168.50.5)          | `homelab` | `jan`    | calibre, kikoeru, radarr, lidarr, bazarr, sonarr, jellyfin, jellyseerr, jackett, syncthing, portainer (agent), prowlarr, whisparr, 3× qbittorrent, lanraragi, stash, flaresolverr, 2× sabnzbd, traefik-kop, socket-proxy                                         |
| `aphrodite` (192.168.50.7)         | `homelab` | `jan`    | plex, tautulli, traefik-kop, socket-proxy                                                                                                                                                                                                                        |
| `apollo` (192.168.50.21)           | `homelab` | `jan`    | shoka, Pterodactyl panel, traefik-kop, socket-proxy                                                                                                                                                                                                              |
| `pnode1` (192.168.50.22)           | `homelab` | `jan`    | Pterodactyl Wings, traefik-kop, socket-proxy                                                                                                                                                                                                                     |
| `oracle` (141.144.207.253)         | `cloud`   | `ubuntu` | Old cloud VM; being replaced by `oracle-cloud-1`                                                                                                                                                                                                                 |
| `oracle-cloud-1` (141.148.233.201) | `cloud`   | `ubuntu` | Remote point for the homelab. Docker is installed; Authentik, ntfy, Gatus, Traefik, and docker-proxy stacks are in the repo but not yet deployed.                                                                                                              |

## Networking, DNS, and auth

- Primary domain: `vanlook.dev`. `DDN=vanlook.dev` is set system-wide in `/etc/environment` by Ansible (not in each compose file) and interpolated into compose/Traefik rules.
- Public services use `<service>.vanlook.dev` and go through Cloudflare.
- `<service>.home.vanlook.dev` is LAN-only.
- Traefik currently runs on `omoikane` (Redis at `192.168.50.3:6379`). Non-`omoikane` hosts publish Traefik labels via `traefik-kop`; `apollo/pterodactyl-panel`, `dionysus`, `aphrodite`, and `pnode1` use this pattern.
- Forward auth is currently `authelia@file` in Traefik labels. `oracle-cloud-1` is intended to take over auth with Authentik; update labels/docs when that migration happens.
- Planned remote access: services on `oracle-cloud-1` will be publicly reachable through Traefik + port forwarding; SSH to the VM will go through Tailscale.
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
- The VM currently has Docker installed; the Authentik, ntfy, and Gatus stacks are defined in the repo but not deployed yet.

## Conventions

- Compose services generally use `restart: unless-stopped`, `TZ=Europe/Brussels` (or explicit UTC), and `networks: [proxy]` where applicable. Traefik routing is defined with container labels; `.home.${DDN}` is LAN-only.
- Keep `.env.example` in sync with required variables; all repo comments and docs are in English.
- Add comments only when absolutely necessary or for very important information (e.g. the host prerequisites in `pterodactyl-node-1/wings/compose.yml`); do not restate obvious configuration.
- Pterodactyl node order matters: start `docker-proxy` first (creates the external `socket` network), then `traefik-kop`, then `wings`. Wings uses the socket proxy via `DOCKER_HOST=tcp://dockerproxy:2375`.
- Portainer runs on `omoikane` (server) and `dionysus` (agent), but stack files are currently edited manually on hosts/scp; migrate toward git where practical.
- `pterodactyl-node-1/old/` is archival only.
- On `oracle-cloud-1`, start order is `docker-proxy` (creates the `socket` network), then `traefik` (creates the `proxy` network), then the remaining stacks.

## Validation

Use the lightest relevant check before finishing:

- Ansible: `ansible-lint` from `ansible/` when available; `ansible-playbook --syntax-check playbooks/<name>.yml`.
- Compose: `docker compose config` from the stack directory (with the local `.env` present if needed) — do not print resulting secrets.
- Terraform: from `oracle-cloud-1/`, `terraform fmt -check -diff`, `terraform init -backend=false`, `terraform validate`; run `terraform plan` only when appropriate and never `apply` without asking.
- There is no application test suite in this repo.
