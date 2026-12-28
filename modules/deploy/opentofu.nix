{ inputs, ... }:
{
  plugins.opentofu =
    { config, lib, ... }:
    {
      imports = [ inputs.terranix.flakeModule ];
      options.nullkomma.opentofu.enable = lib.mkEnableOption "[terranix](https://terranix.org/flake-parts.html), and OpenTofu's MCP server";
      config.perSystem = lib.mkIf config.nullkomma.opentofu.enable {
        nullkomma.agents.mcpServers.opentofu = {
          type = "http";
          url = "https://mcp.opentofu.org/mcp";
        };
      };
    };
}
