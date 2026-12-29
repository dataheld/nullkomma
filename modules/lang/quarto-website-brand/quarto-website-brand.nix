# Applies `nullkomma.brand` to a `quarto` website (plain `website` or nkdocs) through
# `_nullkomma-brand.yml` metadata, which the website lists in `metadata-files`. Its themes would
# style any HTML output, but navbar and footer are `website` options.
{
  plugins.quarto =
    {
      config,
      lib,
      self,
      ...
    }:
    let
      cfg = config.nullkomma.quarto;
      inherit (config.nullkomma) privacy;
      brand =
        if config.nullkomma.brand == null then
          throw "nullkomma.quarto.brand.enable needs nullkomma.brand"
        else
          config.nullkomma.brand;
      prefix = import ../../../lib/prefix.nix lib self cfg.root;
    in
    {
      options.nullkomma.quarto.brand.enable =
        lib.mkEnableOption "`nullkomma.brand` on the Quarto website, which must list `_nullkomma-brand.yml` in `metadata-files`";
      config = lib.mkIf (cfg.enable && cfg.brand.enable) {
        nullkomma.quarto.extensions.nullkomma-brand = ./_nullkomma-brand;
        perSystem =
          { config, pkgs, ... }:
          let
            quarto = config.nullkomma.quarto.package;
            brandExtension = (pkgs.formats.yaml { }).generate "_extension.yml" {
              contributes.metadata.project.brand = "origin/${baseNameOf brand.lib.brand}";
            };
            metadata = (pkgs.formats.yaml { }).generate "_nullkomma-brand.yml" {
              website.navbar.background = "primary";
              website.page-footer = brand.lib.footer // {
                right =
                  lib.optional (cfg.privacy.page != null && privacy.policy != { }) {
                    text = "Privacy";
                    href = cfg.privacy.page;
                  }
                  ++ brand.lib.footer.right;
              };
              format.html = {
                theme.light = [
                  "default"
                  "brand"
                  "_extensions/nullkomma-brand/mermaid.scss"
                ];
                theme.dark = [
                  "default"
                  "brand"
                  "_extensions/nullkomma-brand/dark.scss"
                  "_extensions/nullkomma-brand/mermaid.scss"
                ];
                respect-user-color-scheme = true;
              };
            };
          in
          {
            nullkomma.links = {
              "${prefix}_nullkomma-brand.yml".source = metadata;
              "${prefix}_brand".source =
                pkgs.runCommand "quarto-website-brand" { nativeBuildInputs = [ quarto ]; }
                  ''
                    export HOME="$TMPDIR"
                    mkdir source
                    cp ${brandExtension} source/_extension.yml
                    ln -s ${lib.escapeShellArg "${dirOf brand.lib.brand}"} source/origin
                    quarto use brand ./source --force
                    test -f _brand/_brand.yml
                    mv _brand "$out"
                  '';
            };
          };
      };
    };
}
