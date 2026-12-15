# `nix run .#r-lock`: pak resolves DESCRIPTION into `pkg.lock`
# against the PPM snapshot matching nixpkgs (source packages, so the lockfile
# does not depend on the platform it was created on);
# `r-lock-check` fails once that snapshot moves on, as it does with nixpkgs-r.
{ inputs, ... }:
{
  plugins.r =
    { config, lib, ... }:
    let
      cfg = config.nullkomma.r;
      fields = lib.concatMapStringsSep ", " builtins.toJSON cfg.fields;
    in
    {
      config.perSystem = lib.mkIf cfg.enable (
        {
          pkgs,
          system,
          ...
        }:
        let
          pkgsR = inputs.nixpkgs-r.legacyPackages.${system};
          description = "Resolve DESCRIPTION into the R lockfile (pkg.lock) with pak, at the PPM snapshot `nullkomma.r.snapshot`";
          repo = "https://packagemanager.posit.co/cran/${cfg.snapshot}";
          lockfile = lib.escapeShellArg "./${cfg.prefix}pkg.lock";
          lock = pkgs.writeShellApplication {
            name = "r-lock";
            runtimeInputs = [
              pkgs.coreutils
              pkgs.git
              (pkgsR.rWrapper.override { packages = [ pkgsR.rPackages.pak ]; })
            ];
            text = ''
              while [ ! -f flake.nix ] && [ "$PWD" != / ]; do cd ..; done
              description=${lib.escapeShellArg "./${cfg.prefix}DESCRIPTION"}
              lockfile=${lockfile}
              if [ ! -f "$description" ]; then
                echo "nullkomma: $description not found; R projects must be packages" >&2
                exit 1
              fi
              tmp="$(mktemp -d)"
              trap 'rm -rf "$tmp"' EXIT
              mkdir "$tmp/library"
              cp "$description" "$tmp/DESCRIPTION"
              (
                cd "$tmp"
                Rscript --vanilla - <<'EOF'
                  options(repos = c(CRAN = ${builtins.toJSON repo}), pkg.platforms = "source")
                  pak::lockfile_create("deps::.", lockfile = "pkg.lock", lib = "library", dependencies = c(${fields}))
              EOF
              )
              cp "$tmp/pkg.lock" "$lockfile"
              if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
                git add -- "$lockfile"
              fi
              echo "nullkomma: wrote $lockfile; commit it"
            '';
          };
        in
        {
          apps.r-lock = {
            type = "app";
            program = lib.getExe lock;
            meta.description = description;
          };
          process-compose.dev.settings.processes = {
            r-lock = {
              namespace = "r";
              inherit description;
              command = lock;
              disabled = true;
            };
            r-lock-check = {
              namespace = "r";
              description = "Check that pkg.lock is resolved against the PPM snapshot `nullkomma.r.snapshot`";
              command = pkgs.writeShellApplication {
                name = "r-lock-check";
                runtimeInputs = [ pkgs.jq ];
                runtimeEnv.REPO = repo;
                text = ''
                  lockfile=${lockfile}
                  jq -e 'all(.packages[] | select(.repotype == "cran"); .metadata.RemoteRepos == env.REPO)' \
                    "$lockfile" > /dev/null || {
                    echo "nullkomma: $lockfile is not resolved against $REPO; run nk r-lock." >&2
                    exit 1
                  }
                '';
              };
              watch.paths = [ { path = "${cfg.prefix}pkg.lock"; } ];
            };
            check.depends_on.r-lock-check.condition = "process_completed_successfully";
          };
        }
      );
    };
}
