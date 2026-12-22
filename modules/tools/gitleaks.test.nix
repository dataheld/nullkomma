{
  partitions.dev.module.perSystem =
    {
      harness,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (harness)
        fixtures
        perSystem
        callFlakeWith
        project
        root
        ;
      customized = callFlakeWith {
        nullkomma.lint.gitleaks.allowlists = [ { paths = [ "^allowed[.]txt$" ]; } ];
      } (root + "/templates/default");
      scanner =
        flake:
        pkgs.writeShellScript "scan" ''
          exec ${lib.getExe (perSystem flake).treefmt.build.wrapper} --walk=filesystem --formatters=gitleaks "$@"
        '';
    in
    {
      checks.gitleaks = pkgs.runCommand "gitleaks-treefmt" { } ''
        ${project fixtures.template.outPath}
        scan=${scanner fixtures.template}
        printf 'ordinary project text\n' > clean.txt
        "$scan" clean.txt
        printf '%s%s\n' 'ghp_' 'xcW3BwhFZwDiTfeZpXyE2KJm6RQbnVhqUsa7' > secret.txt
        if "$scan" clean.txt secret.txt > scan.log 2>&1; then
          echo 'Secret scanner accepted a synthetic credential' >&2
          exit 1
        fi
        ! grep -qF 'xcW3BwhFZwDiTfeZpXyE2KJm6RQbnVhqUsa7' scan.log
        cp secret.txt allowed.txt
        cat > .gitleaks.toml <<'TOML'
        [extend]
        useDefault = true
        [[allowlists]]
        paths = ["^allowed[.]txt$"]
        TOML
        customized=${scanner customized}
        "$customized" allowed.txt
        if "$customized" secret.txt > scan.log 2>&1; then
          echo 'Project settings disabled the default rules' >&2
          exit 1
        fi
        if "$scan" allowed.txt > scan.log 2>&1; then
          echo 'Native configuration or treefmt cache bypassed Nix policy' >&2
          exit 1
        fi
        rm .gitleaks.toml
        printf 'secret.txt:github-pat:1\n' > .gitleaksignore
        if "$scan" secret.txt > scan.log 2>&1; then
          echo 'Native ignore file bypassed Nix policy' >&2
          exit 1
        fi
        touch "$out"
      '';
    };
}
