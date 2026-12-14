{
  plugins.r =
    { config, lib, ... }:
    let
      cfg = config.nullkomma.r;
      inherit (config.nullkomma.lint) jarl;
      # Jarl takes `functions` as a list of tables of messages by function name.
      settings = lib.recursiveUpdate jarl {
        lint.undesirable_function.functions = [
          (lib.filterAttrs (_: message: message != null) jarl.lint.undesirable_function.functions)
        ];
      };
    in
    {
      options.nullkomma.r.jarl.enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Lint and auto-fix R code with jarl. Configure it through `nullkomma.lint.jarl` and its CLI switches through perSystem.treefmt.settings.formatter.jarl.options; the project's own jarl.toml is refused.";
      };
      config.nullkomma.lint.jarl.lint = lib.mkIf (cfg.enable && cfg.jarl.enable) {
        extend-select = [ "cyclomatic_complexity" ];
        cyclomatic_complexity.max-complexity = lib.mkDefault 10;
        # Seeded from lintr 3.4.0's `all_undesirable_functions`; conditions go through checkmate and cli.
        undesirable_function.functions = lib.mapAttrs (_: lib.mkDefault) {
          browser = "Pauses execution for interactive debugging; remove it.";
          debug = "Pauses execution whenever the function runs; remove it after debugging.";
          debugcall = "Pauses execution whenever the function runs; remove it after debugging.";
          debugonce = "Pauses execution the next time the function runs; remove it after debugging.";
          undebug = "Only undoes debug(); remove both after debugging.";
          trace = "Inserts debugging code into a function; remove it after debugging.";
          untrace = "Only undoes trace(); remove both after debugging.";
          attach = "Puts names on the search path, where they mask others by load order; use `pkg::name` or with().";
          detach = "Changes the search path for all later code; remove it together with attach().";
          ".libPaths" = "Changes where all later code finds packages; use withr::local_libpaths().";
          options = "Changes session options for all later code; use withr::local_options().";
          par = "Changes graphics parameters for all later plots; use withr::local_par().";
          setwd = "Changes the working directory for all later code; use withr::local_dir().";
          sink = "Redirects output for all later code; use withr::local_output_sink().";
          "Sys.setenv" = "Changes environment variables for all later code; use withr::local_envvar().";
          "Sys.unsetenv" = "Changes environment variables for all later code; use withr::local_envvar().";
          "Sys.setlocale" = "Changes the locale for all later code; use withr::local_locale().";
          ifelse = "Strips classes such as Date and factor from its result; use if () else for one value or dplyr::if_else() for vectors.";
          mapply = "Returns a type that depends on its input; use Map(), purrr::map2() or purrr::pmap().";
          sapply = "Returns a type that depends on its input; use vapply() or purrr::map_*().";
          stopifnot = "Reports the failed expression, not what the argument must be; use checkmate::assert_*().";
          stop = "Signals errors without a condition class or formatted message; use cli::cli_abort().";
          warning = "Signals warnings without a condition class or formatted message; use cli::cli_warn().";
        };
      };
      config.perSystem = lib.mkIf cfg.enable (
        { config, pkgs, ... }:
        let
          file = (pkgs.formats.toml { }).generate "jarl.toml" settings;
        in
        {
          treefmt.programs.air.enable = lib.mkDefault true;
          nullkomma.devShell.packages = lib.optional config.treefmt.programs.air.enable config.treefmt.programs.air.package;
          # shortcut: Jarl 0.7.1 reads settings only from the files it finds;
          # pass them with --config instead, see https://github.com/dataheld/nullkomma/issues/439.
          nullkomma.links.".jarl.toml".source = lib.mkIf cfg.jarl.enable file;
          treefmt.settings.formatter.jarl = lib.mkIf cfg.jarl.enable {
            command = lib.getExe (
              pkgs.writeShellApplication {
                name = "nullkomma-jarl";
                runtimeInputs = [ pkgs.diffutils ];
                # Jarl uses the first config file up from each R file, so nullkomma's at the root
                # hides the user's, and only the project's own are refused.
                # shortcut: nested ones (e.g. R/jarl.toml) still apply; check every parent if that bites.
                text = ''
                  if [[ -f jarl.toml ]]; then
                    echo "nullkomma: jarl.toml is unsupported; configure Jarl in nullkomma.lint.jarl" >&2
                    exit 1
                  fi
                  if ! cmp -s .jarl.toml ${file}; then
                    echo "nullkomma: .jarl.toml lacks the settings of nullkomma.lint.jarl; nk link-files links them" >&2
                    exit 1
                  fi
                  exec ${
                    lib.getExe (
                      # shortcut: Jarl's tests fail on Darwin;
                      # restore once its Nixpkgs build passes, see
                      # https://github.com/dataheld/nullkomma/issues/305.
                      if pkgs.stdenv.hostPlatform.isDarwin then
                        pkgs.jarl.overrideAttrs { doCheck = false; }
                      else
                        pkgs.jarl
                    )
                  } "$@"
                '';
              }
            );
            options = [
              "check"
              "--fix"
              "--allow-dirty"
              "--allow-no-vcs"
              "--output-format=concise"
            ];
            includes = [
              "*.R"
              "*.r"
            ];
            # fix lints first, then let air format the result
            priority = -1;
          };
        }
      );
    };
}
