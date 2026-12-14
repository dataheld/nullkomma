# `update` runs the processes it depends on,
# which update pins of upstream versions, independently of one another;
# add to it with `depends_on`.
# What is derived from these pins has a check that names the task to update it.
{
  framework.perSystem.process-compose.dev.settings.processes.update = {
    namespace = "nullkomma";
    description = "Update flake inputs and other pins of upstream versions; then run nk all, which names what else to update";
    disabled = true;
    command = "true";
  };
}
