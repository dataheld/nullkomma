# Agent Skills for R: nullkomma's own, and Posit's that fit its workflow.
# Posit's r-package-development runs devtools and air directly,
# and r-cli-app installs launchers outside Nix, so they are left out.
{ inputs, ... }:
{
  plugins.r =
    { config, lib, ... }:
    let
      cfg = config.nullkomma.r;
      posit = name: "${inputs.posit-skills}/r-lib/${name}";
    in
    {
      config.nullkomma.agents.skills = lib.mkIf cfg.enable (
        {
          nk-r-design = ./_agents/nk-r-design;
          nk-r-package-development = ./_agents/nk-r-package-development;
        }
        // lib.genAttrs (
          [
            "r-cli"
            "r-lifecycle"
            "r-mirai"
            "r-tidyverse-style"
          ]
          ++ lib.optional cfg.testthat.enable "r-testthat"
          ++ lib.optionals cfg.cranBound [
            "r-cran-extrachecks"
            "r-cran-status"
          ]
        ) posit
      );
    };
}
