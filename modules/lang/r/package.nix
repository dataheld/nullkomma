# R and its packages come from nixpkgs (inputs.nixpkgs-r, defaulting to nullkomma's nixpkgs).
# pak's lockfile decides which packages; with `allowOffNixpkgs`, those nixpkgs
# cannot provide are built from the sources the lockfile pins.
{ inputs, ... }:
{
  plugins.r =
    {
      config,
      flake-parts-lib,
      lib,
      ...
    }:
    let
      cfg = config.nullkomma.r;
      rlib = import ../../../lib/r.nix { inherit lib; };
    in
    {
      options.perSystem = flake-parts-lib.mkPerSystemOption (
        { config, pkgs, ... }:
        {
          options.nullkomma.r.browser = lib.mkOption {
            type = lib.types.nullOr lib.types.package;
            default =
              if
                pkgs.stdenv.hostPlatform.isLinux
                && lib.elem "chromote" (map (p: p.package) (cfg.locked.packages or [ ]) ++ cfg.extraPackages)
              then
                pkgs.writeShellApplication {
                  name = "r-chromium-with-fonts";
                  text = ''
                    export FONTCONFIG_FILE=${config.nullkomma.fontconfig}
                    exec ${lib.getExe pkgs.chromium} "$@"
                  '';
                }
              else
                null;
            defaultText = lib.literalMD "Chromium with `nullkomma.fontconfig` on Linux when chromote (e.g. via shinytest2) is in pkg.lock or extraPackages; otherwise null";
            description = "Chrome-compatible browser for shinytest2/chromote. On macOS, null uses chromote's locally installed Chrome discovery; sandboxed browser tests require Linux or a supplied Nix browser.";
          };
          options.nullkomma.r.packages = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            readOnly = true;
            description = "Names of the R packages in `nullkomma.r.package`: those of the lockfile and `nullkomma.r.extraPackages`, pak, pkgload, languageserver, httpgd, later, rstudioapi, btw and mcptools.";
          };
          options.nullkomma.r.buildInputs = lib.mkOption {
            type = lib.types.attrsOf (lib.types.listOf lib.types.package);
            default = { };
            example = lib.literalExpression "{ sf = [ pkgs.gdal ]; }";
            description = "System libraries to add to the build of an R package, for packages whose needs nixpkgs does not know (typically `Remotes:`).";
          };
          options.nullkomma.r.package = lib.mkOption {
            type = lib.types.package;
            readOnly = true;
            description = "R, Rscript and radian with every package of `nullkomma.r.packages`, and the locale, `make`, testthat, browser and shinytest2 timeout environment of nullkomma's R workflows.";
          };
        }
      );
      config.perSystem = lib.mkIf cfg.enable (
        {
          system,
          config,
          pkgs,
          ...
        }:
        let
          pcfg = config.nullkomma.r;
          browser = pkgs.writeShellScript "r-chromium" ''
            # Chromium's namespace sandbox cannot nest inside the Nix build sandbox.
            if [[ -n "''${NIX_BUILD_TOP:-}" ]]; then
              exec ${lib.getExe pcfg.browser} --no-sandbox --disable-dev-shm-usage "$@"
            fi
            exec ${lib.getExe pcfg.browser} "$@"
          '';
          pkgsR = inputs.nixpkgs-r.legacyPackages.${system};
          base = pkgsR.rPackages;

          lock =
            if !builtins.pathExists (cfg.root + "/DESCRIPTION") then
              throw "nullkomma.r: `DESCRIPTION` is missing; R projects must be packages with a DESCRIPTION."
            else if cfg.locked == null then
              throw "nullkomma.r: the lockfile `pkg.lock` of DESCRIPTION is missing; create it with `nix run .#r-lock` (flakes only see files known to git)."
            else
              rlib.readLock {
                lock = cfg.locked;
                available = base;
                inherit (cfg) fields allowOffNixpkgs hashes;
              };

          lookup =
            name:
            final.${rlib.attrName name}
            or (throw "nullkomma.r: R package `${name}` is not in nixpkgs' `rPackages`; remove it from `nullkomma.r.extraPackages`.");
          # Unlike the rest of R's packages, the R package dependencies of these come from the lockfile.
          withoutRPackages = lib.filter (p: !(p ? rCommand));
          sourceOverrides = lib.mapAttrs' (
            name: s:
            let
              attr = rlib.attrName name;
              tree = fetchTree s.fetchTree;
              src =
                if s ? fetchurl then
                  pkgsR.fetchurl s.fetchurl
                else if s.subdir == "" then
                  tree
                else
                  "${tree}/${s.subdir}";
              deps = map lookup s.dependencies;
            in
            lib.nameValuePair attr (
              (base.${attr} or (base.buildRPackage {
                pname = name;
                inherit (s) version;
              })
              ).overrideAttrs
                (old: {
                  pname = name;
                  name = "r-${name}-${s.version}";
                  inherit src;
                  inherit (s) version;
                  R_PROFILE_USER = "/dev/null";
                  R_ENVIRON_USER = "/dev/null";
                  propagatedBuildInputs = deps ++ withoutRPackages (old.propagatedBuildInputs or [ ]);
                  nativeBuildInputs = deps ++ withoutRPackages (old.nativeBuildInputs or [ ]);
                })
            )
          ) lock.sources;
          changes = lib.mapAttrs' (
            name: libs:
            lib.nameValuePair (rlib.attrName name) (old: {
              buildInputs = old.buildInputs or [ ] ++ libs;
              # shortcut: rstudio/chromote#245 keeps each Chrome profile in R's tempdir; drop once nixpkgs has chromote 0.6.0.
              patches =
                old.patches or [ ]
                ++ lib.optional (name == "chromote" && old.version == "0.5.1") ../../../patches/chromote.patch
                # r-lib/pkgdown#2959: pkgdown publishes every Markdown file at the package root, AGENTS.md included.
                ++ lib.optional (name == "pkgdown") ../../../patches/pkgdown.patch;
            })
          ) (lib.genAttrs [ "chromote" "pkgdown" ] (_: [ ]) // pcfg.buildInputs);
          # A changed package takes its R dependencies from `final`, as the lockfile's do.
          change =
            attr:
            (sourceOverrides.${attr} or (base.override { overrides = removeAttrs overrides [ attr ]; }).${attr})
            .overrideAttrs;
          overrides = sourceOverrides // lib.mapAttrs change changes;
          final = base.override { inherit overrides; };
        in
        {
          config.nullkomma.agents.mcpServers.r = {
            type = "stdio";
            command = lib.getExe' pcfg.package "Rscript";
            args = [
              "--vanilla"
              "-e"
              ''invisible(mcptools::mcp_server(btw::btw_tools(c("docs", "env", "run", "sessioninfo"))))''
            ];
          };
          config.nullkomma.r = {
            packages = lib.unique (
              lock.nixpkgs
              ++ lib.attrNames lock.sources
              ++ cfg.extraPackages
              ++ [
                "btw"
                "httpgd"
                "languageserver"
                "later"
                "mcptools"
                "pak"
                "pkgload"
                "rstudioapi"
              ]
            );
            package = pkgs.symlinkJoin {
              name = "R-nullkomma";
              inherit (pkgsR.R) version;
              paths = [
                pkgsR.R
                pkgsR.radian
              ];
              # R's setup hook resolves the same transitive libraries as rWrapper.
              buildInputs = [ pkgsR.R ] ++ pkgsR.rWrapper.recommendedPackages ++ map lookup pcfg.packages;
              nativeBuildInputs = [ pkgs.makeWrapper ];
              postBuild = ''
                for bin in R Rscript radian; do
                  wrapProgram "$out/bin/$bin" --prefix R_LIBS_SITE : "$R_LIBS_SITE" ${
                    lib.escapeShellArgs (
                      lib.optionals pkgs.stdenv.hostPlatform.isLinux [
                        "--set"
                        "LOCALE_ARCHIVE"
                        "${pkgs.glibcLocales}/lib/locale/locale-archive"
                      ]
                      # mcptools locates its sockets with TMPDIR on macOS, which dev shells set per shell.
                      ++ lib.optionals pkgs.stdenv.hostPlatform.isDarwin [
                        "--run"
                        ''export MCPTOOLS_SOCKET_DIR="''${MCPTOOLS_SOCKET_DIR:-$(/usr/bin/getconf DARWIN_USER_TEMP_DIR)mcptools}"''
                      ]
                      ++ [
                        # rmarkdown, which btw renders help pages with, needs pandoc.
                        "--suffix"
                        "PATH"
                        ":"
                        "${pkgs.pandoc}/bin"
                        # R names its compilers by store path, but takes `make` from PATH.
                        "--set-default"
                        "MAKE"
                        (lib.getExe pkgs.gnumake)
                        "--set-default"
                        "R_BROWSER"
                        config.nullkomma.browse.command
                        "--set"
                        "LANG"
                        "en_US.UTF-8"
                        "--set"
                        "LC_ALL"
                        "en_US.UTF-8"
                        "--set"
                        "NOT_CRAN"
                        "true"
                      ]
                      ++ lib.optionals (pcfg.browser != null) [
                        "--set-default"
                        "CHROMOTE_CHROME"
                        "${browser}"
                      ]
                      # Upper limits for loaded machines, in milliseconds.
                      # Not R options, which child R processes of callr would not inherit.
                      ++ lib.optionals (lib.elem "shinytest2" pcfg.packages) [
                        "--set-default"
                        "SHINYTEST2_LOAD_TIMEOUT"
                        "60000"
                        "--set-default"
                        "SHINYTEST2_TIMEOUT"
                        "30000"
                      ]
                    )
                  }
                done
              '';
            };
          };
        }
      );
    };
}
