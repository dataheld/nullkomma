# The shell in which process-compose runs commands: Bash, but when a command or process-compose ends, even by SIGKILL,
# everything that the command started is stopped.
# process-compose itself signals only a command's process group, which programs such as R's processx leave,
# and stops nothing when it is killed.
# These are found by an environment variable that they inherit, and by their parents and process groups,
# because macOS hides the environment of its own programs and of hardened ones, such as Chrome.
# macOS has no kernel feature for this (https://developer.apple.com/forums/thread/851230),
# and Linux's need user namespaces or cgroups, which hosts may withhold.
# processx can supervise its processes, but testthat and rcmdcheck don't ask for it, and it misses the R of `R CMD check`.
# A process that is meant to stay unsets NK_CONTAIN and leaves the process group, as in browse.nix.
{
  bash,
  coreutils,
  daemons ? [ ],
  gawk,
  lib,
  unixtools,
  writeShellApplication,
}:
writeShellApplication {
  name = "nk-contain";
  text = ''
    # The command of a daemon ends once it has started the daemon.
    daemons=(${lib.escapeShellArgs daemons})
    for daemon in "''${daemons[@]}"; do
      [[ $daemon != "''${PC_PROC_NAME-}" ]] || exec ${lib.getExe bash} "$@"
    done
    id="$$-$EPOCHREALTIME"
    ps=${lib.getExe unixtools.ps}
    # Relations are lost once a parent is gone, so the processes found before count too.
    find_left() {
      mapfile -t left < <(
        "$ps" axeww -o pid=,ppid=,pgid=,stat=,command= |
          LC_ALL=C ${lib.getExe gawk} -v id="$id" -v self="$$" -v caller="$caller" -v watchdog="$watchdog" -v known="''${known[*]}" '
            BEGIN { split(known, pids, " "); for (i in pids) left[pids[i]] }
            # ps can leave the state blank, and the next field is then the command.
            /^ *[0-9]+ +[0-9]+ +[0-9]+ Z/ || $3 == watchdog { next }
            { parent[$1] = $2; group[$1] = $3 }
            $3 == self || index($0, id) { left[$1] }
            END {
              do {
                before = count
                count = 0
                # `nk` runs a task in the group of its caller.
                for (pid in left) if (caller != "" && group[pid] != caller) groups[group[pid]]
                for (pid in parent) if (pid in left || parent[pid] in left || group[pid] in groups) { left[pid]; count++ }
              } while (count != before)
              for (pid in left) if (pid in parent) print pid
            }
          '
      )
      known=("''${left[@]}")
      ((''${#left[@]}))
    }
    watch() {
      trap "" HUP INT TERM
      set +m
      watchdog=$BASHPID known=()
      while running; do pause; done
      # What is left may be shutting down already, so it first gets the 10 s that process-compose gives by default.
      signals=(0 TERM)
      for ((waited = 0; ; waited++)); do
        find_left || break
        ((waited % 10)) || kill -"''${signals[waited / 10]-KILL}" "''${left[@]}" || true
        pause
      done
    }
    # process-compose may leave a dead command unreaped while its output is still open.
    running() {
      read -r parent stat < <("$ps" -o ppid=,stat= -p "$$") && [[ $parent == "$PPID" && $stat != Z* ]]
    }
    pause() { ${lib.getExe' coreutils "sleep"} 1; }
    caller=$("$ps" -o pgid= -p "$$") || true
    # Job control gives the watchdog a group of its own, so that it outlives signals to this one;
    # the subshell keeps it from being a child of the command, which might wait for all of its children.
    (
      set -m
      watch < /dev/null &> /dev/null &
    )
    # Nested calls keep the outer id, so that the outer watchdog finds their processes too.
    NK_CONTAIN="''${NK_CONTAIN-}:$id" exec ${lib.getExe bash} "$@"
  '';
}
