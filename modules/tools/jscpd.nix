{
  plugins.jscpd =
    { config, lib, ... }:
    let
      enabled = config.nullkomma.jscpd.enable;
      settings = config.nullkomma.lint.jscpd;
    in
    {
      options.nullkomma.jscpd.enable = lib.mkEnableOption "detection of duplicated code";
      config = lib.mkIf enabled {
        nullkomma.lint.jscpd = {
          minLines = lib.mkDefault 6;
          threshold = lib.mkDefault 0;
        };
        perSystem =
          {
            config,
            pkgs,
            system,
            ...
          }:
          let
            assets = {
              aarch64-darwin = {
                name = "darwin-arm64";
                hash = "sha256-0LqS9H0WIjnX8ANHsYIscb5TvtGpY+uzRaM0ZestZu0=";
              };
              aarch64-linux = {
                name = "linux-arm64-musl";
                hash = "sha256-Lg5hItkaScdP3GOk6ehp3ANDEIe+TmmD+Dx1kisBRFE=";
              };
              x86_64-linux = {
                name = "linux-x64-musl";
                hash = "sha256-NtZwr5wVGPGVzVEP6ZXgTm+uXksVM/CyZds1DereKbQ=";
              };
            };
            # shortcut: release binaries until Nixpkgs can build jscpd 5;
            # https://github.com/dataheld/nullkomma/issues/304.
            jscpd = pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
              pname = "jscpd";
              version = "5.5.0";
              src = pkgs.fetchzip {
                url = "https://github.com/kucherenko/jscpd/releases/download/v${finalAttrs.version}/jscpd-${assets.${system}.name}.tar.gz";
                inherit (assets.${system}) hash;
                stripRoot = false;
              };
              installPhase = "install -Dm755 jscpd $out/bin/jscpd";
              meta = {
                description = "Copy/paste detector for source code";
                homepage = "https://jscpd.dev";
                license = lib.licenses.mit;
                mainProgram = "jscpd";
                platforms = lib.attrNames assets;
                sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
              };
            });
          in
          {
            process-compose.dev.settings.processes = {
              jscpd = {
                namespace = "jscpd";
                description = "Find duplicated code";
                environment.JSCPD_NO_TIPS = "1";
                watch.paths = [
                  {
                    path = ".";
                    exclude = config.treefmt.settings.excludes;
                  }
                ];
                command = "${lib.getExe jscpd} --config ${
                  (pkgs.formats.json { }).generate "jscpd.json" (
                    settings
                    // {
                      ignore = config.treefmt.settings.excludes ++ (settings.ignore or [ ]);
                    }
                  )
                }";
              };
              check.depends_on.jscpd.condition = "process_completed_successfully";
            };
          };
      };
    };
}
