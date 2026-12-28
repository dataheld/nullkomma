# Coding agents get always-on rules from lines nullkomma requires in AGENTS.md,
# and links to version-specific Agent Skills and MCP servers (`.mcp.json`).
{
  framework =
    {
      config,
      flake-parts-lib,
      lib,
      ...
    }:
    let
      browser = config.nullkomma.agents.browser.enable;
      inDevShell = config.nullkomma.devShell.enable;
    in
    {
      options.nullkomma.agents.browser.enable =
        lib.mkEnableOption "a headless browser in which agents operate the project's previews, through [Playwright's MCP server](https://github.com/microsoft/playwright-mcp)"
        // {
          defaultText = lib.literalMD "whether `quarto` or `r.shiny` is enabled";
        };
      options.nullkomma.agents.skills = lib.mkOption {
        type = lib.types.attrsOf lib.types.path;
        default = { };
        description = "Agent Skill directories by name, each with a `SKILL.md` whose `name` matches; plugins add here. The `agents` plugin links them as `.agents/skills/<name>` and `.claude/skills/<name>`.";
      };
      options.perSystem = flake-parts-lib.mkPerSystemOption (
        { config, pkgs, ... }:
        {
          config.nullkomma.agents.mcpServers.playwright = lib.mkIf browser {
            type = "stdio";
            # nixpkgs' playwright-mcp fixes PLAYWRIGHT_BROWSERS_PATH, but its Chromium takes FONTCONFIG_FILE.
            command =
              if pkgs.stdenv.hostPlatform.isLinux then
                "${pkgs.writeShellScript "playwright-mcp" ''
                  export FONTCONFIG_FILE=${config.nullkomma.fontconfig}
                  exec ${lib.getExe pkgs.playwright-mcp} "$@"
                ''}"
              else
                lib.getExe pkgs.playwright-mcp;
            # The default browser profile would be in the read-only Nix store.
            args = [
              "--headless"
              "--isolated"
            ];
          };
          options.nullkomma.agents.mcpServers = lib.mkOption {
            # Unlike JSON's type, `anything` merges identical definitions from several plugins.
            type = lib.types.attrsOf lib.types.anything;
            default = { };
            description = "MCP servers by name, each with a `type` (`stdio` with `command` and `args`, or `http` with `url`); plugins add here. The `agents` plugin links them as `.mcp.json`, the `vscode` plugin as `.vscode/mcp.json`; stdio servers start in the dev shell, when enabled.";
          };
          options.nullkomma.agents.linkedMcpServers = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            readOnly = true;
            description = "`mcpServers` as linked configurations list them: with the dev shell enabled, stdio servers start through `nix develop --command`, so they see its environment.";
          };
          config.nullkomma.agents.linkedMcpServers = lib.mapAttrs (
            _: server:
            if inDevShell && server ? command then
              server
              // {
                command = "nix";
                args = [
                  "develop"
                  "--command"
                  server.command
                ]
                ++ server.args or [ ];
              }
            else
              server
          ) config.nullkomma.agents.mcpServers;
        }
      );
      config.nullkomma.gitignore = lib.mkIf browser [ ".playwright-mcp/" ];
    };
  plugins.agents =
    { config, lib, ... }:
    let
      cfg = config.nullkomma.agents;
    in
    {
      options.nullkomma.agents.enable = lib.mkEnableOption "links to skills and MCP servers for coding agents, and nullkomma's lines in `AGENTS.md`";
      config = lib.mkIf cfg.enable {
        nullkomma.agents.skills.nk-audit-output = ./_agents/nk-audit-output;
        perSystem =
          { config, ... }:
          {
            nullkomma.files."AGENTS.md".text = builtins.readFile ./_agents/AGENTS.md;
            nullkomma.links = {
              ".mcp.json".text = builtins.toJSON { mcpServers = config.nullkomma.agents.linkedMcpServers; };
            }
            # Claude Code reads only `.claude/skills`, other agents `.agents/skills`.
            // lib.concatMapAttrs (name: source: {
              ".agents/skills/${name}" = { inherit source; };
              ".claude/skills/${name}" = { inherit source; };
            }) cfg.skills;
          };
      };
    };
}
