{
  plugins.gitleaks =
    { config, lib, ... }:
    {
      options.nullkomma.gitleaks.enable = lib.mkEnableOption "scans of the files and the Git history for secrets";
      config = lib.mkIf config.nullkomma.gitleaks.enable {
        nullkomma.lint.gitleaks.extend.useDefault = lib.mkDefault true;
        perSystem =
          { pkgs, ... }:
          let
            configFile = (pkgs.formats.toml { }).generate "gitleaks.toml" config.nullkomma.lint.gitleaks;
            flags = [
              "--config=${configFile}"
              "--gitleaks-ignore-path=${pkgs.writeText "gitleaksignore" ""}"
              "--no-banner"
              "--redact"
            ];
          in
          {
            process-compose.dev.settings.processes = {
              gitleaks-git = {
                namespace = "gitleaks";
                description = "Scan Git history for secrets; treefmt scans the files";
                command = "${lib.getExe pkgs.gitleaks} git ${toString flags} .";
                disabled = true;
              };
              all.depends_on.gitleaks-git.condition = "process_completed_successfully";
            };
            treefmt.settings.formatter.gitleaks = {
              command = lib.getExe pkgs.gitleaks;
              options = [ "dir" ] ++ flags;
              no-positional-arg-support = true;
              includes = [ "*" ];
              priority = -2;
            };
          };
      };
    };
}
