# Tasks and services are processes of process-compose-flake's `dev` tree:
# plugins and external modules declare them with its options alone,
# one `namespace` each.
# Processes with a `description` are tasks, shown by `nk`.
# Bare `process-compose up` and `nix run .#dev` start the enabled ones;
# set `disabled = true` on actions that should only run when asked for.
# `up <name>` also starts the disabled processes that `<name>` depends on.
{ inputs, ... }:
{
  framework =
    { flake-parts-lib, lib, ... }:
    {
      imports = [
        inputs.process-compose-flake.flakeModule
      ];
      options.perSystem = flake-parts-lib.mkPerSystemOption (
        { config, pkgs, ... }:
        {
          options.process-compose = lib.mkOption {
            type = lib.types.attrsOf (
              lib.types.submoduleWith {
                modules = [
                  (tree: {
                    # File watches (`watch`) are newer than process-compose-flake's typed options.
                    defaults.processSettings.freeformType = (pkgs.formats.json { }).type;
                    # On Linux, processes that watch one directory miss each other's restarts
                    # unless all their watch roots are relative, or all absolute.
                    defaults.processSettings.working_dir = lib.mkDefault "./";
                    settings.shell.shell_command = lib.mkDefault (
                      lib.getExe (
                        pkgs.callPackage ./_contain.nix {
                          daemons = lib.attrNames (
                            lib.filterAttrs (_: p: p.is_daemon == true) tree.config.settings.processes
                          );
                        }
                      )
                    );
                    # shortcut: pin process-compose for its fixes to `process logs`;
                    # drop once Nixpkgs catches up, see
                    # https://github.com/dataheld/nullkomma/issues/306.
                    package = lib.mkDefault (
                      pkgs.process-compose.overrideAttrs (old: {
                        version = "1.124.0";
                        src = pkgs.fetchFromGitHub {
                          owner = "F1bonacc1";
                          repo = "process-compose";
                          tag = "v1.124.0";
                          hash = "sha256-o7uTJqEj0rI2xHGsTmK+wdmL/Z1jNokSSRDAesNbL1Y=";
                          leaveDotGit = true;
                          postFetch = old.src.postFetch or "";
                        };
                        vendorHash = "sha256-Je5L5/Yrss/mfwMty0PdWZChTIue24u447zGConInAA=";
                      })
                    );
                    # One process-compose server per project in each checkout, without a TCP port.
                    # Without a terminal, as agents run it, it logs instead of drawing its TUI.
                    cli.preHook = ''
                      cd ${config.nullkomma.root}
                      export PC_SOCKET_PATH="''${PC_SOCKET_PATH:-''${XDG_RUNTIME_DIR:-/tmp}/nk-$(${pkgs.coreutils}/bin/id -u)-$(pwd | ${pkgs.coreutils}/bin/cksum | ${pkgs.coreutils}/bin/cut -d' ' -f1).sock}"
                      [[ -t 1 ]] || export PC_DISABLE_TUI=1
                    '';
                    cli.environment.PC_HIDE_DISABLED_PROC = lib.mkDefault true;
                  })
                ];
              }
            );
          };
        }
      );
      config.perSystem =
        { config, pkgs, ... }:
        let
          tree = config.process-compose.dev;
        in
        {
          process-compose.dev = { };
          # Native `process-compose` commands use the `dev` tree.
          nullkomma.devShell.packages = [
            (pkgs.writeShellScriptBin "process-compose" ''exec ${lib.getExe tree.outputs.package} "$@"'')
          ];
        };
    };
}
