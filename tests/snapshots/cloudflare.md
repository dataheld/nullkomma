# `nk` in `tests/fixtures/cloudflare`

```text
Available recipes:
    [nullkomma]
    all *args                 # Format, build and run every check
    check *args               # Run the checks that `nix flake check` also runs
    flake-check *args         # Run every check sandboxed, on Git-tracked files, as CI does; args go to `nix flake check`
    link-files *args          # Link nullkomma's files from the Nix store, as entering the dev shell does; --replace <path>... first deletes files of yours there
    project-files *args       # Check that project files have the lines nullkomma requires
    treefmt *args             # Format and lint all files
    update *args              # Update flake inputs, then the other lockfiles
    update-locks *args        # Update lockfiles other than flake.lock against the locked flake inputs
    write-files *args         # Create missing project files; --overwrite [<file>...] replaces committed ones, all by default, to reconcile with git diff
    mcp                       # Serve the tasks as MCP tools over stdio, for agents
    graph *args               # Print the task dependency graph; args go to `process-compose graph` (default: -f mermaid)

    [cloudflare]
    cloudflare-deploy *args   # Publish the site to Cloudflare
    cloudflare-plan *args     # Show the changes cloudflare-deploy would make; args go to `tofu plan`
    cloudflare-validate *args # Validate the Cloudflare Terraform configuration

    [gitleaks]
    gitleaks-git *args        # Scan Git history for secrets; treefmt scans the files

    [jscpd]
    jscpd *args               # Find duplicated code

    [nix]
    flake-checker *args       # Check that flake.lock pins a recent, upstream Nixpkgs
    flake-update *args        # Update flake inputs in flake.lock and dev/flake.lock, all or those named
```
