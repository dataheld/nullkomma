# R2's S3 credentials for an API token are its ID and the SHA-256 of its value:
# https://developers.cloudflare.com/r2/api/tokens/#get-s3-api-credentials-from-an-api-token
# Account API tokens verify under their account; /user/tokens/verify is for user tokens.
{
  coreutils,
  curl,
  jq,
  lib,
}:
let
  missing = "is required to derive R2 S3 credentials";
in
''
  : "''${CLOUDFLARE_API_TOKEN:?${missing}}" "''${CLOUDFLARE_ACCOUNT_ID:?${missing}}"
  # Keep the token out of curl's arguments, which other processes can read,
  # and out of any logging that a ~/.curlrc might switch on.
  AWS_ACCESS_KEY_ID="$(
    printf 'Authorization: Bearer %s\n' "$CLOUDFLARE_API_TOKEN" |
      ${lib.getExe curl} --disable --silent --show-error --header @- \
        "https://api.cloudflare.com/client/v4/accounts/$CLOUDFLARE_ACCOUNT_ID/tokens/verify" |
      ${lib.getExe jq} --exit-status --raw-output \
        'if .success then .result.id else "Cannot verify CLOUDFLARE_API_TOKEN: \(.errors | map(.message) | join("; "))\n" | halt_error end'
  )"
  AWS_SECRET_ACCESS_KEY="$(
    printf %s "$CLOUDFLARE_API_TOKEN" |
      ${lib.getExe' coreutils "sha256sum"} |
      ${lib.getExe' coreutils "cut"} --delimiter ' ' --fields 1
  )"
  # GitHub Actions hides the secrets a workflow names in its logs,
  # but not values derived from them.
  if [[ "''${GITHUB_ACTIONS:-}" == true ]]; then
    echo "::add-mask::$AWS_SECRET_ACCESS_KEY" >&2
  fi
  export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY
''
