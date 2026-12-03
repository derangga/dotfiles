# CLAUDE.md

## Why

This repository declares two Apple Silicon Macs with nix-darwin and home-manager. Make every change through Nix,
because a rebuild overwrites manual edits to managed files.

## What

| Path | Contents |
|---|---|
| `flake.nix` | Evaluates `den.nix` and exports `darwinConfigurations` |
| `den.nix` | Hosts, users and per-user config, built with [den](https://github.com/denful/den) |
| `darwin/` | System-level config, including Homebrew |
| `modules/` | home-manager config, one directory per tool. `modules/default.nix` is the entry point |
| `others/` | Claude Code notes and scripts, and wallpapers |

The hosts are `maclop` (user `derangga`) and `worklop` (user `sociolla`). These are flake names, which can differ from
the machine's hostname.

A module for both hosts goes in the `imports` list of `modules/default.nix`. A module for one host is imported from
that user's aspect in `den.nix`, so check there before you assume a module applies to both.

home-manager modules receive `hostname` and `terminal` as arguments, but no `username`.

## How to verify a change

`git add` new files first, because the flake cannot see untracked files.

```bash
nix fmt                                                      # rewrites files; CI fails if this changes anything
nix eval .#darwinConfigurations.maclop.system --raw          # CI runs this for both hosts
nix eval .#darwinConfigurations.worklop.system --raw
nix build .#darwinConfigurations.<host>.system --no-link     # full build, no sudo
```

Leave `darwin-rebuild switch` to the user. It needs `sudo` and changes the running system.

## Read when relevant

| File | Read it before you |
|---|---|
| `agent_docs/den.md` | edit `den.nix` |
| `modules/nixvim/leaf/README.md` | change the leaf views in Neovim. It has its own test |
| `modules/sketchybar/lua/README.md` | change the menu bar |
