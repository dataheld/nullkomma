{
  plugins.cloudflare =
    {
      config,
      flake-parts-lib,
      lib,
      ...
    }:
    {
      options.perSystem = flake-parts-lib.mkPerSystemOption (
        { pkgs, ... }:
        {
          options.nullkomma.cloudflare.r2Credentials = lib.mkOption {
            type = lib.types.lines;
            internal = true;
            default = pkgs.callPackage ./_cloudflare/r2-credentials.nix { };
            defaultText = lib.literalMD "the ID and SHA-256 of `CLOUDFLARE_API_TOKEN`";
            description = "Shell commands for a `writeShellApplication`, such as terranix's `terraformWrapper.prefixText`, exporting `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` for R2's S3 API from `CLOUDFLARE_API_TOKEN`, an API token of the account `CLOUDFLARE_ACCOUNT_ID`.";
          };
        }
      );
      config.perSystem = lib.mkIf config.nullkomma.cloudflare.enable (
        { pkgs, ... }:
        {
          nullkomma.devShell.packages = [ pkgs.wrangler ];
          nullkomma.agents.mcpServers = {
            cloudflare-api = {
              type = "http";
              url = "https://mcp.cloudflare.com/mcp";
            };
            cloudflare-docs = {
              type = "http";
              url = "https://docs.mcp.cloudflare.com/mcp";
            };
          };
        }
      );
    };
}
