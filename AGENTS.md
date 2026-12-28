# Agent notes

## Check flake.parts first

nullkomma is a set of [flake-parts](https://flake.parts) modules. Before
building or changing anything, check whether flake-parts or an existing
flake-parts module already solves it:

1. Read the relevant pages on <https://flake.parts>, including the guides and
   the `flake-parts-lib` helpers (e.g. `mkTransposedPerSystemModule`,
   `importApply`, `importAndPublish`) and the optional extras (`flakeModules`,
   `modules`, `partitions`, `touchup`, …).
1. Search the module catalog: the sidebar of <https://flake.parts>, and
   `render.inputs` in
   [flake.parts-website's `flake.nix`](https://github.com/hercules-ci/flake.parts-website/blob/main/flake.nix),
   which lists more modules than the menu shows.
1. Read the source when docs are thin; it's usually short.

Prefer an existing module, then contributing upstream, then writing our own.
Every new input lands in every consumer's `flake.lock`; dev-only inputs go in
[`dev/flake.nix`](dev/flake.nix) (the `dev` partition's `extraInputsFlake`).

### Decisions so far

| Module                                                                          | Decision                                                                                                                       |
| ------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| treefmt-nix                                                                     | used, imported by the framework                                                                                                |
| [process-compose-flake](https://flake.parts/options/process-compose-flake.html) | used: defines all tasks and process trees; up is kept only for its flake schemas                                               |
| flake-parts `flakeModules`, `modules`, `partitions`                             | used for exports and dev-only evaluation                                                                                       |
| nix-unit                                                                        | not its flake module: the `nix` plugin runs `pkgs.nix-unit` itself, so projects get no extra input                             |
| [files](https://flake.parts/options/files.html)                                 | not used: its files are generated _and committed_; ours are linked read-only from the store, or project-owned and only checked |
| [devshell](https://flake.parts/options/devshell.html)                           | not used: own builder and command menu overlap with up tasks                                                                   |
| [make-shell](https://flake.parts/options/make-shell.html)                       | not used: would add a consumer input for ~30 lines of `mkShell` wrapper                                                        |
| [std](https://flake.parts/options/std.html)                                     | not used: heavy framework with many inputs                                                                                     |
| [mission-control](https://flake.parts/options/mission-control.html)             | not used: deprecated; tasks use process-compose-flake                                                                          |
| [pydev](https://flake.parts/options/pydev.html)                                 | not used: built on poetry2nix, not uv                                                                                          |

Revisit these when the module or our needs change.

### Publishing upstream

nullkomma exports `flakeModules.<plugin>`, `flakeModules.framework` and
`flakeModules.default` (also as `modules.flake.*`), and the `options-doc` check
renders their options the way flake.parts does. Listing nullkomma on
flake.parts takes a PR adding it to flake.parts-website's `render.inputs`.

Candidates for upstreaming instead of keeping here:

- typed process-compose `watch` options in
  [process-compose-flake](https://github.com/Platonic-Systems/process-compose-flake)
  (#276), and the `taskRunners`/`processTrees` schemas in
  [flake-schemas](https://github.com/DeterminateSystems/flake-schemas) (#278);
- read-only store links for Git-ignored files in
  [mightyiam/files](https://github.com/mightyiam/files);
- editor-neutral language servers (`nullkomma.editor`) as a standalone module.

## Plugins

Peer plugins never read each other's options;
shared values are framework options any plugin may set or read.
A plugin that builds on another imports its `flakeModules.<name>`,
which flake-parts loads once, and sets `nullkomma.<name>.enable = true`
where it needs it, as `cloudflareSite` does with `cloudflare` and `opentofu`.
Templates only select plugins and options.
Plugins don't upgrade anything on their own:
for a file that follows from pinned versions,
a plugin adds a check whose failure names the task that relocks or regenerates it.
Name each kind of upgrade with its verb from README's "Upgrading".
After changing what a plugin adds, use the update-integration-matrix skill.

**MCP servers are for looking things up;
the agent's shell is for anything that runs the project.**
Clients may start a server in another checkout than the agent's.

## Skills

Ship a skill with the plugin it is about,
so that a project gets only the skills for the plugins it enables.
Name it `nk-<topic>`:
consumers can tell it from their own skills,
and their `AGENTS.md` points agents at `nk-*`.
Skills for work on nullkomma itself come from the `dev` partition,
so that they reach agents here, but not consumers.
Don't commit a skill into `.agents/skills/` or `.claude/skills/`:
each agent reads only its own folder, and nullkomma links every skill into each.

`skills/nk-adopt` is the exception.
It is for projects that do not use nullkomma yet, so no flake can deliver it;
agents get it by installing this repository as an Agent Plugin,
and that format requires `skills/` at the root.

## Tests

A plugin's tests sit next to it in `*.test.nix`, using the `harness` from
[`modules/dev/tests.nix`](modules/dev/tests.nix), which evaluates the projects
in `tests/fixtures` as consumers would.
Test what nullkomma does (its wiring and configuration), not upstream tools.

## Patching upstream tools

Keep behavior patches as `patches/<tool>.patch`, applied through `overrideAttrs`
`patches`; temporary fixes for upstream breakage may stay inline.
Linter configuration lives in Nix. Reuse treefmt-nix options, generate any required
config files in the Nix store and pass them explicitly; disable native discovery.
Don't wrap formatters in scripts, pass `options`:
treefmt's cache [can't see inside a wrapper](https://github.com/numtide/treefmt/issues/149).
Don't patch tools to merge shared and project configuration.

## Stay vanilla

Generated sites use stock Quarto and Bootstrap: set options only to switch on
features, and leave layout, spacing and styling to Quarto's defaults and brand.yml.
Don't restate defaults, and add custom CSS only for what neither offers. Check
rendered pages on narrow and wide screens before changing presentation.

## nullkomma

This project's development environment comes from [nullkomma](https://github.com/dataheld/nullkomma).
Its README shows [how to list its options](https://github.com/dataheld/nullkomma#configuring).
Run commands inside its dev shell: `nix develop --command <command>`.
Don't rely on `direnv exec`:
direnv blocks each new Git worktree until the user allows it.
`nk` lists the project's workflows;
`nk <name> [args]` runs one in the working tree.
Under `process-compose up`, tasks that rerun on changes may run in a copy,
named in their logs.

Workflows that serve until stopped, such as previews,
also start their prerequisites.
Run them in the background,
read the logs of each process with `process-compose process logs <name>`,
and stop them with `process-compose down`.
Each working tree has its own process-compose server.

Check your work locally, from fastest to strictest:

1. While you work, run the narrowest task that covers the change.
1. Before you report a change as done, run `nk all`, then `nk flake-check`,
   and fix what fails.
   `nk all` formats, builds and runs every check in the working tree.
   `nk flake-check` runs all checks sandboxed, as CI does,
   and sees only files that Git tracks: `git add` new files first.

Skills for nullkomma itself are in `.agents/skills/nk-*`.
Entering the dev shell links the version that this checkout locks,
so enter it before you read one, and read the `SKILL.md` there.
A skill of the same name that your harness lists can be another version:
in a Git worktree, some harnesses load skills from the main checkout.
