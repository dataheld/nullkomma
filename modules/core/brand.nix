# A brand flake contributes privacy sections; R and Quarto can opt into its theme.
{
  framework =
    { config, lib, ... }:
    let
      inherit (config.nullkomma) brand;
      # The controller opens a policy, email contact follows it and data subject
      # rights close it.
      order = {
        controller = 100;
        email = 150;
        rights = 900;
      };
    in
    {
      options.nullkomma.brand = lib.mkOption {
        type = lib.types.nullOr lib.types.attrs;
        default = null;
        apply =
          brand:
          lib.throwIf (brand != null && !brand.lib ? footer)
            "nullkomma.brand has no `lib.footer`, so sites would lose their imprint link: update the brand flake"
            brand;
        example = lib.literalExpression "inputs.brand";
        description = "Brand flake with `lib.brand`, a [brand.yml](https://posit-dev.github.io/brand-yml/); `lib.footer`, a Quarto [`page-footer`](https://quarto.org/docs/websites/website-navigation.html#page-footer) with Markdown in `left` and a list of absolute links in `right`; and optional privacy texts in `lib.privacy.<section>.<language>`.";
      };
      config.nullkomma.privacy.sections = lib.mkIf (brand != null) (
        lib.mapAttrs (name: markdown: {
          order = order.${name} or 500;
          inherit markdown;
        }) (brand.lib.privacy or { })
      );
    };
}
