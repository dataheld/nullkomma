{ inputs, ... }:
{
  framework =
    { config, lib, ... }:
    {
      # treefmt is how plugins format and lint: they set `treefmt.programs`, and the
      # framework runs them via `nix fmt`, the check, editors and the `treefmt` task.
      imports = [ inputs.treefmt-nix.flakeModule ];
      options.nullkomma.generatedPaths = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Repository-relative globs for generated outputs, including directory descendants, which are neither formatted, linted nor checked for duplication. Plugins contribute their outputs; projects may add their own.";
      };
      # Shared, so plugins can adjust each other's linters; native config files are not read.
      options.nullkomma.lint =
        lib.mapAttrs
          (
            _: description:
            lib.mkOption {
              type = lib.types.attrsOf lib.types.json;
              default = { };
              inherit description;
            }
          )
          {
            markdown = "Markdown lint rules in markdownlint style (`MD013 = false;` or rule settings), for rumdl.";
            typos = "Typos TOML settings.";
            actionlint = "Actionlint YAML settings.";
            gitleaks = "Gitleaks TOML settings for working-tree and history scans; upstream rules are kept.";
            jscpd = "Jscpd JSON settings; `ignore` extends treefmt's exclusions, `threshold` defaults to zero.";
            ruff = "Ruff TOML settings, shared by its treefmt check and formatter; `target-version` defaults to the lower bound of `requires-python`.";
            ty = "ty TOML settings, shared by type checking and its language server; `environment.python-version` defaults to the lower bound of `requires-python`.";
            jarl = "Jarl TOML settings; `lint.undesirable_function.functions` is an attribute set of messages by function name, where `null` drops a function.";
          };
      config.perSystem =
        let
          inherit (config.nullkomma) generatedPaths;
        in
        { config, ... }:
        {
          # Linters may read linked files, so the sandboxed check sees them, as the dev shell does.
          treefmt.projectRoot = lib.mkDefault config.nullkomma.src;
          # Also what jscpd and watchers skip.
          treefmt.settings.excludes =
            generatedPaths
            ++ lib.concatLists (
              lib.mapAttrsToList (
                path: link:
                lib.optionals link.enable [
                  path
                  "${path}/**"
                ]
              ) config.nullkomma.links
            );
          nullkomma.editor = {
            formatter = {
              package = config.treefmt.build.wrapper;
              command = [
                "treefmt"
                "--stdin"
                "{file}"
              ];
            };
            vscode.extensions = [ "ibecker.treefmt-vscode" ];
            vscode.settings."editor.defaultFormatter" = lib.mkDefault "ibecker.treefmt-vscode";
          };
          process-compose.dev.settings.processes = {
            treefmt = {
              namespace = "nullkomma";
              description = "Format and lint all files";
              command = config.treefmt.build.wrapper;
              # Its own fixes rerun it once; then it converges.
              watch.paths = [
                {
                  path = ".";
                  exclude = config.treefmt.settings.excludes;
                }
              ];
            };
            all.depends_on.treefmt.condition = "process_completed_successfully";
          };
        };
    };
}
