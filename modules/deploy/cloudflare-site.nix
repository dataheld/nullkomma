{ config, inputs, ... }:
let
  inherit (config.flake.flakeModules) cloudflare opentofu;
in
{
  plugins.cloudflareSite =
    { config, lib, ... }:
    let
      cfg = config.nullkomma.cloudflareSite;
      label = "[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?";
      hostname = lib.types.strMatching "${label}(\\.${label})+";
      inferName = cfg.name == null && (cfg.domain != null || cfg.worker == null);
      siteName = if cfg.name == null then "\${var.site_name}" else cfg.name;
      workerName = if cfg.worker == null then siteName else cfg.worker;
      missing = "is required to plan or deploy; see https://github.com/dataheld/nullkomma#cloudflaresite";
      private = cfg.access != null;
      include = lib.optionals private (
        map (email: { email = { inherit email; }; }) cfg.access.emails
        ++ map (domain: { email_domain = { inherit domain; }; }) cfg.access.emailDomains
        ++ lib.optional cfg.access.accountMembers { cloudflare_account_member = { }; }
        ++ cfg.access.include
      );
      rules =
        description:
        lib.mkOption {
          type = lib.types.listOf (lib.types.attrsOf (lib.types.attrsOf lib.types.anything));
          default = [ ];
          inherit description;
        };
    in
    {
      imports = [
        cloudflare
        opentofu
      ];
      options.nullkomma.cloudflareSite = {
        access = lib.mkOption {
          type = lib.types.nullOr (
            lib.types.submodule {
              options = {
                accountMembers = lib.mkEnableOption "sign-in for members of the Cloudflare account, with the Cloudflare login method";
                emails = lib.mkOption {
                  type = lib.types.listOf (
                    lib.types.strMatching "[^@*[:space:]]+@[^@*[:space:]]+"
                    // {
                      description = "email address; Access matches `*` literally, so use `emailDomains` to admit a domain";
                    }
                  );
                  default = [ ];
                  example = [ "jane@example.org" ];
                  description = "Email addresses that may sign in, with a login method for invitees such as One-time PIN.";
                };
                emailDomains = lib.mkOption {
                  type = lib.types.listOf hostname;
                  default = [ ];
                  example = [ "example.org" ];
                  description = "Domains whose email addresses may all sign in, with the login methods of `emails`.";
                };
                include = rules "Further rules, any of which admits a person, such as `{ group.id = \"<Access group ID>\"; }`.";
                require = rules "Rules that every admitted person must also match, such as `{ login_method.id = \"<identity provider ID>\"; }`.";
                exclude = rules "Rules that keep out a person whom the other rules admit, such as `{ email.email = \"jane@example.org\"; }`.";
              };
            }
          );
          default = null;
          description = "Who may sign in to the Worker through Cloudflare Access; null makes it public, `{ }` admits no one. The account needs Zero Trust. `include`, `require` and `exclude` take [Access selectors](https://developers.cloudflare.com/cloudflare-one/access-controls/policies/#selectors) as the Cloudflare API and Terraform write them. Selectors that name an identity provider, group, list or other Zero Trust resource need it set up in the account first; selectors that check data the privacy section does not name, such as device posture, need a section of their own in `nullkomma.privacy.sections`.";
        };
        domain = lib.mkOption {
          type = lib.types.nullOr hostname;
          default = null;
          example = "example.org";
          description = "Existing Cloudflare zone, or a subdomain of one, serving `<name>.<domain>`; null disables the shorthand.";
        };
        name = lib.mkOption {
          type = lib.types.nullOr (lib.types.strMatching label);
          default = null;
          description = "Subdomain label and default Worker name; null infers the repository name from `GITHUB_REPOSITORY` or Git origin at deployment time.";
        };
        worker = lib.mkOption {
          type = lib.types.nullOr (lib.types.strMatching "[a-z0-9][a-z0-9-]*");
          default = cfg.name;
          defaultText = lib.literalExpression "config.nullkomma.cloudflareSite.name";
          description = "Worker serving `packages.site`; also keys its Terraform state.";
        };
      };
      config = lib.mkIf cfg.enable {
        nullkomma.cloudflare.enable = true;
        nullkomma.opentofu.enable = true;
        nullkomma.gitignore = [ "/.nullkomma/cloudflare/" ];
        nullkomma.privacy.sections.cloudflare = {
          order = 200;
          markdown = {
            en = ./_cloudflare-site/privacy.en.md;
            de = ./_cloudflare-site/privacy.de.md;
          };
        };
        nullkomma.privacy.sections.cloudflareAccess = lib.mkIf private {
          order = 210;
          markdown = {
            en = ./_cloudflare-site/access.en.md;
            de = ./_cloudflare-site/access.de.md;
          };
        };
        perSystem =
          { config, pkgs, ... }:
          let
            inherit (config.packages) site;
            tf = config.terranix.terranixConfigurations.deploy;
            provider =
              (import inputs.terraform-providers-bin { nixpkgs = pkgs; }).providers.cloudflare.cloudflare;
            account_id = "\${var.account_id}";
            worker_id = "\${cloudflare_worker.site.id}";
            # Like Wrangler, upload these as settings rather than publishing them;
            # the provider uploads every file in the assets directory.
            settings = ''
              ''${[for name in ["_headers", "_redirects"] : {
                name = name
                content_type = "text/plain"
                content_file = "${site}/''${name}"
              } if fileexists("${site}/''${name}")]}'';
            assets = pkgs.runCommand "site-assets" { } ''
              cp -r ${site} $out
              chmod -R u+w $out
              rm -f $out/_headers $out/_redirects
            '';
            validate = configuration: ''
              cd "$(mktemp -d)"
              ln -s ${configuration} config.tf.json
              ${lib.getExe tf.terraformWrapper.package} init -backend=false
              ${lib.getExe tf.terraformWrapper.package} validate
            '';
          in
          {
            # terranix also exports packages.deploy, whose .init, .plan, ... `nix run` falls back to.
            apps.deploy = {
              type = "app";
              program = lib.getExe config.packages.deploy;
              meta.description = "Publish the site to Cloudflare";
            };
            # These use the caller's `nix` to evaluate the working tree, not the dev shell's build of it.
            process-compose.dev.settings.processes =
              lib.mapAttrs
                (name: p: {
                  namespace = "cloudflare";
                  inherit (p) description;
                  command = pkgs.writeShellApplication {
                    inherit name;
                    inherit (p) text;
                  };
                  disabled = true;
                })
                {
                  cloudflare-deploy = {
                    description = "Publish the site to Cloudflare";
                    text = "exec nix run .#deploy";
                  };
                  cloudflare-plan = {
                    description = "Show the changes cloudflare-deploy would make; args go to `tofu plan`";
                    text = ''
                      nix run .#deploy.init
                      exec nix run .#deploy.terraform -- plan "$@"
                    '';
                  };
                  cloudflare-validate = {
                    description = "Validate the Cloudflare Terraform configuration";
                    text = ''
                      configuration="$(nix build --no-link --print-out-paths .#deploy.config)"
                      ${validate ''"$configuration"''}
                    '';
                  };
                }
              // {
                check.depends_on.cloudflare-validate.condition = "process_completed_successfully";
              };
            checks.cloudflare-validate = pkgs.runCommand "cloudflare-validate" { } ''
              export HOME="$TMPDIR"
              ${validate tf.result.terraformConfiguration}
              touch "$out"
            '';
            terranix = {
              exportDevShells = false;
              terranixConfigurations.deploy = {
                workdir = ".nullkomma/cloudflare";
                terraformWrapper = {
                  package = pkgs.opentofu.withPlugins (_: [ provider ]);
                  extraRuntimeInputs = lib.optional inferName pkgs.git;
                  prefixText = ''
                    export TF_IN_AUTOMATION=1 TF_INPUT=0 TF_CLI_ARGS_apply=-auto-approve
                    ${lib.optionalString inferName ''
                      if [[ -n "''${GITHUB_REPOSITORY:-}" ]]; then
                        name="''${GITHUB_REPOSITORY#*/}"
                      else
                        if ! repository="$(git remote get-url origin)"; then
                          echo "Cannot infer Cloudflare name; set nullkomma.cloudflareSite.name or configure Git origin." >&2
                          exit 1
                        fi
                        name="''${repository##*/}"
                        name="''${name%.git}"
                      fi
                      if [[ ! "$name" =~ ^${label}$ ]]; then
                        echo "Cloudflare repository name must be a lowercase DNS label (1-63 characters); set nullkomma.cloudflareSite.name." >&2
                        exit 1
                      fi
                      export TF_VAR_site_name="$name"
                    ''}
                    export TF_VAR_account_id="''${CLOUDFLARE_ACCOUNT_ID:?${missing}}"
                    ${config.nullkomma.cloudflare.r2Credentials}
                    export AWS_ENDPOINT_URL_S3="https://$CLOUDFLARE_ACCOUNT_ID.r2.cloudflarestorage.com"
                    export TF_CLI_ARGS_init="-backend-config=bucket=''${CLOUDFLARE_STATE_BUCKET:?${missing}}"
                  '';
                };
                modules = lib.singleton {
                  terraform = {
                    required_providers.cloudflare = {
                      source = "cloudflare/cloudflare";
                      inherit (provider) version;
                    };
                    backend.s3 = {
                      key = "${workerName}.tfstate";
                      region = "auto";
                      use_lockfile = true;
                      use_path_style = true;
                    }
                    // lib.genAttrs [
                      "skip_credentials_validation"
                      "skip_metadata_api_check"
                      "skip_region_validation"
                      "skip_requesting_account_id"
                      "skip_s3_checksum"
                    ] (_: true);
                  };
                  assertions = lib.optional private {
                    assertion = include != [ ] || cfg.access.require ++ cfg.access.exclude == [ ];
                    message = "nullkomma.cloudflareSite.access: `require` and `exclude` only narrow whom `emails`, `emailDomains`, `accountMembers` and `include` admit; set one of these.";
                  };
                  variable.account_id.type = "string";
                  variable.site_name = lib.mkIf inferName {
                    type = "string";
                    validation = {
                      condition = "\${can(regex(\"^${label}$\", var.site_name))}";
                      error_message = "Cloudflare name must be a lowercase DNS label (1-63 characters).";
                    };
                  };
                  # Sites deployed before cloudflare_worker keep their Worker,
                  # once `tofu import cloudflare_worker.site <account_id>/<worker>` adopts it.
                  removed =
                    map
                      (from: {
                        inherit from;
                        lifecycle.destroy = false;
                      })
                      [
                        "cloudflare_workers_script.site"
                        "cloudflare_workers_script_subdomain.site"
                      ];
                  resource = {
                    cloudflare_worker.site = {
                      inherit account_id;
                      name = workerName;
                      # Serve only on the custom domains.
                      subdomain = {
                        enabled = false;
                        previews_enabled = false;
                      };
                    };
                    cloudflare_zero_trust_access_policy.site = lib.mkIf (include != [ ]) {
                      inherit account_id include;
                      inherit (cfg.access) require exclude;
                      name = workerName;
                      decision = "allow";
                    };
                    # Guards the Worker on every hostname, not only the ones set here.
                    cloudflare_zero_trust_access_application.site = lib.mkIf private {
                      inherit account_id;
                      name = workerName;
                      type = "self_hosted";
                      destinations = lib.singleton {
                        type = "worker";
                        inherit worker_id;
                      };
                      policies = lib.optional (include != [ ]) {
                        id = "\${cloudflare_zero_trust_access_policy.site.id}";
                        precedence = 1;
                      };
                    };
                    cloudflare_worker_version.site = {
                      inherit account_id worker_id;
                      deploy = true;
                      assets = {
                        directory = "${assets}";
                        config.not_found_handling = "404-page";
                      };
                      modules = settings;
                    }
                    // lib.optionalAttrs private {
                      depends_on = [ "cloudflare_zero_trust_access_application.site" ];
                    };
                    cloudflare_workers_custom_domain = lib.optionalAttrs (cfg.domain != null) {
                      subdomain = {
                        inherit account_id;
                        hostname = "${siteName}.${cfg.domain}";
                        service = "\${cloudflare_worker.site.name}";
                        depends_on = [ "cloudflare_worker_version.site" ];
                      };
                    };
                  };
                };
              };
            };
          };
      };
    };
}
