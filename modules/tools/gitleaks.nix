{
  plugins.gitleaks =
    { config, lib, ... }:
    {
      config = lib.mkIf config.nullkomma.gitleaks.enable {
        nullkomma.lint.gitleaks.extend.useDefault = lib.mkDefault true;
        perSystem =
          { pkgs, ... }:
          let
            configFile = (pkgs.formats.toml { }).generate "gitleaks.toml" config.nullkomma.lint.gitleaks;
            ignoreNothing = "--gitleaks-ignore-path ${pkgs.writeText "gitleaksignore" ""}";
          in
          {
            process-compose.dev.settings.processes = {
              gitleaks-git = {
                namespace = "gitleaks";
                description = "Scan Git history for secrets; treefmt scans the files";
                command = "${lib.getExe pkgs.gitleaks} git --config ${configFile} ${ignoreNothing} --no-banner --redact .";
                disabled = true;
              };
              all.depends_on.gitleaks-git.condition = "process_completed_successfully";
            };
            treefmt.settings.formatter.gitleaks = {
              command = lib.getExe (
                pkgs.writeShellApplication {
                  name = "nullkomma-gitleaks";
                  text = ''
                    gitleaks=$1 config=$2
                    shift 2
                    for file in "$@"; do
                      "$gitleaks" dir --config "$config" ${ignoreNothing} --no-banner --no-color --redact --log-level=error "$file"
                    done
                  '';
                }
              );
              options = [
                (lib.getExe pkgs.gitleaks)
                (toString configFile)
              ];
              includes = [ "*" ];
              priority = -2;
            };
          };
      };
    };
}
