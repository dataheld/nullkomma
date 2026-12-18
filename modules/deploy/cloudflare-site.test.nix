{
  partitions.dev.module.perSystem =
    {
      harness,
      lib,
      pkgs,
      system,
      ...
    }:
    let
      inherit (harness)
        fixtures
        perSystem
        plugins
        raw
        task
        ;
      tfConfig =
        flake: (perSystem flake).terranix.terranixConfigurations.deploy.result.terraformConfiguration;
      # Any flake with a `packages.site`, without other plugins.
      bare = {
        imports = [ plugins.cloudflareSite ];
        nullkomma.cloudflareSite = {
          enable = true;
          worker = "bare-site";
        };
        perSystem =
          { pkgs, ... }:
          {
            packages.site = pkgs.writeTextDir "content.txt" "Independent static assets\n";
          };
      };
      private =
        access:
        raw {
          imports = [ bare ];
          nullkomma.cloudflareSite = {
            domain = "example.org";
            name = "private";
            inherit access;
          };
        };
      accessRules =
        access:
        let
          inherit ((tfConfig (private access)).value) resource;
        in
        {
          attached = resource.cloudflare_zero_trust_access_application.site.policies or [ ] != [ ];
          rules = lib.mapNullable (lib.getAttrs [
            "include"
            "require"
            "exclude"
          ]) (resource.cloudflare_zero_trust_access_policy.site or null);
        };
      inherit (fixtures) cloudflare closed;
      # What the plugin adds to the framework's outputs.
      added =
        let
          outputs = flake: {
            tools = map lib.getName (perSystem flake).nullkomma.devShell.packages;
            mcpServers = lib.attrNames (perSystem flake).nullkomma.agents.mcpServers;
            apps = lib.attrNames flake.apps.${system};
            packages = lib.attrNames flake.packages.${system};
            checks = lib.attrNames flake.checks.${system};
            tasks = lib.attrNames (perSystem flake).taskRunners.default.tasks;
            privacy = lib.attrNames flake.debug.config.nullkomma.privacy.sections;
            inherit (flake.debug.config.nullkomma) gitignore;
          };
          framework = outputs (raw { });
        in
        flake: lib.mapAttrs (name: lib.subtractLists framework.${name}) (outputs flake);
    in
    {
      nullkomma.nix.unit.tests.testSiteNeedsOpentofu = {
        expr =
          (raw {
            imports = [ bare ];
            nullkomma.opentofu.enable = false;
          }).debug.config.nullkomma.opentofu.enable;
        expectedError.msg = "conflicting definition values";
      };
      nullkomma.nix.unit.tests.testPrivateSitePrivacy = {
        expr = (added (private { })).privacy;
        expected = [
          "cloudflare"
          "cloudflareAccess"
        ];
      };
      nullkomma.nix.unit.tests.testAccessRules = {
        expr = lib.mapAttrs (_: accessRules) {
          nobody = { };
          domain.emailDomains = [ "determinate.systems" ];
          group.include = [ { group.id = "group-id"; } ];
          all = {
            emails = [ "jane@example.org" ];
            emailDomains = [ "example.net" ];
            accountMembers = true;
            include = [ { group.id = "group-id"; } ];
            require = [ { login_method.id = "github-id"; } ];
            exclude = [ { email.email = "joe@example.net"; } ];
          };
        };
        expected = {
          nobody = {
            attached = false;
            rules = null;
          };
          domain = {
            attached = true;
            rules = {
              include = [ { email_domain.domain = "determinate.systems"; } ];
              require = [ ];
              exclude = [ ];
            };
          };
          group = {
            attached = true;
            rules = {
              include = [ { group.id = "group-id"; } ];
              require = [ ];
              exclude = [ ];
            };
          };
          all = {
            attached = true;
            rules = {
              include = [
                { email.email = "jane@example.org"; }
                { email_domain.domain = "example.net"; }
                { cloudflare_account_member = { }; }
                { group.id = "group-id"; }
              ];
              require = [ { login_method.id = "github-id"; } ];
              exclude = [ { email.email = "joe@example.net"; } ];
            };
          };
        };
      };
      nullkomma.nix.unit.tests.testAccessEmailIsLiteral = {
        expr = accessRules { emails = [ "*@example.org" ]; };
        expectedError.msg = "use `emailDomains`";
      };
      nullkomma.nix.unit.tests.testAccessNarrowsAdmitted = {
        expr = accessRules { exclude = [ { email.email = "joe@example.net"; } ]; };
        expectedError.msg = "`require` and `exclude` only narrow";
      };
      nullkomma.nix.unit.tests.testToolingWithoutSite = {
        expr = map added [
          (raw {
            imports = [ plugins.cloudflare ];
            nullkomma.cloudflare.enable = true;
          })
          (raw bare)
        ];
        expected =
          let
            tooling = {
              tools = [ "wrangler" ];
              mcpServers = [
                "cloudflare-api"
                "cloudflare-docs"
              ];
            };
          in
          [
            (
              tooling
              // {
                apps = [ ];
                packages = [ ];
                checks = [ ];
                tasks = [ ];
                privacy = [ ];
                gitignore = [ ];
              }
            )
            (
              tooling
              // {
                mcpServers = tooling.mcpServers ++ [ "opentofu" ];
                apps = [ "deploy" ];
                packages = [
                  "deploy"
                  "site"
                ];
                checks = [ "cloudflare-validate" ];
                tasks = [
                  "cloudflare-deploy"
                  "cloudflare-plan"
                  "cloudflare-validate"
                ];
                privacy = [ "cloudflare" ];
                gitignore = [ "/.nullkomma/cloudflare/" ];
              }
            )
          ];
      };
      checks = {
        cloudflare-devshell =
          (raw {
            imports = [ bare ];
            nullkomma.devShell.enable = true;
            perSystem =
              { pkgs, ... }:
              {
                packages.site = lib.mkForce (pkgs.runCommand "unbuildable-site" { } "exit 1");
              };
          }).devShells.${system}.default;
        cloudflare-plan-offline =
          pkgs.runCommand "nullkomma-cloudflare-plan-offline"
            {
              nativeBuildInputs = [
                (perSystem cloudflare).terranix.terranixConfigurations.deploy.terraformWrapper.package
                pkgs.jq
              ];
            }
            ''
              export HOME=$TMPDIR CLOUDFLARE_API_TOKEN=0000000000000000000000000000000000000000
              export TF_VAR_account_id=00000000000000000000000000000000
              # Plan without backend, refresh or network.
              export HTTPS_PROXY=http://127.0.0.1:1
              plan() {
                jq 'del(.terraform.backend)' "$1" > config.tf.json
                tofu init -backend=false > /dev/null || return
                tofu plan -refresh=false -out=plan > /dev/null || return
                tofu show -json plan | jq '.planned_values.root_module.resources | map({key: .address, value: .values}) | from_entries'
              }
              site=${cloudflare.packages.${system}.site}
              assets=$(jq -r .resource.cloudflare_worker_version.site.assets.directory ${tfConfig cloudflare})
              cp -r "$site" expected-assets
              chmod -R u+w expected-assets
              rm expected-assets/_headers expected-assets/_redirects
              diff -r expected-assets "$assets"
              plan ${tfConfig cloudflare} | jq -e --arg site "$site" '
                ."cloudflare_worker.site" as $worker
                | ."cloudflare_worker_version.site" as $version
                | ."cloudflare_workers_custom_domain.subdomain" as $domain
                | $worker.name == "fixture-site"
                  and $worker.subdomain == {enabled: false, previews_enabled: false}
                  and $version.deploy
                  and ($version.modules | map({name, content_type, content_file}) | sort_by(.name)) == [
                    {name: "_headers", content_type: "text/plain", content_file: "\($site)/_headers"},
                    {name: "_redirects", content_type: "text/plain", content_file: "\($site)/_redirects"}
                  ]
                  and $domain.hostname == "www.example.org"
                  and $domain.service == "fixture-site"
              '
              # Serve the domain only once the Worker has content.
              jq -e '
                .resource.cloudflare_workers_custom_domain.subdomain.depends_on == ["cloudflare_worker_version.site"]
              ' ${tfConfig cloudflare}
              # Below the zone apex, Cloudflare finds the zone from the hostname.
              plan ${tfConfig closed} | jq -e '
                ."cloudflare_workers_custom_domain.subdomain".hostname == "closed.nullkomma.maxheld.de"
              '
              jq -e '
                .resource.cloudflare_workers_custom_domain.subdomain | has("zone_name") | not
              ' ${tfConfig closed}
              plan ${tfConfig (raw bare)} | jq -e '
                keys == ["cloudflare_worker.site", "cloudflare_worker_version.site"]
                  and (."cloudflare_worker_version.site".modules // [] | length == 0)
              '
              plan ${
                tfConfig (private {
                  emails = [
                    "jane@example.org"
                    "joe@example.com"
                  ];
                  emailDomains = [ "example.net" ];
                  require = [ { login_method.id = "identity-provider-id"; } ];
                  exclude = [ { email.email = "joe@example.net"; } ];
                })
              } | jq -e '
                ."cloudflare_zero_trust_access_application.site" as $app
                | ."cloudflare_zero_trust_access_policy.site" as $policy
                | $app.type == "self_hosted"
                  and ($app.destinations | map(.type)) == ["worker"]
                  and $policy.decision == "allow"
                  and ($policy.include | map(.email.email // .email_domain.domain) | sort)
                    == ["example.net", "jane@example.org", "joe@example.com"]
                  and ($policy.require | map(.login_method.id)) == ["identity-provider-id"]
                  and ($policy.exclude | map(.email.email)) == ["joe@example.net"]
              '
              jq -e '
                .resource.cloudflare_zero_trust_access_application.site.policies
                  == [{id: "''${cloudflare_zero_trust_access_policy.site.id}", precedence: 1}]
              ' config.tf.json
              plan ${
                tfConfig (private {
                  accountMembers = true;
                })
              } | jq -e '
                ."cloudflare_zero_trust_access_policy.site".include
                | length == 1 and .[0].cloudflare_account_member != null and .[0].email == null
              '
              plan ${tfConfig (private { })} | jq -e '
                (has("cloudflare_zero_trust_access_policy.site") | not)
                  and (."cloudflare_zero_trust_access_application.site".policies // [] | length == 0)
              '
              # Deploy content only once Access guards the Worker.
              jq -e '
                .resource.cloudflare_worker_version.site.depends_on
                  == ["cloudflare_zero_trust_access_application.site"]
              ' ${tfConfig (private { })}
              bareAssets=$(jq -r .resource.cloudflare_worker_version.site.assets.directory ${tfConfig (raw bare)})
              diff -r ${(raw bare).packages.${system}.site} "$bareAssets"
              # Sites deployed with cloudflare_workers_script must keep their Worker.
              tofu providers schema -json | jq '
                .provider_schemas[].resource_schemas as $schemas
                | {version: 4, serial: 1, lineage: "nullkomma", resources: [
                    {type: "cloudflare_workers_script", attributes: {script_name: "fixture-site"}},
                    {type: "cloudflare_workers_script_subdomain", attributes: {script_name: "fixture-site", enabled: false}}
                  ] | map({
                    mode: "managed",
                    name: "site",
                    type,
                    provider: "provider[\"registry.opentofu.org/cloudflare/cloudflare\"]",
                    instances: [{schema_version: $schemas[.type].version, attributes: (.attributes + {account_id: "0", id: "fixture-site"})}]
                  })}
              ' > terraform.tfstate
              plan ${tfConfig (raw bare)} > /dev/null
              tofu show -json plan | jq -e '
                [.resource_changes[] | select(.type | startswith("cloudflare_workers_script")) | .change.actions]
                  == [["forget"], ["forget"]]
              '
              rm terraform.tfstate
              mkdir identity && cd identity
              export TF_VAR_site_name=lap
              # Exercise our state-key wiring locally, without R2 credentials.
              jq '.terraform.backend = {local: {path: .terraform.backend.s3.key}}' ${
                tfConfig (raw {
                  imports = [ bare ];
                  nullkomma.cloudflareSite.worker = lib.mkForce null;
                })
              } > config.tf.json
              tofu init > /dev/null
              tofu plan -refresh=false > /dev/null
              if tofu plan -refresh=false -var=site_name=other > /dev/null 2>error; then
                echo "Changing the Worker identity must require backend reinitialization" >&2
                exit 1
              fi
              grep -q 'Backend initialization required' error
              touch $out
            '';
        cloudflare-name =
          let
            tofu = pkgs.writeShellScriptBin "tofu" ''
              set -eu
              test "''${TF_VAR_site_name:-}" = "$EXPECTED_NAME"
            '';
            wrapper =
              options:
              lib.getExe
                (perSystem (raw {
                  imports = [ bare ];
                  nullkomma.cloudflareSite = {
                    domain = "example.org";
                  }
                  // options;
                  perSystem.terranix.terranixConfigurations.deploy.terraformWrapper.package = lib.mkForce tofu;
                  perSystem.nullkomma.cloudflare.r2Credentials = lib.mkForce "";
                })).terranix.terranixConfigurations.deploy.result.terraformWrapper;
            inferredWrapper = wrapper { worker = lib.mkForce null; };
            namedWrapper = wrapper {
              name = "other-name";
              worker = lib.mkForce "other-name";
            };
            independentWrapper = wrapper { };
          in
          pkgs.runCommand "nullkomma-cloudflare-name" { nativeBuildInputs = [ pkgs.git ]; } ''
            export CLOUDFLARE_ACCOUNT_ID=account CLOUDFLARE_STATE_BUCKET=state
            export HOME=$TMPDIR/home
            mkdir -p "$HOME"
            export GIT_CONFIG_NOSYSTEM=1
            unset GIT_DIR GIT_WORK_TREE TF_VAR_site_name GITHUB_REPOSITORY
            git init -q
            git remote add origin https://github.com/owner/lap.git
            export EXPECTED_NAME=lap
            ${inferredWrapper} init
            git remote set-url origin git@github.com:owner/lap.git
            ${inferredWrapper} plan
            git remote set-url origin ssh://git@github.com/owner/lap.git
            ${inferredWrapper} plan
            export GITHUB_REPOSITORY=owner/from-ci EXPECTED_NAME=from-ci
            ${inferredWrapper} plan
            ${independentWrapper} plan
            export EXPECTED_NAME=""
            ${namedWrapper} plan
            unset GITHUB_REPOSITORY
            git remote remove origin
            ${namedWrapper} plan
            fails() {
              if ${inferredWrapper} plan > /dev/null 2>error; then
                echo "Expected name inference to fail" >&2
                exit 1
              fi
              grep -q "$1" error
            }
            fails 'Cannot infer Cloudflare name'
            for name in Uppercase under_score -leading trailing- "." lap.git "$(printf '%064d' 0)"; do
              export GITHUB_REPOSITORY="owner/$name"
              fails 'lowercase DNS label'
            done
            export GITHUB_REPOSITORY=owner/a EXPECTED_NAME=a
            ${inferredWrapper} plan
            export EXPECTED_NAME="$(printf '%063d' 0)"
            export GITHUB_REPOSITORY="owner/$EXPECTED_NAME"
            ${inferredWrapper} plan
            touch $out
          '';
        cloudflare-deploy =
          let
            tofu = pkgs.writeShellScriptBin "tofu" ''
              set -eu
              test "$TF_VAR_account_id" = "$CLOUDFLARE_ACCOUNT_ID"
              test "$AWS_ACCESS_KEY_ID" = r2-key
              test "$AWS_SECRET_ACCESS_KEY" = r2-secret
              test "$AWS_ENDPOINT_URL_S3" = "https://$CLOUDFLARE_ACCOUNT_ID.r2.cloudflarestorage.com"
              test "$TF_CLI_ARGS_init" = "-backend-config=bucket=$CLOUDFLARE_STATE_BUCKET"
              printf '%s\n' "$@" > "$CALLED"
            '';
            nix = pkgs.writeShellScriptBin "nix" ''
              set -eu
              test "$1" = run
              target="$2"
              shift 2
              if [[ "''${1-}" == -- ]]; then shift; fi
              case "$target" in
                .#deploy) exec ${deploy} "$@" ;;
                .#deploy.init) exec ${lib.getExe flake.packages.${system}.deploy.init} "$@" ;;
                .#deploy.terraform) exec ${lib.getExe flake.packages.${system}.deploy.terraform} "$@" ;;
                *) exit 1 ;;
              esac
            '';
            flake = raw {
              imports = [ bare ];
              perSystem.terranix.terranixConfigurations.deploy.terraformWrapper.package = lib.mkForce tofu;
              perSystem.nullkomma.cloudflare.r2Credentials = lib.mkForce "export AWS_ACCESS_KEY_ID=r2-key AWS_SECRET_ACCESS_KEY=r2-secret";
            };
            deploy = lib.getExe flake.packages.${system}.deploy;
          in
          pkgs.runCommand "nullkomma-cloudflare-deploy"
            {
              nativeBuildInputs = [
                pkgs.git
                nix
              ];
            }
            ''
              export CALLED=$PWD/called CLOUDFLARE_ACCOUNT_ID=account CLOUDFLARE_STATE_BUCKET=state
              ${deploy}
              test -f "$CALLED"
              rm "$CALLED"
              mkdir project
              cd project
              git init -q
              ${task flake "cloudflare-deploy"}
              test -f "$CALLED"
              ${task flake "cloudflare-plan"}
              printf '%s\n' plan > expected
              cmp expected "$CALLED"
              ${task flake "cloudflare-plan"} -target=cloudflare_worker.site
              printf '%s\n' plan -target=cloudflare_worker.site > expected
              cmp expected "$CALLED"
              touch $out
            '';
      };
    };
}
