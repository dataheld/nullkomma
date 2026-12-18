{
  inputs = {
    nullkomma.url = "https://flakehub.com/f/dataheld/nullkomma/0.1.*";
    nixpkgs.follows = "nullkomma/nixpkgs";
  };

  outputs =
    inputs:
    inputs.nullkomma.lib.mkFlake { inherit inputs; } {
      # Deployed from main, to check sign-in by hand.
      nullkomma.cloudflareSite = {
        enable = true;
        domain = "nullkomma.maxheld.de";
        name = "closed";
        worker = "nullkomma-closed";
        access.include = [
          { email.email = "maximilian.held83@gmail.com"; }
          { cloudflare_account_member = { }; }
        ];
      };
      perSystem =
        { pkgs, ... }:
        {
          packages.site = pkgs.writeTextDir "index.html" ''
            <!doctype html>
            <title>Closed test site</title>
            <p>This is a closed test site of nullkomma.
            Only the people on its access list can sign in.</p>
          '';
        };
    };
}
