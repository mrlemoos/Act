# 0005. Install the local extraction runtime on first launch

Status: accepted
Date: 2026-12-07
Deciders: Leo

## Context

Character extraction required writers to install mlx-lm themselves before choosing a model. Leo requested automatic installation when Act first runs. Runtime packages and model weights have separate storage and network costs. Existing configured runtimes must remain usable.

## Decision

Start non-blocking setup on the first interactive launch. Reuse an existing configured or discovered runtime. Otherwise run a compiled TypeScript installer from the app bundle, installing uv, managed Python 3.12 and mlx-lm beneath Act's Application Support directory. Use the official uv installer with an unmanaged installation directory, without modifying shell profiles or system Python.

Verify the installed generation command with `--help` before configuring extraction. Persist the attempt, expose failure and explicit retry in Characters, support cancellation, and stop the process group on application termination. Skip automatic installation in background automation and test fixtures. Keep model weights explicitly selected and never download them as part of runtime setup.

## Alternatives

### Keep manual installation

Avoids bootstrap code but retains the setup step Leo asked to remove.

### Install into the user's shared Python or uv tools

Would couple Act to unrelated Python tools and modify shared installations. An app-owned environment isolates repair and dependencies.

## Consequences

- Fresh setup requires network access to Astral and Python package infrastructure. Installation errors remain visible and recoverable.
- Existing runtime choices remain authoritative. Automatic setup never upgrades them.
- The first installation resolves current mlx-lm packages. Fresh installations can differ; existing working environments are reused without upgrades.
- Runtime setup does not make extraction usable until a compatible model folder is selected.
- Scoped independent installer review was recommended before release; no delegation was authorised.

## Evidence

- [uv installer options](https://docs.astral.sh/uv/reference/installer/) documents unmanaged installations without shell modifications.
- [uv commands](https://docs.astral.sh/uv/reference/cli/) documents managed Python, virtual environments and package installation.
- [MLX-LM](https://github.com/ml-explore/mlx-lm) documents the Python package and generation command.
- TypeScript installer tests cover fresh setup, reuse, network failure and command verification failure. Native tests cover startup reuse, failure persistence and successful configuration across reopening.

## Linked specs

- [Character reference sheets](../specs/screenwriting/character-sheets.md)
