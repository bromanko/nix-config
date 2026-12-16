# Skydive on arbitrary

Skydive is one persistent macOS VM. Launch it when needed. Shutting it down
preserves the guest disk and app sessions. Allow space for the macOS restore
image, installed OS, Nix store and apps before creating it.

## On arbitrary

Once this configuration is on main, apply the arbitrary configuration with
`rebuild!` to install Tart and the skydive command. Then run:

```sh
skydive create
skydive start
```

Creation downloads the latest macOS restore image and sets up 4 vCPUs, 8 GiB
of memory and a 100 GB virtual disk. Run create only once. `skydive start`
opens the Tart console and returns to the shell. You can close the terminal
while the VM runs. If the console doesn't appear, check `skydive status`
and `~/Library/Logs/skydive.log`.

## In the guest

Complete Setup Assistant with the short account name `bromanko`. Install
[Homebrew](https://brew.sh/) and [Determinate Nix](https://install.determinate.systems/),
then open a fresh terminal and run:

```sh
flake=github:bromanko/nix-config/main
nix build --refresh "$flake#darwinConfigurations.skydive.system"
sudo ./result/sw/bin/darwin-rebuild switch --flake "$flake#skydive"
```

Activation installs ChatGPT, Chrome, Cloudflare WARP, 1Password and Tailscale.
Complete WARP enrollment, app sign-ins and macOS permission prompts in the
guest console. SSH uses the repository's
default authorized public key. No new credentials are provisioned.

## Day-to-day use

- `skydive status` shows the VM configuration and power state.
- `skydive ssh` opens a guest shell. SSH requires the matching key on arbitrary.
- `skydive update` asks launchd to check main now. It returns before the job finishes.
- `skydive rebuild` runs a foreground switch even if main hasn't changed.
- Shut down from the Apple menu when possible. `skydive stop` can force a stop after a timeout.

The guest checks main at boot and every 30 minutes. Each new commit can
execute code as root. The job uses the committed flake.lock and retries
failed updates on the next check. Inspect it from the guest with:

```sh
cat /run/current-system/etc/skydive-revision
sudo tail -50 /var/log/skydive-update.log
```

To hold a previous generation while fixing main, run these inside the guest:

```sh
sudo launchctl disable system/org.nix-darwin.skydive-update
sudo launchctl bootout system/org.nix-darwin.skydive-update
sudo darwin-rebuild --rollback
```

Nix rollback does not restore Homebrew applications or user data. After
fixing main, run `sudo launchctl enable system/org.nix-darwin.skydive-update`
and restart the guest.
