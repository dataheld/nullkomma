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
        description = "Lint and auto-fix R code with jarl. Configure it through `nullkomma.lint.jarl` and its CLI switches through perSystem.treefmt.settings.formatter.jarl.options; the project's own jarl.toml and .jarl.toml are refused.";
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
          # shortcut: Jarl 0.7.1 lacks --config, and no release has it yet;
          # use pkgs.jarl once Nixpkgs ships one, see https://github.com/dataheld/nullkomma/issues/439.
          package = pkgs.jarl.overrideAttrs {
            src = pkgs.fetchFromGitHub {
              owner = "etiennebacher";
              repo = "jarl";
              # Merge of etiennebacher/jarl#804, which adds --config; it still reports 0.7.1.
              rev = "c69512473bf140fcc3aa021a35bbe09b1c91ec4f";
              hash = "sha256-E4I+TOloHcU6y9/tQFjgJAHYYe1BMRvmllGjUKNrVm4=";
            };
            cargoHash = "sha256-zZ1+7adutiJHmlQmud4KxCC0KzH3xAvO6DO/dgfke9w=";
            # shortcut: Jarl's tests fail on Darwin;
            # restore once its Nixpkgs build passes, see
            # https://github.com/dataheld/nullkomma/issues/305.
            doCheck = !pkgs.stdenv.hostPlatform.isDarwin;
          };
        in
        {
          treefmt.programs.air.enable = lib.mkDefault true;
          nullkomma.devShell.packages = lib.optional config.treefmt.programs.air.enable config.treefmt.programs.air.package;
          treefmt.settings.formatter.jarl = lib.mkIf cfg.jarl.enable {
            command = lib.getExe (
              pkgs.writeShellApplication {
                name = "nullkomma-jarl";
                # --config hides the project's own files from Jarl, so they are refused.
                # shortcut: only at the root; check every parent if nested ones (e.g. R/jarl.toml) bite.
                text = ''
                  for name in jarl.toml .jarl.toml; do
                    if [[ -f $name ]]; then
                      echo "nullkomma: $name is unsupported; configure Jarl in nullkomma.lint.jarl" >&2
                      exit 1
                    fi
                  done
                  exec ${lib.getExe package} "$@" --config ${file}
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
