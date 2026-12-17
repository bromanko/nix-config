{ inputs, lib, ... }:

{
  hm.programs.ssh.enable = true;
  hm.programs.ssh.enableDefaultConfig = false;
  modules = {
    nix.system.enable = "determinate";
    openssh.enable = true;
    shell = {
      agentSsh = {
        enable = true;
        publicKey = "ecdsa-sha2-nistp384 AAAAE2VjZHNhLXNoYTItbmlzdHAzODQAAAAIbmlzdHAzODQAAABhBP1Y0HZrO1tg9QmJ8F7i1cHHYn0MLmZ+k/e5rqgHV2ZeKzLT9tap/HZO8areCQVJiNeI7iutY3BYNAn5vmsIYdIB23xfIxbhAmc/59KgqjgxGw62gkyBIiegqz1wcTC1Ag== agent-ssh@secretive.skydive.local";
      };
      fish = {
        enable = true;
        extraPaths = [ "/opt/homebrew/bin" ];
      };
      git.enable = true;
      jujutsu.enable = true;
    };
    homebrew = {
      enable = true;
      prefix = "/opt/homebrew";
      casks = [
        "chatgpt"
        "cloudflare-warp"
        "google-chrome"
        "1password"
        "tailscale-app"
      ];
    };
  };

  # Leave manually installed apps alone during unattended switches.
  homebrew.onActivation.cleanup = lib.mkForce "none";

  # Keep the plist stable so a switch doesn't unload its own launchd job.
  environment.etc."skydive-update.sh".source = ./update.sh;
  environment.etc."skydive-revision".text = inputs.self.rev or "local";
  launchd.daemons.skydive-update.serviceConfig = {
    Label = "org.nix-darwin.skydive-update";
    ProgramArguments = [
      "/bin/bash"
      "/etc/skydive-update.sh"
    ];
    RunAtLoad = true;
    StartInterval = 1800;
    StandardOutPath = "/var/log/skydive-update.log";
    StandardErrorPath = "/var/log/skydive-update.log";
  };
}
