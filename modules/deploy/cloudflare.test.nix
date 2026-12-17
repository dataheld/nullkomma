{
  partitions.dev.module.perSystem =
    { lib, pkgs, ... }:
    let
      # Cloudflare's token verification, knowing one token of one account.
      curl = pkgs.writeShellScriptBin "curl" ''
        if [[ "$*" == *cfat_* ]]; then
          echo "The token must not be in curl's arguments, which other processes can read" >&2
          exit 1
        fi
        if [[ "$(cat)" == "Authorization: Bearer cfat_test-token" \
          && "''${!#}" == https://api.cloudflare.com/client/v4/accounts/account/tokens/verify ]]; then
          echo '{"success":true,"errors":[],"messages":[],"result":{"id":"token-id","status":"active"}}'
        else
          echo '{"success":false,"errors":[{"code":1000,"message":"Invalid API Token"}],"messages":[],"result":null}'
        fi
      '';
      credentials = pkgs.writeShellApplication {
        name = "credentials";
        text = ''
          ${pkgs.callPackage ./_cloudflare/r2-credentials.nix { inherit curl; }}
          printf '%s\n' "$AWS_ACCESS_KEY_ID" "$AWS_SECRET_ACCESS_KEY"
        '';
      };
    in
    {
      checks.cloudflare-r2-credentials = pkgs.runCommand "nullkomma-cloudflare-r2-credentials" { } ''
        export CLOUDFLARE_ACCOUNT_ID=account CLOUDFLARE_API_TOKEN=cfat_test-token
        export AWS_ACCESS_KEY_ID=other-key AWS_SECRET_ACCESS_KEY=other-secret
        hash=703f00a94053161716978e1f97e4e96d69e2b16d69728bae0daf20076aaf675a
        printf '%s\n' token-id "$hash" > expected
        ${lib.getExe credentials} > actual 2> log
        cmp expected actual
        test ! -s log
        GITHUB_ACTIONS=true ${lib.getExe credentials} > actual 2> log
        cmp expected actual
        printf '::add-mask::%s\n' "$hash" | cmp - log
        fails() {
          if ${lib.getExe credentials} > /dev/null 2> error; then
            echo "Expected R2 credentials to fail with: $1" >&2
            exit 1
          fi
          grep -q "$1" error
        }
        (unset CLOUDFLARE_API_TOKEN; fails CLOUDFLARE_API_TOKEN)
        (unset CLOUDFLARE_ACCOUNT_ID; fails CLOUDFLARE_ACCOUNT_ID)
        (export CLOUDFLARE_API_TOKEN=cfat_other; fails 'Invalid API Token')
        (export CLOUDFLARE_ACCOUNT_ID=other; fails 'Invalid API Token')
        touch $out
      '';
    };
}
