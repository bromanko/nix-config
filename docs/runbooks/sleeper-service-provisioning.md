# Runbook: Provision sleeper-service (Hetzner host for Michael and Withings MCP)

This runbook captures the repeatable flow to provision a new Hetzner machine and apply the `sleeper-service` NixOS config.

## Scope

- Create server in Hetzner Cloud
- Bootstrap NixOS on the machine
- Verify disk UUIDs and host settings
- Apply `nix-config` host config

## Prerequisites

- `hcloud` CLI authenticated (`HCLOUD_TOKEN` or configured context)
- SSH key named `Hetzner` present in Hetzner Cloud
- Local checkout of this repo (`~/Code/nix-config`)

## 1) Create the server

Use script defaults (Culture-themed name, US West, CPX11):

```sh
scripts/hetzner/create-server.sh
```

Default values:

- `SERVER_NAME=sleeper-service`
- `SERVER_TYPE=cpx11`
- `LOCATION=hil` (US West / Hillsboro)
- `SSH_KEY_NAME=Hetzner`

Override example:

```sh
SERVER_NAME=just-reading-instructions SERVER_TYPE=cpx22 scripts/hetzner/create-server.sh
```

## 2) Bootstrap NixOS

Run bootstrap against the server IPv4:

```sh
scripts/hetzner/bootstrap-nixos.sh <server-ip>
```

Notes:

- Script uses `nixos-infect` with `NO_SWAP=1` and `bootFs=/boot` for Hetzner CPX bootstrap compatibility.
- If no NixOS image was available, server is typically created as Debian first and then converted.

## 3) Confirm host config values

Check `lsblk -f` output and ensure UUIDs match host config:

- `hosts/nixos/x86_64-linux/sleeper-service/default.nix`
  - `fileSystems."/".device`
  - `fileSystems."/efi".device`

This host uses **legacy BIOS**, not UEFI. Keep `boot.loader.grub.enable = true`
and `boot.loader.grub.device = "/dev/sda"`. Updating systemd-boot on the EFI
partition does not update the boot path used by this server. Check the actual
firmware mode before changing bootloaders.

Also verify/adjust:

- `services.caddy.email`
- `services.caddy.virtualHosts."cal.bromanko.com"`
- `services.withings-mcp.domain`

## 4) Apply NixOS config

```sh
# First successful apply after bootstrap should include bootloader install:
INSTALL_BOOTLOADER=1 scripts/hetzner/apply-host-config.sh <server-ip> sleeper-service

# Subsequent applies:
scripts/hetzner/apply-host-config.sh <server-ip> sleeper-service
```

### Join the tailnet

The host config enables Tailscale but does not join a tailnet. After the first
apply, join it once and approve the login URL it prints:

```sh
ssh root@<server-ip> 'tailscale up'
ssh root@sleeper-service true   # confirm SSH works over the tailnet
```

### SSH is tailnet-only

`sshTailscaleOnly = true` in the host config closes port 22 on the public
interface, so every later `ssh`, apply, and deploy has to use the tailnet name
(`sleeper-service`) in place of `<server-ip>`. If Tailscale breaks on the host,
recover through the Hetzner web console.

When provisioning a new server, set `sshTailscaleOnly = false` for the first
apply, join the tailnet as above, then set it back to `true` and apply again
over the tailnet.

## 5) Configure offsite object-storage backups

Create backup upload environment file on the host:

```sh
ssh root@<server-ip> 'cat > /var/lib/michael/backup-upload.env <<EOF
AWS_ACCESS_KEY_ID=<key>
AWS_SECRET_ACCESS_KEY=<secret>
AWS_REGION=us-east-1
MICHAEL_BACKUP_S3_BUCKET=<bucket-name>
MICHAEL_BACKUP_S3_ENDPOINT=https://<s3-compatible-endpoint>
MICHAEL_BACKUP_S3_PREFIX=michael/sqlite
EOF
chown michael:michael /var/lib/michael/backup-upload.env
chmod 0600 /var/lib/michael/backup-upload.env'
```

If you're using AWS S3 directly, omit `MICHAEL_BACKUP_S3_ENDPOINT`.

## 6) Quick validation

```sh
ssh root@<server-ip> 'systemctl status caddy --no-pager'
ssh root@<server-ip> 'systemctl status michael --no-pager'
ssh root@<server-ip> 'systemctl status withings-mcp --no-pager'
ssh root@<server-ip> 'systemctl status michael-backup.timer --no-pager'
ssh root@<server-ip> 'systemctl start michael-backup.service'
ssh root@<server-ip> 'journalctl -u michael-backup -n 50 --no-pager'
```

`michael` and `withings-mcp` may be skipped or fail until app artifacts and env files are deployed (expected).

## 7) Deploy Michael app artifact (from app repo)

From `~/Code/michael`:

```sh
nix build .#michael-backend
rsync -avz --delete ./result/ root@<server-ip>:/var/lib/michael/releases/current/
ssh root@<server-ip> 'chown -R michael:michael /var/lib/michael/releases && ln -sfn /var/lib/michael/releases/current /var/lib/michael/current && systemctl restart michael'
```

Create `/var/lib/michael/env` with required runtime variables, then restart `michael`.

## 8) Deploy Withings MCP app artifact (from app repo)

From `~/Code/withings-mcp`:

```sh
PUBLIC_BASE_URL=https://withings.bromanko.com scripts/deploy root@<server-ip>
```

Create `/var/lib/withings-mcp/env` from `scripts/withings-mcp.env.example` with required Withings, Supabase, and encryption-secret variables before restarting `withings-mcp`.

## 9) Deploy Feedbin MCP

The personal Feedbin HTTP/OAuth service is enabled in the host configuration
and served at `https://feedbin.bromanko.com/mcp`. Its application wrapper
lives in `~/Code/feedbin-mcp`. After applying the host configuration:

```sh
cd ~/Code/feedbin-mcp
./deploy root@sleeper-service
```

SSH reaches the host by its tailnet name. It uses the 1Password SSH agent
configured in the user's SSH config. The deploy script
creates the encryption key on the server; no Feedbin password is placed in
Nix or shell configuration. Connect in ChatGPT using OAuth and complete the
Feedbin login for `hello@bromanko.com`.

Credentials and OAuth state are encrypted in `/var/lib/feedbin-mcp/state/`.
The separate key lives in `/var/lib/feedbin-mcp/env`. Keep both when backing
up or migrating. See the application's README for tests and rollback.
