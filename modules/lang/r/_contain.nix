# `r-contain <command>` passes the first SIGHUP, SIGINT or SIGTERM on to R as SIGINT.
# processx starts R's subprocesses in sessions of their own, and R stops them only when SIGINT unwinds it (#329).
# Later signals are ignored: a second SIGINT can interrupt R while it stops them.
{ writeShellApplication }:
writeShellApplication {
  name = "r-contain";
  text = ''
    set -m
    "$@" &
    command=$!
    trap 'trap "" HUP INT TERM; kill -INT -- -"$command" 2>/dev/null || true' HUP INT TERM
    status=0
    while kill -0 "$command" 2>/dev/null; do
      if wait "$command"; then status=0; else status=$?; fi
    done
    exit "$status"
  '';
}
