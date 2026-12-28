# nullkomma's own options, as a page of its website.
{
  partitions.dev.module = top: {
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
          printf '%s\n' --- 'title: Options' 'repo-actions: false' --- "" > $out
          sed '/^```/,/^```/!s/\\\././g' ${doc.optionsCommonMark} >> $out
        '';
        nullkomma.links."options.qmd".source = config.packages.options;
        nullkomma.nix.unit.tests.testOptionsHaveNoStorePaths = {
          expr = lib.hasInfix builtins.storeDir (builtins.toJSON doc.optionsNix);
          expected = false;
        };
      };
  };
}
