{
  plugins.r =
    { config, lib, ... }:
    {
      config.perSystem = lib.mkIf config.nullkomma.r.enable (
        { config, ... }:
        let
          r = "${config.nullkomma.r.package}/bin/R";
          radian = "${config.nullkomma.r.package}/bin/radian";
        in
        {
          nullkomma.editor = {
            languageServers.r = {
              package = config.nullkomma.r.package;
              command = [
                "R"
                "--slave"
                "-e"
                "languageserver::run()"
              ];
              filetypes = [
                "r"
                "rmd"
              ];
              settings.r.lsp.server_capabilities = lib.optionalAttrs (config.nullkomma.editor.formatter != null) {
                documentFormattingProvider = false;
                documentRangeFormattingProvider = false;
              };
            };
            vscode.extensions = [
              "Posit.air-vscode"
              "REditorSupport.r"
            ];
            vscode.settings = lib.mapAttrs (_: lib.mkDefault) {
              "r.executablePath" = r;
              "r.consolePath" = radian;
              "r.bracketedPaste" = true;
              "r.plot.backend" = "httpgd";
              # nixpkgs' extension otherwise adds its own languageserver library.
              "r.libPaths" = [ ];
            };
          };
        }
      );
    };
}
