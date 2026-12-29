# The shell in which process-compose runs commands: Bash, but when a command or process-compose ends, even by SIGKILL,
# everything that the command started is stopped.
# process-compose itself signals only a command's process group, which programs such as R's processx leave,
# and stops nothing when it is killed.
# They are found by an environment variable that they inherit:
# macOS has no kernel feature for this (https://developer.apple.com/forums/thread/851230),
# and Linux's need user namespaces or cgroups, which hosts may withhold.
# macOS hides the environment of its own programs, such as /bin/sleep, so only the group finds those.
{
  coreutils,
  lib,
  unixtools,
  writeShellApplication,
}:
writeShellApplication {
  name = "nk-contain";
  text = ''
    id="$$-$EPOCHREALTIME"
    ps=${lib.getExe unixtools.ps}
    leftovers() {
      "$ps" axeww -o pid=,pgid=,stat=,command= | while read -r pid pgid stat command; do
        if [[ $stat != Z* && ($pgid == "$$" || $command == *"$id"*) ]]; then echo "$pid"; fi
      done
    }
    watch() {
      trap "" HUP INT TERM
      while running; do pause; done
      signal=TERM
      while mapfile -t pids < <(leftovers) && ((''${#pids[@]})); do
        kill -"$signal" "''${pids[@]}" || true
        pause
        signal=KILL
      done
    }
    # process-compose may leave a dead command unreaped while its output is still open.
    running() {
      read -r ppid stat < <("$ps" -o ppid=,stat= -p "$$") && [[ $ppid == "$PPID" && $stat != Z* ]]
    }
    pause() { ${lib.getExe' coreutils "sleep"} 1; }
    # Job control gives the watchdog a group of its own, so that it outlives signals to this one;
    # the subshell keeps it from being a child of the command, which might wait for all of its children.
    (
      set -m
      watch < /dev/null &> /dev/null &
    )
    # Nested calls keep the outer id, so that the outer watchdog finds their processes too.
    NK_CONTAIN="''${NK_CONTAIN-}:$id" exec "$BASH" "$@"
  '';
}
