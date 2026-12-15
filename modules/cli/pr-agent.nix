{
  config,
  lib,
  ...
}:

let
  cfg = config.modules.cli.pr-agent;
in
{
  options.modules.cli.pr-agent = {
    enable = lib.mkEnableOption "pr-agent CLI wrapper backed by GitHub Copilot tokens";
  };

  config = lib.mkIf cfg.enable {
    home.file.".local/bin/pr-agent" = {
      source = ../../scripts/pr-agent.sh;
      executable = true;
      force = true;
    };
  };
}
