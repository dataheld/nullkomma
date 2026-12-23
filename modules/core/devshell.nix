# `devShells.default`, built from `nullkomma.devShell`: plugins and the framework
# (tasks, language servers) add packages, environment and shell hooks to it.
{
  framework =
    {
      config,
      flake-parts-lib,
      lib,
      self,
      ...
    }:
    let
      enabled = config.nullkomma.devShell.enable;
    in
    {
      options.nullkomma.devShell.enable = lib.mkEnableOption "the project development shell, `devShells.<system>.default`";
      options.perSystem = flake-parts-lib.mkPerSystemOption {
        options.nullkomma.devShell = {
          packages = lib.mkOption {
            type = lib.types.listOf lib.types.package;
            default = [ ];
            example = lib.literalExpression "[ pkgs.hello ]";
            description = "Packages on `PATH` in `devShells.default`, next to the tasks and language servers.";
          };
          env = lib.mkOption {
            type = lib.types.attrsOf lib.types.str;
            default = { };
            description = "Environment variables set in `devShells.default`.";
          };
          shellHook = lib.mkOption {
            type = lib.types.lines;
            default = "";
            description = "Shell code run when entering `devShells.default`.";
          };
          isOwn = lib.mkOption {
            type = lib.types.str;
            readOnly = true;
            description = "Shell condition: the working tree has the `flake.nix` that the dev shell is from. A `shellHook` checks it before it writes there, as `nix develop ../other` runs the other project's hook in this one.";
          };
        };
      };
      config.perSystem =
        { config, pkgs, ... }:
        let
          cfg = config.nullkomma.devShell;
        in
        {
          nullkomma.devShell.isOwn = "{ ${lib.getExe' pkgs.diffutils "cmp"} -s ${config.nullkomma.root}/flake.nix ${
            builtins.path { path = self.outPath + "/flake.nix"; }
          }; } 2>/dev/null";
          devShells = lib.mkIf enabled {
            default = lib.mkDefault (
              pkgs.mkShell {
                inherit (cfg) packages env;
                # Stdio MCP servers start in the dev shell and own its stdout.
                shellHook = lib.optionalString (cfg.shellHook != "") ''
                  {
                  ${cfg.shellHook}
                  } >&2
                '';
              }
            );
          };
        };
    };
}
