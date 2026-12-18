{ lib, pkgs, ... }:

let
  brewPrefix = "/opt/homebrew";
  brewPath = "${brewPrefix}/bin";
in
{
  # Only allow SSH via the Gray Area key in the 1Password SSH agent, plus the
  # prompt-free key coding agents on arbitrary use (modules.shell.agentSsh).
  authorizedKeys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDhMuyTBj/2cYLaBjtdi5nZHwm281C51LogGRhG8A7mt Gray Area"
    "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBBek0EIm35XrA0SOwZvMaj+QX0zMqS9Fql8HO5FhXBOPHpPrRYmWZgEjsQD0mBjuqZqgbHBkX7ZfLFft/rGWB4Y= hello@bromanko.com"
    "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBCrUHneTXrGuNs57sO31uNPCXLQXLU8gPEC6OKyu52CUSX8JflmnS72bJB12C2MRgd6AsRZCkY905rJHphHkwnY= agent@arbitrary"
  ];

  # Keep this machine reachable over Tailscale for SSH.
  power.sleep.computer = "never";

  modules = {
    services = {
      jellyfin.enable = true;
      tubearchivistRetention.enable = true;
    };

    nix = {
      system.enable = "determinate";
      dev.enable = true;
    };
    homeage = {
      enable = true;
      file."github-scherzo-agent" = {
        source = ../../../configs/ssh/github-scherzo-agent.age;
        symlinks = [ "$HOME/.ssh/github-scherzo-agent" ];
      };
      file."secret-proxy-service-account-token" = {
        source = ../../../configs/secret-proxy/service-account-token.age;
      };
    };
    shell = {
      commonPkgs.enable = true;
      ssh = {
        enable = true;
        envForwarding = {
          enable = true;
          hosts = [ "arbitrary" ];
        };
      };
      openssh.enable = true;
      fish = {
        enable = true;
        extraPaths = [
          "$HOME/bin"
          brewPath
        ];
      };
      bat.enable = true;
      git.enable = true;
      jujutsu.enable = true;
      starship.enable = true;
      fzf.enable = true;
      direnv.enable = true;
      exa.enable = true;
      fd.enable = true;
    };
    desktop = {
      fonts.enable = true;
      apps = {
        raycast.enable = true;
        zen.enable = true;
        "1Password".enable = true;
        dealmail.enable = true;
      };
    };
    dev = {
      docker.enable = true;
      claude-code.enable = true;
      pi = {
        enable = true;
        claudeCodeUse.enable = true;
      };
      lima = {
        enable = true;
        sshAgentBridge = {
          enable = true;
          identityFiles = [ ".ssh/github-scherzo-agent" ];
        };
      };
      "secret-proxy" = {
        enable = true;
        provider = "serviceAccount";
        namespaces = [
          "michael"
          "scherzo"
        ];
        serviceAccount.environments = {
          default = "23cige3iryi55h4p2h5pmqcppa";
          michael = "jzrtussqcnihcskljt5vcpl5ey";
          scherzo = "6yr7tvsgkqeipnpaorm2kmbubu";
        };
      };
    };
    term = {
      ghostty.enable = true;
      tmux.enable = true;
    };
    editor = {
      default = "nvim";
      visual = "nvim";
      neovim.enable = true;
      zed.enable = true;
    };
    openssh = {
      enable = true;
      envForwarding.enable = true;
    };

    homebrew = {
      enable = true;
      prefix = brewPrefix;
      taps = [
        "homebrew/services"
      ];
      casks = [
        "betterdisplay"
        "google-chrome"
        "istat-menus"
        "jordanbaird-ice"
      ];
      masApps = {
        Tailscale = 1475387142;
        Xcode = 497799835;
      };
    };
  };
  hm = {
    home = {
      packages = with pkgs; [
        tailscale
        devenv
      ];
    };

    programs.ssh.settings.github-scherzo-agent = {
      IdentityFile = lib.mkForce [ "~/.ssh/github-scherzo-agent" ];
      IdentityAgent = "none";
      AddKeysToAgent = "no";
      BatchMode = "yes";
    };
  };
}
