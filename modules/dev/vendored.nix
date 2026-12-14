{
  partitions.dev.module.perSystem.process-compose.dev.settings.processes = {
    update-vendored = {
      description = "Refresh all vendored third-party assets and dependency manifests";
      command = "true";
      disabled = true;
    };
    update-locks.depends_on.update-vendored.condition = "process_completed_successfully";
  };
}
