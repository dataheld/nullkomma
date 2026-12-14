# `update` runs the processes it depends on, which update flake inputs,
# then `update-locks` from a new evaluation of the updated flake,
# so that the lockfiles `update-locks` depends on follow the new inputs;
# add to either with `depends_on`.
{
  framework.perSystem =
    { system, ... }:
    {
      process-compose.dev.settings.processes = {
        update = {
          namespace = "nullkomma";
          description = "Update flake inputs, then the other lockfiles";
          disabled = true;
          # Uses the project's own `nix`, which may differ from Nixpkgs'.
          command = ''nix run ".#taskRunners.${system}.default" -- update-locks'';
        };
        update-locks = {
          namespace = "nullkomma";
          description = "Update lockfiles other than flake.lock against the locked flake inputs";
          disabled = true;
          command = "true";
        };
      };
    };
}
