{ inputs, ... }:
{
  plugins.r =
    {
      config,
      lib,
      self,
      ...
    }:
    let
      rlib = import ../../../lib/r.nix { inherit lib; };
      sourceInfo = inputs.nixpkgs-r.sourceInfo or { };
      defaultSnapshot =
        if sourceInfo ? lastModifiedDate then
          let
            d = sourceInfo.lastModifiedDate;
          in
          "${builtins.substring 0 4 d}-${builtins.substring 4 2 d}-${builtins.substring 6 2 d}"
        else
          "latest";
    in
    {
      options.nullkomma.r = {
        enable = lib.mkEnableOption "an R package, with the dependencies that `r-lock` writes to `pkg.lock`";
        root = lib.mkOption {
          type = lib.types.path;
          default = self.outPath;
          defaultText = lib.literalExpression "self.outPath";
          example = lib.literalExpression "./pkg";
          description = "R package directory, with `DESCRIPTION` and `pkg.lock`.";
        };
        prefix = lib.mkOption {
          type = lib.types.str;
          internal = true;
          readOnly = true;
          default = import ../../../lib/prefix.nix lib self config.nullkomma.r.root;
          description = "`root` relative to the flake, with a trailing slash (empty at the top).";
        };
        locked = lib.mkOption {
          type = lib.types.nullOr lib.types.raw;
          internal = true;
          readOnly = true;
          default =
            let
              lockfile = config.nullkomma.r.root + "/pkg.lock";
            in
            if builtins.pathExists lockfile then lib.importJSON lockfile else null;
          description = "`pkg.lock`, the pak lockfile of DESCRIPTION written by `nix run .#r-lock`; null while missing.";
        };
        allowOffNixpkgs = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Whether to build pinned `Remotes:` (`owner/repo@commit`, `git::`, `url::`, `pkg@version`) and packages that `nixpkgs-r` lacks from the sources in `pkg.lock`; if not, they are errors.";
        };
        cranBound = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Whether the package is meant for CRAN; if not, `r-check` skips what only CRAN needs. It always omits CRAN's incoming checks, which need network access.";
        };
        hashes = lib.mkOption {
          type = lib.types.attrsOf lib.types.str;
          default = { };
          example = {
            digest = "sha256-gsTRSZlLikqa+TD1qOR0IIKZNavtQfP5Aw6UtqSPAyE=";
          };
          description = "Hashes of the R packages built from a URL instead of from `nixpkgs-r`, from `nix store prefetch-file <url>`.";
        };
        snapshot = lib.mkOption {
          type = lib.types.str;
          default = defaultSnapshot;
          defaultText = lib.literalMD "commit date of `nixpkgs-r`";
          example = "2026-01-31";
          description = "Date of the Posit Package Manager snapshot of CRAN that `r-lock` resolves against.";
        };
        fields = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default =
            let
              description = config.nullkomma.r.root + "/DESCRIPTION";
            in
            rlib.defaultFields
            ++ lib.optionals (builtins.pathExists description) (
              rlib.configNeedsFields (builtins.readFile description)
            );
          defaultText = lib.literalMD "`Depends`, `Imports`, `LinkingTo`, `Suggests`, and all `Config/Needs/*` fields in DESCRIPTION";
          description = "DESCRIPTION fields whose packages pak resolves.";
        };
        extraPackages = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          example = [ "devtools" ];
          description = "R packages from nixpkgs that `DESCRIPTION` does not list, such as development tools.";
        };
      };
    };
}
