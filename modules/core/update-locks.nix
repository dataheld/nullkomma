# `update-locks` runs the processes it depends on,
# which update lockfiles other than flake.lock against the evaluated flake inputs;
# add to it with `depends_on`.
{
  framework.perSystem.process-compose.dev.settings.processes.update-locks = {
    namespace = "nullkomma";
    description = "Update lockfiles other than flake.lock against the locked flake inputs";
    disabled = true;
    command = "true";
  };
}
