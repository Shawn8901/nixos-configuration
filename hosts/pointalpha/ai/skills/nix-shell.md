---
name: nix-shell
description: Run CLI utilities (like jq, yq, python3, curl) on NixOS using temporary nix-shell environments instead of global package managers. Use whenever executing shell commands that require tools not installed in the base environment.
compatibility: opencode
---

## Environment Constraints

You are running on **NixOS**. Standard Linux FHS paths and imperative system package managers do not work here.

- **NEVER** run imperative system package managers or global installers (`apt`, `apt-get`, `yum`, `dnf`, `pacman`, `brew`, `apk`, `pip install --user`, `npm install -g`, etc.).
- **NEVER** assume common CLI tools (`jq`, `yq`, `python3`, `sqlite3`, `ripgrep`, `fd`, `ffmpeg`, `gh`, etc.) are globally installed in `$PATH`.

## How to Run Tools

When you need a CLI utility or runtime to inspect data, run scripts, or perform tasks, wrap the execution in a temporary `nix-shell`:

```bash
nix-shell -p <package> --run "<command>"
```

### Examples

- **Parsing JSON with `jq`:**
  ```bash
  nix-shell -p jq --run "jq '.items[] | .name' data.json"
  ```
- **Parsing YAML with `yq`:**
  ```bash
  nix-shell -p yq-go --run "yq '.spec.containers' deployment.yaml"
  ```
- **Running Python with third-party libraries:**
  ```bash
  nix-shell -p "python3.withPackages (ps: with ps; [ requests pyyaml ])" --run "python3 script.py"
  ```
- **Combining multiple tools in one shell:**
  ```bash
  nix-shell -p curl jq --run "curl -s https://example.com | jq ."
  ```

## Workflow Rules

1. **Check before running:** If a project already has a `flake.nix` or `shell.nix` in the working directory, prefer `nix develop -c <command>` or `nix-shell --run "<command>"` to use the project's pinned dependencies.
2. **Use `--run`:** Always pass `--run "..."` to `nix-shell` so the command executes non-interactively and exits cleanly. Do not open an interactive `nix-shell` session.
3. **Package naming:** Remember that some Nixpkgs attribute names differ from the binary name (e.g., `yq-go` or `python3Packages.yq`, `ripgrep` for `rg`, `fd` for `fd`). If a package name fails, check with `nix-instantiate --eval -E 'with import <nixpkgs> {}; builtins.hasAttr "<pkg>" pkgs'`.
