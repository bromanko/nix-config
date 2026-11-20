{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:

let
  brewPrefix = "/opt/homebrew";
  brewPath = "${brewPrefix}/bin";
  secretspecStateDir = "${config.hm.home.homeDirectory}/.local/state/secretspec";
  secretspecCacheIdentity = "${secretspecStateDir}/cache-identity";

  github1PasswordPublicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPzLxgUGkWXC/Hkvuxv4rsJfFYrYq1S16DouIXRXD2Ia";
  grayAreaPublicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDhMuyTBj/2cYLaBjtdi5nZHwm281C51LogGRhG8A7mt";
  github1PasswordIdentityFile = "~/.ssh/github-1password.pub";
  grayAreaIdentityFile = "~/.ssh/gray-area.pub";
  onePasswordSshAgent = ''"${config.modules.shell."1password".sshSocketPath}"'';

  onePasswordIdentity = identityFile: {
    IdentityFile = [ identityFile ];
    IdentityAgent = [ onePasswordSshAgent ];
    IdentitiesOnly = true;
  };

  github1PasswordIdentity = onePasswordIdentity github1PasswordIdentityFile;
  grayAreaIdentity = onePasswordIdentity grayAreaIdentityFile;

  grayAreaSsh = pkgs.writeShellScriptBin "gray-area" ''
    set -euo pipefail

    exec ${pkgs.openssh}/bin/ssh gray-area "$@"
  '';

  grayAreaSshAttach = pkgs.writeShellScriptBin "gray-area-attach" ''
    set -euo pipefail

    escaped_args=()
    for arg in "$@"; do
      printf -v escaped_arg "%q" "$arg"
      escaped_args+=("$escaped_arg")
    done

    attach_command="et-attach"
    if (( ''${#escaped_args[@]} > 0 )); then
      attach_command+=" ''${escaped_args[*]}"
    fi

    exec ${pkgs.openssh}/bin/ssh -t gray-area "$attach_command"
  '';

  # Rex Beta bundles its CLI inside the app instead of installing it on PATH.
  rexCli = pkgs.writeShellScriptBin "rex" ''
    exec "/Applications/Rex Beta.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex" "$@"
  '';
in
with lib;
with lib.my;
{
  # Only allow SSH via 1Password key
  authorizedKeys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPzLxgUGkWXC/Hkvuxv4rsJfFYrYq1S16DouIXRXD2Ia 1Password"
  ];

  modules = {
    nix = {
      system.enable = "determinate";
      dev.enable = true;
    };
    homeage = {
      enable = true;
    };
    shell = {
      commonPkgs.enable = true;
      ssh = {
        enable = true;
        envForwarding = {
          enable = true;
          hosts = [ "gray-area" ];
        };
      };
      openssh.enable = true;
      # Prompt-free Secure Enclave key for coding agents. The key lives in
      # Secretive on this machine only; recreate it and update publicKey after
      # a reinstall.
      agentSsh = {
        enable = true;
        publicKey = "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBCrUHneTXrGuNs57sO31uNPCXLQXLU8gPEC6OKyu52CUSX8JflmnS72bJB12C2MRgd6AsRZCkY905rJHphHkwnY= agent@arbitrary";
      };
      fish = {
        enable = true;
        extraPaths = [
          "$HOME/bin"
          "$HOME/.config/emacs/bin"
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
      llm.enable = true;
      gemini.enable = true;
    };
    desktop = {
      fonts.enable = true;
      dictionaries.enable = true;
      apps = {
        raycast.enable = true;
        zen.enable = true;
        "1Password".enable = true;
        vscode.enable = true;
        claude.enable = true;
        multitouch.enable = true;
        omniwm.enable = true;
        screencast = {
          enable = true;
          keycastr.enable = true;
          loom.enable = true;
        };
        aerospace = {
          enable = false;
          jankyBorders.enable = false;
          windowRules = [
            {
              "if".app-id = "app.zen-browser.zen";
              run = "move-node-to-workspace 1";
            }
            {
              "if".app-id = "dev.zed.Zed-Preview";
              run = "move-node-to-workspace 2";
            }
            {
              "if".app-id = "com.mitchellh.ghostty";
              run = "move-node-to-workspace 3";
            }
            {
              "if".app-id = "com.apple.MobileSMS";
              run = "move-node-to-workspace 4";
            }
            {
              "if".app-id = "com.apple.mail";
              run = "move-node-to-workspace 4";
            }
            {
              "if".app-id = "com.openai.codex";
              run = "move-node-to-workspace 5";
            }
            {
              "if".app-id = "com.anthropic.claudefordesktop";
              run = "move-node-to-workspace 5";
            }
            {
              "if" = {
                app-id = "com.raycast.macos";
                window-title-regex-substring = "AI Chat";
              };
              run = "move-node-to-workspace 5";
            }
            {
              "if".app-id = "com.apple.finder";
              run = "move-node-to-workspace 6";
            }
            {
              "if".app-id = "com.apple.Music";
              run = "move-node-to-workspace 7";
            }
          ];
        };
      };
    };
    dev = {
      elixir.enable = true;
      idea.enable = true;
      psql.enable = true;
      secretspec = {
        enable = true;
        package = pkgs.callPackage ../../../packages/secretspec.nix { };
        # Per-user vault selection; the Scherzo repository owns cache policy.
        settings.defaults.providers.useful_machinery_dev_vault = "onepassword://usefulmachinery.1password.com@SecretSpec Development";
      };
      docker.enable = true;
      nodejs.enable = true;
      claude-code.enable = true;
      codex = {
        enable = true;
        # Installed through Homebrew's prebuilt cask instead of built by Nix.
        package = null;
      };
      pi = {
        enable = true;
        claudeCodeUse.enable = true;
      };
      lima.enable = true;
      "secret-proxy" = {
        enable = true;
        namespaces = [
          "michael"
          "scherzo"
        ];
        contextLens.enable = true;
      };
      context-lens.enable = true;
    };
    term = {
      ghostty.enable = true;
      tmux.enable = true;
    };
    editor = {
      default = "nvim";
      visual = "zed-preview -w";
      neovim.enable = true;
      zed.enable = true;
    };

    openssh = {
      enable = true;
      tailscaleOnly = true;
      envForwarding.enable = true;
    };

    homebrew = {
      enable = true;
      prefix = brewPrefix;
      taps = [
        {
          name = "deskflow/tap";
          trusted = true;
        }
        {
          name = "entireio/tap";
          trusted = true;
        }
      ];
      casks = [
        "anki"
        "badgeify"
        "deskflow"
        "discord"
        "entireio/tap/entire"
        "betterdisplay"
        "fantastical"
        "figma"
        "google-chrome"
        "hazeover"
        "homerow"
        "iina"
        "istat-menus"
        "linear"
        "lunar"
        "signal"
        "usenapp"
        "utm"
        "crystalfetch"
        "calibre"
        # Homebrew's chatgpt cask is the new all-in-one ChatGPT/Codex desktop app.
        "chatgpt"
        # The codex cask installs the official prebuilt CLI binary.
        "codex"
        "obsidian"
        "sony-ps-remote-play"
        "tailscale-app"
        "copilot-money"
      ];
      masApps = {
        Keynote = 409183694;
        Numbers = 409203825;
        Pages = 409201541;
        Reeder = 6475002485;
        Xcode = 497799835;
      };
    };
  };
  # Rex stores its selected theme in macOS preferences; the import itself is
  # one-time via Rex's Import Theme File command.
  system.defaults.CustomUserPreferences."com.superlogical.rex" = {
    "Workspace.appearance" = "dark";
    "Workspace.interfaceStyle" = "useTheme";
    "Workspace.showsKeySequenceHints" = true;
  };

  hm = {
    xdg.configFile."rex/init.lua".source = ../../../configs/rex/init.lua;
    xdg.configFile."rex/themes/Catppuccin Mocha".source = ../../../configs/rex/themes/catppuccin-mocha;

    home = {
      packages =
        (with pkgs; [
          slack
          tailscale
          my.bartender-golden-gate
          my.linear-cli
          my.tldx
          my.sprite
          my.ticket
          my.chrome-devtools-mcp
          devenv
          podman
        ])
        ++ [
          grayAreaSsh
          grayAreaSshAttach
          rexCli
        ];

      file = {
        ".ssh/github-1password.pub".text = "${github1PasswordPublicKey}\n";
        ".ssh/gray-area.pub".text = "${grayAreaPublicKey}\n";
      };
    };

    programs.jujutsu.settings.ui.editor = "nvim";
    programs.ssh.settings = {
      github = github1PasswordIdentity // {
        header = "Host github.com";
        HostName = "github.com";
        User = "git";
      };

      gray-area = grayAreaIdentity // {
        User = config.user.name;
      };

      hetzner = github1PasswordIdentity // {
        header = "Host hetzner sleeper-service";
      };
    };
  };
}
