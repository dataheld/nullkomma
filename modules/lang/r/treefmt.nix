{
  plugins.r =
    { config, lib, ... }:
    let
      cfg = config.nullkomma.r;
      inherit (config.nullkomma.lint) jarl;
      # Jarl takes `extend-functions` as a list of tables of messages by function name.
      settings = lib.recursiveUpdate jarl {
        lint.undesirable_function.extend-functions = [
          (lib.filterAttrs (_: message: message != null) jarl.lint.undesirable_function.extend-functions)
        ];
      };
    in
    {
      options.nullkomma.r.jarl.enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Whether to lint and fix R code with [jarl](https://jarl.etiennebacher.com), as set in `nullkomma.lint.jarl`.";
      };
      config.nullkomma.lint.jarl.lint = lib.mkIf (cfg.enable && cfg.jarl.enable) {
        extend-select = [ "cyclomatic_complexity" ];
        cyclomatic_complexity.max-complexity = lib.mkDefault 10;
        # Added to Jarl's own (browser) from lintr 3.4.0's `all_undesirable_functions`.
        # Fixes add no dependency except withr, which imports only base R and,
        # unlike on.exit(), keeps earlier handlers and runs them last in, first out.
        undesirable_function.extend-functions = lib.mapAttrs (_: lib.mkDefault) {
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
          "on.exit" =
            "Replaces earlier exit handlers unless `add = TRUE`, and runs them first in, first out; use withr::defer().";
          mapply = "Returns a type that depends on its input; use Map(), purrr::map2() or purrr::pmap().";
          sapply = "Returns a type that depends on its input; use vapply() or purrr::map_*().";
        };
      };
      config.perSystem = lib.mkIf cfg.enable (
        { config, pkgs, ... }:
        let
          file = (pkgs.formats.toml { }).generate "jarl.toml" settings;
          # shortcut: Jarl 0.7.1 lacks --config, and no release has it yet;
          # use pkgs.jarl once Nixpkgs ships one, see https://github.com/dataheld/nullkomma/issues/439.
          package = pkgs.jarl.overrideAttrs {
            version = "0.8.0-alpha.1";
            src = pkgs.fetchFromGitHub {
              owner = "etiennebacher";
              repo = "jarl";
              # From main, which has --config since etiennebacher/jarl#804.
              rev = "18acdc6e09aaf5b90ee769ff009545c7b35cc7be";
              hash = "sha256-T3nymUGQ2VNdn4HSEdKhd5csNoP2EFrv2b3aQmciiLM=";
            };
            cargoHash = "sha256-Fh9c/xPO1sLdGHmFW9AD7BMhIhfYDwrGLdf8aAHJVfM=";
            # Jarl's CI tested this commit, and its tests compile Jarl a second time on every machine.
            # With pkgs.jarl, they fail on Darwin; see https://github.com/dataheld/nullkomma/issues/305.
            doCheck = false;
          };
        in
        {
          treefmt.programs.air.enable = lib.mkDefault true;
          nullkomma.devShell.packages = lib.optional config.treefmt.programs.air.enable config.treefmt.programs.air.package;
          treefmt.settings.formatter.jarl = lib.mkIf cfg.jarl.enable {
            command = lib.getExe package;
            options = [
              "check"
              "--fix"
              "--allow-dirty"
              "--allow-no-vcs"
              "--output-format=concise"
              "--config=${file}"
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
