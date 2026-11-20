{
  config,
  lib,
  pkgs,
  ...
}:

# A dedicated, prompt-free SSH key for coding agents (Claude Code, Codex, pi).
#
# Interactive shells keep using the personal key behind 1Password's approval
# prompt. Sessions that carry one of `markerVariables` get this key instead,
# for both SSH authentication and git commit signing.
#
# The private key is per-machine and never leaves it: only the public half is
# recorded here, and a missing or mismatched key is reported on every
# activation along with the steps to recreate it.

with lib;
with lib.my;
let
  cfg = config.modules.shell.agentSsh;
  onePassword = config.modules.shell."1password";
  homeDir = config.hm.home.homeDirectory;

  resolveTildePath = path: if hasPrefix "~/" path then homeDir + removePrefix "~" path else path;

  isSecretive = cfg.keystore == "secretive";
  hasKey = cfg.publicKey != null;
  publicKeyFile = "~/.ssh/agent-ssh.pub";
  socketPath = resolveTildePath cfg.socketPath;
  keyFile = resolveTildePath cfg.keyFile;

  # "<type> <base64>" without the trailing comment, for comparing keys.
  publicKeyBody = concatStringsSep " " (take 2 (splitString " " cfg.publicKey));

  # Exits 0 when the calling process belongs to an agent session. Kept as a
  # store script so `Match exec` does not depend on the login shell's syntax.
  isAgentSession = pkgs.writeShellScript "is-agent-session" ''
    [ -n "${concatMapStrings (name: "\${${name}:-}") cfg.markerVariables}" ]
  '';

  # git's gpg.ssh.program. Agent sessions sign with the agent key; everything
  # else falls through to the normal signing program.
  fallbackSigningProgram =
    if onePassword.enable && onePassword.sshSigningProgramPath != null then
      onePassword.sshSigningProgramPath
    else
      "${pkgs.openssh}/bin/ssh-keygen";

  signingProgram = pkgs.writeShellScript "agent-ssh-sign" ''
    set -euo pipefail

    if ! ${isAgentSession}; then
      exec ${escapeShellArg fallbackSigningProgram} "$@"
    fi

    # git runs `-Y sign -n git -f <key> [-U] <buffer>`. Verification calls
    # pass an allowed-signers file to -f and must go through untouched.
    is_sign=0
    previous=""
    for arg in "$@"; do
      if [[ "$previous" == "-Y" && "$arg" == "sign" ]]; then
        is_sign=1
      fi
      previous="$arg"
    done

    if [[ "$is_sign" == 0 ]]; then
      exec ${pkgs.openssh}/bin/ssh-keygen "$@"
    fi

    args=()
    while (( $# > 0 )); do
      case "$1" in
        -f)
          args+=(-f ${escapeShellArg (if isSecretive then resolveTildePath publicKeyFile else keyFile)})
          shift 2
          ;;
        -U)
          shift
          ;;
        *)
          args+=("$1")
          shift
          ;;
      esac
    done

    ${
      if isSecretive then
        ''
          # -U: the private key lives in the agent, -f names its public half.
          SSH_AUTH_SOCK=${escapeShellArg socketPath} exec ${pkgs.openssh}/bin/ssh-keygen -U "''${args[@]}"
        ''
      else
        ''
          exec ${pkgs.openssh}/bin/ssh-keygen "''${args[@]}"
        ''
    }
  '';

  createSteps =
    if isSecretive then
      ''
        1. Open Secretive.app (it must stay running as a login item).
        2. Create a key that does NOT require authentication.
        3. Copy its public key into modules.shell.agentSsh.publicKey for this host.
        4. Register that public key on GitHub (authentication, and signing if wanted)
           and on any host agents should reach, then rebuild.
      ''
    else
      ''
        1. ssh-keygen -t ed25519 -N "" -C agent -f ${keyFile}
        2. Copy ${keyFile}.pub into modules.shell.agentSsh.publicKey for this host.
        3. Register that public key on GitHub (authentication, and signing if wanted)
           and on any host agents should reach, then rebuild.
      '';

  warn = message: ''
    echo ${escapeShellArg "agent-ssh: ${message}"} >&2
    echo ${escapeShellArg createSteps} >&2
  '';

  keyCheck =
    if !hasKey then
      warn "no agent SSH key is declared for this host; agents will fall back to the personal key."
    else if isSecretive then
      ''
        if [[ ! -S ${escapeShellArg socketPath} ]]; then
          ${warn "Secretive's agent socket is missing, so the agent SSH key is unavailable."}
        elif ! SSH_AUTH_SOCK=${escapeShellArg socketPath} ${pkgs.openssh}/bin/ssh-add -L 2>/dev/null \
          | ${pkgs.gnugrep}/bin/grep -qF ${escapeShellArg publicKeyBody}; then
          ${warn "the declared agent SSH key is not in Secretive on this machine; recreate it."}
        fi
      ''
    else
      ''
        if [[ ! -f ${escapeShellArg keyFile} ]]; then
          ${warn "the agent SSH key file ${keyFile} is missing; recreate it."}
        elif ! ${pkgs.openssh}/bin/ssh-keygen -y -P "" -f ${escapeShellArg keyFile} 2>/dev/null \
          | ${pkgs.gnugrep}/bin/grep -qF ${escapeShellArg publicKeyBody}; then
          ${warn "${keyFile} does not match the declared agent SSH key; recreate it."}
        fi
      '';
in
{
  options.modules.shell.agentSsh = with types; {
    enable = mkBoolOpt false;

    publicKey = mkOption {
      type = nullOr str;
      default = null;
      example = "ecdsa-sha2-nistp256 AAAA... agent@host";
      description = ''
        Public half of this machine's agent key. Leave null until the key has
        been created; nothing is routed to it and every build warns.
      '';
    };

    keystore = mkOption {
      type = enum [
        "secretive"
        "file"
      ];
      default = if pkgs.stdenv.hostPlatform.isDarwin then "secretive" else "file";
      description = ''
        Where the private key lives: `secretive` keeps it in the Secure Enclave
        (unexportable, macOS only), `file` is a plain key at `keyFile`.
      '';
    };

    socketPath = mkOption {
      type = str;
      default = "~/Library/Containers/com.maxgoedjen.Secretive.SecretAgent/Data/socket.ssh";
      description = "Path to Secretive's SSH agent socket.";
    };

    keyFile = mkOption {
      type = str;
      default = "~/.ssh/agent-ssh";
      description = "Private key path for the `file` keystore.";
    };

    markerVariables = mkOption {
      type = listOf str;
      default = [
        # Generic opt-in for harnesses without a marker of their own.
        "AGENT_SSH"
        # Each harness sets its own variable for the commands it runs.
        "CLAUDECODE"
        "CODEX_THREAD_ID"
        "PI_CODING_AGENT"
      ];
      description = "A session with any of these set and non-empty is an agent session.";
    };
  };

  config = mkIf cfg.enable (mkMerge [
    {
      assertions = [
        {
          assertion = !isSecretive || pkgs.stdenv.hostPlatform.isDarwin;
          message = "modules.shell.agentSsh.keystore = \"secretive\" is only available on macOS.";
        }
      ];

      # A warning, not an assertion: a fresh machine has to finish its first
      # build (which installs Secretive) before the key can exist.
      warnings = optional (!hasKey) ''
        modules.shell.agentSsh is enabled without a publicKey, so agents still use the personal SSH key.
        ${createSteps}'';

      hm.home.activation.checkAgentSshKey = lib.hm.dag.entryAfter [ "writeBoundary" ] keyCheck;
    }

    (mkIf hasKey {
      hm = {
        home.file.${removePrefix "~/" publicKeyFile}.text = "${cfg.publicKey}\n";

        # ssh takes the first value it sees for each keyword, so this block
        # has to sort ahead of every Host block ("agent-ssh" does).
        programs.ssh.settings.agent-ssh = {
          header = "Match exec \"${isAgentSession}\"";
          IdentityFile = [ (if isSecretive then publicKeyFile else cfg.keyFile) ];
          IdentityAgent = if isSecretive then ''"${cfg.socketPath}"'' else "none";
          IdentitiesOnly = true;
          # SSH_AUTH_SOCK still points at the personal agent; never hand that
          # to a remote host from an agent session.
          ForwardAgent = false;
          # Never ride on (or lend) a connection authenticated as the user.
          ControlPath = "none";
        };

        programs.git.settings.gpg.ssh.program = mkIf config.modules.shell.git.enable (
          mkForce "${signingProgram}"
        );
      };
    })
  ]);
}
