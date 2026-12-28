# Every option as Markdown, evaluated the way https://flake.parts renders listed modules:
# without `pkgs`, `systems` or `self`, so computed defaults need a `defaultText`.
{
  partitions.dev.module =
    { inputs, ... }:
    {
      perSystem =
        {
          config,
          lib,
          pkgs,
          ...
        }:
        let
          root = ../..;
          unavailable =
            what: throw "${what} is not available when rendering option docs; add a `defaultText`.";
          optionsDoc = pkgs.nixosOptionsDoc {
            inherit
              (inputs.flake-parts.lib.evalFlakeModule
                {
                  inputs = {
                    inherit (inputs) nixpkgs;
                    self.outPath = unavailable "`self.outPath`";
                  };
                }
                {
                  imports = [
                    inputs.self.flakeModules.default
                    (
                      { flake-parts-lib, ... }:
                      {
                        options.perSystem = flake-parts-lib.mkPerSystemOption {
                          _module.args.pkgs = lib.mapAttrs (name: _: unavailable "`pkgs.${name}`") pkgs // {
                            _type = "pkgs";
                            inherit lib;
                            inherit (pkgs) formats;
                          };
                        };
                      }
                    )
                  ];
                  systems = [ (unavailable "`systems`") ];
                }
              )
              options
              ;
            transformOptions =
              opt:
              let
                declarations = map (
                  file:
                  let
                    name = lib.removePrefix "${toString root}/" (lib.head (lib.splitString ", via option" file));
                  in
                  {
                    inherit name;
                    url = "https://github.com/dataheld/nullkomma/blob/main/${name}";
                  }
                ) (lib.filter (lib.hasPrefix "${toString root}/") opt.declarations);
              in
              opt
              // {
                inherit declarations;
                visible = opt.visible && declarations != [ ];
              };
            warningsAreErrors = true;
          };
        in
        {
          # Unescaped dots in headings let readers search for an option's name.
          packages.options = pkgs.runCommand "nullkomma-options.md" { } ''
            sed '/^## /s/\\\././g' ${optionsDoc.optionsCommonMark} > $out
          '';
          checks.options-doc = pkgs.runCommand "nullkomma-options-doc" { } ''
            grep -xF '## nullkomma.gitlab.enable' ${config.packages.options}
            grep -xF '## nullkomma.lint.jscpd' ${config.packages.options}
            touch $out
          '';
          nullkomma.nix.unit.tests.testOptionsDocHasNoStorePaths = {
            expr = lib.hasInfix builtins.storeDir (builtins.toJSON optionsDoc.optionsNix);
            expected = false;
          };
        };
    };
}
