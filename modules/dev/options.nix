# nullkomma's own options as Markdown, for the `options` task.
{
  partitions.dev.module =
    { options, ... }:
    let
      flakeOptions = options;
    in
    {
      perSystem =
        {
          config,
          lib,
          options,
          pkgs,
          system,
          ...
        }:
        let
          doc = pkgs.nixosOptionsDoc {
            options = {
              inherit (flakeOptions) nullkomma;
              perSystem = {
                inherit (options) nullkomma;
              };
            };
            transformOptions =
              option:
              option
              // {
                name = lib.replaceStrings [ "partitions.dev.module." ".${system}." ] [ "" "." ] option.name;
                declarations = [ ];
              };
          };
        in
        {
          # The renderer escapes dots, which hides option names from a text search.
          packages.options = pkgs.runCommand "nullkomma-options.md" { } ''
            sed '/^```/,/^```/!s/\\\././g' ${doc.optionsCommonMark} > $out
          '';
          checks.options = pkgs.runCommand "nullkomma-options-names" { } ''
            grep -xF '## nullkomma.nix.enable' ${config.packages.options}
            grep -xF '## perSystem.nullkomma.links' ${config.packages.options}
            touch $out
          '';
          nullkomma.nix.unit.tests.testOptionsHaveNoStorePaths = {
            expr = lib.hasInfix builtins.storeDir (builtins.toJSON doc.optionsNix);
            expected = false;
          };
        };
    };
}
