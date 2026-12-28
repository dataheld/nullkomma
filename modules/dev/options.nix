# nullkomma's own options as Markdown, for the `options` task.
{
  partitions.dev.module = top: {
    perSystem =
      {
        lib,
        options,
        pkgs,
        system,
        ...
      }:
      let
        doc = pkgs.nixosOptionsDoc {
          options = {
            inherit (top.options) nullkomma;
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
        nullkomma.nix.unit.tests.testOptionsHaveNoStorePaths = {
          expr = lib.hasInfix builtins.storeDir (builtins.toJSON doc.optionsNix);
          expected = false;
        };
      };
  };
}
