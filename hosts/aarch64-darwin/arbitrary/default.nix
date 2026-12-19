{
  config,
  options,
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

  # Secretive #897 fixes Secure Enclave access while locked. Switch back to
  # the cask when it ships. This signed CI artifact expires 2027-03-19.
  secretiveZip = pkgs.fetchurl {
    url = "https://nightly.link/maxgoedjen/secretive/actions/runs/50463111880/Secretive.zip";
    hash = "sha256-RxfApQJfaLvhSKESQmGV443I9zim/mALO2F5VQV8f2A=";
  };

  cornixInfo = pkgs.writeText "cornix-info.plist" (
    lib.generators.toPlist { escape = true; } {
      CFBundleIdentifier = "org.nixos.cornix-reconnect";
      CFBundleName = "Cornix Reconnect";
      NSBluetoothAlwaysUsageDescription = "Reconnect your Cornix keyboard when the display wakes.";
    }
  );
  cornixReconnect = pkgs.runCommandCC "cornix-reconnect" { } ''
    mkdir -p "$out/bin"
    $CC -fobjc-arc -O2 -Wall -framework AppKit -framework CoreBluetooth \
      -Wl,-sectcreate,__TEXT,__info_plist,${cornixInfo} \
      ${./cornix-reconnect.m} -o "$out/bin/cornix-reconnect"
  '';

  grayAreaPublicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDhMuyTBj/2cYLaBjtdi5nZHwm281C51LogGRhG8A7mt";
  grayAreaIdentityFile = "~/.ssh/gray-area.pub";
  onePasswordSshAgent = ''"${config.modules.shell."1password".sshSocketPath}"'';

  onePasswordIdentity = identityFile: {
    IdentityFile = [ identityFile ];
    IdentityAgent = [ onePasswordSshAgent ];
    IdentitiesOnly = true;
  };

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
  # Uninstall normally before brew bundle --zap can trash Secretive's containers.
  system.activationScripts.homebrew.text =
    lib.mkIf (config.modules.shell.agentSsh.secretivePackage != null) (lib.mkBefore ''
      if [ -d "${brewPrefix}/Caskroom/secretive" ]; then
        /usr/bin/sudo -H -u ${lib.escapeShellArg config.user.name} ${brewPath}/brew uninstall --cask secretive || exit 1
      fi
    '');

  launchd.user.agents.cornix-reconnect.serviceConfig = {
    ProgramArguments = [ "${cornixReconnect}/bin/cornix-reconnect" ];
    KeepAlive = true;
    RunAtLoad = true;
    StandardErrorPath = "${config.hm.home.homeDirectory}/Library/Logs/cornix-reconnect.log";
  };

  # Keep personal MagicDNS available while WARP handles the Mac's default DNS.
  environment.etc."resolver/taila4c455.ts.net" = {
    text = "nameserver 100.100.100.100\n";
    # Adopt the identical resolver file installed during the local test.
    knownSha256Hashes = [ "18a545f27f03e6b5fc7ad0ab9ae6a8ca321a1740cee35253fdb238ec916219be" ];
  };

  # Manage only the search suffix; WARP and DHCP supply the DNS servers.
  system.activationScripts.postActivation.text = lib.mkAfter ''
    networkServices=$(/usr/sbin/networksetup -listallnetworkservices)
    for service in "Wi-Fi" "USB 10/100/1G/2.5G/5G LAN"; do
      if /usr/bin/grep -Fxq "$service" <<< "$networkServices"; then
        /usr/sbin/networksetup -setsearchdomains "$service" taila4c455.ts.net
      fi
    done
  '';

  # Only allow SSH via 1Password key
  authorizedKeys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPzLxgUGkWXC/Hkvuxv4rsJfFYrYq1S16DouIXRXD2Ia 1Password"
  ];

  modules = {
    nix = {
      system.enable = "determinate";
      dev.enable = true;
      caches = {
        extraSubstituters =
          options.modules.nix.caches.extraSubstituters.default
          + " https://workshop-nix-cache.umlab.dev"
          + " https://codex-cli.cachix.org";
        extraTrustedPublicKeys =
          options.modules.nix.caches.extraTrustedPublicKeys.default
          + " um-workshop-darwin-1:LhNv6Bdx02AadmongOxt8yCaxAU4mgQlJMjhiOXaVTY="
          + " codex-cli.cachix.org-1:1Br3H1hHoRYG22n//cGKJOk3cQXgYobUel6O8DgSing=";
      };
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
        secretivePackage = pkgs.runCommand "secretive-nightly-2026-12-19" { } ''
          mkdir -p "$out/Applications"
          ${pkgs.unzip}/bin/unzip -q ${secretiveZip} -d "$out/Applications"
        '';
        publicKey = "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBIOYVLVZHlTc5UU9PCOVxnpVooIFtTYuytwn/BmTg56hagDKGhb88YD+nvPTiOrKrF7gN4fnBoU6lBkrphv2tlg= agent@arbitrary";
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
          name = "openai/tools";
          trusted = true;
        }
        {
          name = "deskflow/tap";
          trusted = true;
        }
        {
          name = "entireio/tap";
          trusted = true;
        }
        {
          name = "zigaowang/tap";
          trusted = true;
        }
      ];
      brews = [ "openai/tools/tart" ];
      casks = [
        "anki"
        "antigravity"
        "badgeify"
        "cloudflare-warp"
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
        "netnewswire"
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
        "zigaowang/tap/zigzag"
      ];
      masApps = {
        Keynote = 409183694;
        Numbers = 409203825;
        Pages = 409201541;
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
          llm-agents.antigravity-cli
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
          (pkgs.writeShellScriptBin "skydive" (builtins.readFile ../../../scripts/skydive))
          grayAreaSsh
          grayAreaSshAttach
          rexCli
        ];

      file.".ssh/gray-area.pub".text = "${grayAreaPublicKey}\n";
    };

    programs.jujutsu.settings.ui.editor = "nvim";
    programs.ssh.settings = {
      "github.com".IdentityAgent = [ onePasswordSshAgent ];

      gray-area = grayAreaIdentity // {
        User = config.user.name;
      };

      hetzner = onePasswordIdentity "~/.ssh/github-bromanko.pub" // {
        header = "Host hetzner sleeper-service";
      };
    };
  };
}
