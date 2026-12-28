# `r-contain <command>` runs R and, when R or r-contain ends, however it ends, kills every process that R started.
# processx starts R's subprocesses in sessions of their own, out of reach of signals to R's process group,
# and R stops them only when SIGINT unwinds it (#329).
# They are found by an environment variable that they inherit, because macOS has nothing like Linux's PID namespaces.
# macOS hides the environment of its own programs, such as /bin/sleep, so those are not found.
{ unixtools, writeShellApplication }:
writeShellApplication {
  name = "r-contain";
  runtimeInputs = [ unixtools.ps ];
  text = ''
    id="$$-$EPOCHREALTIME"
    started() {
      ps axeww -o pid=,command= | while read -r pid command; do
        if [[ "$command" == *"R_CONTAIN="*"$id"* ]]; then echo "$pid"; fi
      done
    }
    # Job control gives the watchdog a process group of its own, so that it outlives signals to this one.
    # Only this shell holds the other end of its stdin, which the kernel closes even after a SIGKILL.
    set -m
    coproc {
      trap "" HUP INT TERM
      read -r || true
      while mapfile -t pids < <(started) && ((''${#pids[@]})); do
        kill -KILL "''${pids[@]}" 2>/dev/null || true
        sleep 0.1
      done
    }
    set +m
    # Nested calls keep the outer id, so that the outer watchdog finds their processes too.
    R_CONTAIN="''${R_CONTAIN-}:$id" "$@"
  '';
}
