{
  config,
  lib,
  ...
}:

let
  cfg = config.modules.cli.opencode;
  source = ../../config/opencode;
  managedFiles = [
    "opencode.jsonc"
    "tui.json"
    "cli.json"
    "agents/cdd.md"
  ];
in
{
  options.modules.cli.opencode = {
    enable = lib.mkEnableOption "opencode global config";
  };

  config = lib.mkIf cfg.enable {
    home.activation.opencodeConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      opencode_dir="${config.xdg.configHome}/opencode"
      for file in ${lib.escapeShellArgs managedFiles}; do
        target="$opencode_dir/$file"
        if [ -L "$target" ] || [ ! -f "$target" ]; then
          $DRY_RUN_CMD mkdir -p "$(dirname "$target")"
          $DRY_RUN_CMD rm -f "$target"
          $DRY_RUN_CMD cp "${source}/$file" "$target"
          $DRY_RUN_CMD chmod 600 "$target"
        fi
      done
    '';
  };
}
