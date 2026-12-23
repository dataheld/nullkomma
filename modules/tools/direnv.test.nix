{
  partitions.dev.module.perSystem =
    {
      harness,
      pkgs,
      system,
      ...
    }:
    let
      inherit (harness)
        callFlake
        perSystem
        plugins
        project
        rawAt
        root
        ;
      partitioned = root + "/tests/fixtures/dev-partition";
      envrc =
        partitions:
        (perSystem (
          rawAt root {
            imports = [ plugins.direnv ];
            nullkomma.direnv.enable = true;
            inherit partitions;
          }
        )).nullkomma.files.".envrc".text;
    in
    {
      nullkomma.nix.unit.tests.testDirenvWatchesPartitionSources = {
        expr = envrc {
          dev = {
            extraInputsFlake = root + "/dev";
            module = root + "/dev/module.nix";
          };
          docs.module = root + "/modules/dev/dogfood.nix";
          inline.module = { };
        };
        expected = ''
          # shellcheck shell=bash
          # nix-direnv ignores watches after `use flake`.
          watch_dir dev
          watch_file modules/dev/dogfood.nix
          use flake
        '';
      };
      # Through the flake's outputs, as `nk` runs: `.gitignore` shows the partition's module applies.
      checks.direnv-watches-dev-partition =
        pkgs.runCommandLocal "nullkomma-direnv-watches-dev-partition"
          { inherit ((callFlake partitioned).devShells.${system}.default) nativeBuildInputs; }
          ''
            ${project partitioned}
            nk write-files
            grep -qx /scratch/ .gitignore
            grep -qx 'watch_dir dev' .envrc
            touch $out
          '';
    };
}
