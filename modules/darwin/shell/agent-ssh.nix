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
  options.modules.shell.agentSsh.secretivePackage = mkOption {
    type = types.nullOr types.package;
    default = null;
    description = "Secretive app package to install in place of the Homebrew cask.";
  };

  config = mkIf (cfg.enable && cfg.keystore == "secretive") {
    modules.homebrew.casks = optional (cfg.secretivePackage == null) "secretive";
    environment.systemPackages = optional (cfg.secretivePackage != null) cfg.secretivePackage;
  };
}
