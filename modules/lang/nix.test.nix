{
  partitions.dev.module.perSystem =
    {
      harness,
      lib,
      pkgs,
      system,
      ...
    }:
    let
      inherit (harness)
        plugins
        perSystem
        raw
        summary
        ;
      nix =
        module:
        raw {
          imports = [
            plugins.nix
            module
          ];
          nullkomma.nix.enable = true;
        };
      withTests = nix {
        perSystem.nullkomma.nix.unit.tests.testTrue = {
          expr = true;
          expected = true;
        };
      };
    in
    {
      nullkomma.nix.unit.tests = {
        testNixUnitTestsBecomeTest = {
          expr = {
            checks = lib.filter (c: c != "treefmt") (summary withTests).checks;
            tests = lib.attrNames withTests.tests.systems.${system};
            schema = withTests.schemas ? tests;
            withoutTests = (nix { }).tests.systems.${system};
          };
          expected = {
            checks = [ "nix-unit" ];
            tests = [ "testTrue" ];
            schema = true;
            withoutTests = { };
          };
        };
        testMcpNixosIsOptIn = {
          expr = {
            default = (perSystem (nix { })).nullkomma.agents.mcpServers ? nixos;
            enabled =
              (perSystem (nix {
                nullkomma.nix.mcp.enable = true;
              })).nullkomma.agents.mcpServers.nixos;
          };
          expected = {
            default = false;
            enabled = {
              type = "stdio";
              command = lib.getExe pkgs.mcp-nixos;
            };
          };
        };
        testNixPluginWorksWithoutOthers = {
          expr = (perSystem (nix { })).nullkomma.editor.languageServers.nixd.settings;
          expected.nixd.formatting.command = [
            "treefmt"
            "--stdin"
            "{file}"
          ];
        };
      };
    };
}
