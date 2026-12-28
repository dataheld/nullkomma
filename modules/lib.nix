{
  config,
  inputs,
  lib,
  ...
}:
let
  inherit (config.flake) flakeModules;
  forDefaults = lib.genAttrs (config.flake.lib.defaultPlugins ++ [ "devShell" ]);
in
{
  # The framework and every plugin, with the default plugins enabled.
  flake.flakeModules.default = {
    imports = map (name: flakeModules.${name}) ([ "framework" ] ++ lib.attrNames config.plugins);
    options.nullkomma = forDefaults (_: {
      enable = lib.mkOption { defaultText = lib.literalExpression "true"; };
    });
    config.nullkomma = forDefaults (_: {
      enable = lib.mkDefault true;
    });
  };
  flake.lib = {
    defaultPlugins = [
      "agents"
      "direnv"
      "flakehub"
      "git"
      "github"
      "gitleaks"
      "jscpd"
      "json"
      "keepSorted"
      "markdown"
      "neovim"
      "nix"
      "shell"
      "toml"
      "typos"
      "vscode"
      "yaml"
    ];
    # Modules below a directory, e.g. `imports = importTree ./nix;` in a project's flake.
    importTree = import ../lib/import-tree.nix lib;
    mkFlake =
      args: module:
      inputs.flake-parts.lib.mkFlake args {
        imports = [
          config.mkFlake
          flakeModules.default
          module
        ];
      };
  };
}
