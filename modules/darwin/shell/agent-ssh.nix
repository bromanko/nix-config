{
  config,
  lib,
  ...
}:

with lib;
let
  cfg = config.modules.shell.agentSsh;
in
{
  # Secretive holds the agent key in the Secure Enclave and serves it over its
  # own SSH agent socket. The key itself is created by hand in the app.
  config = mkIf (cfg.enable && cfg.keystore == "secretive") {
    modules.homebrew.casks = [ "secretive" ];
  };
}
