# riscv-agents

[中文版](README.zh-TW.md)

Run Claude Code, OpenAI Codex CLI and Google Antigravity CLI (`agy`) on your RISC-V board!

These tools have no RISC-V build, but we have the amazing [Box64](https://github.com/ptitSeb/box64)! It runs x86
programs fast on other architectures.

In testing we found that they need some extra changes to run correctly, so this repo uses a patched Box64, from
the `kito-dev` branch of [kito-cheng/box64](https://github.com/kito-cheng/box64/tree/kito-dev). The installer
downloads a prebuilt copy of it, or builds it from source.

Install with one command:

```sh
curl -fsSL https://raw.githubusercontent.com/kito-cheng/riscv-agents/main/install.sh | bash
```

On a terminal, the installer asks which tools to install, checks what your system needs and tells you what is
missing, then asks before it starts. It installs Claude Code, Codex and agy by default. To pick tools without the
questions, use `--agents`:

```sh
curl -fsSL https://raw.githubusercontent.com/kito-cheng/riscv-agents/main/install.sh \
    | bash -s -- --agents codex
```

All options:

| Option             | Use                                                                                      |
|--------------------|------------------------------------------------------------------------------------------|
| `--prefix DIR`     | Install into `DIR/bin` and `DIR/share`. Default: `~/.local`                              |
| `--agents LIST`    | Tools to install, from `claude,codex,agy`. Default: the last list, or all three          |
| `--build-box64`    | Build Box64 from source instead of downloading it                                        |
| `--noproxy`        | Clear proxy settings when a tool starts                                                  |
| `--keep-proxy`     | Keep proxy settings. This is the default                                                 |
| `--force`          | Replace a `claude`, `codex` or `agy` command that is not from this installer. The old    |
|                    | file becomes `<name>.bak.<time>`                                                         |
| `--claude VERSION` | Install this Claude Code version: `latest`, `stable` or a version such as `2.1.346`      |
| `-y`, `--yes`      | Ask no questions. This is also what happens when there is no terminal                    |

Without `--force`, the script does not change a `claude`, `codex` or `agy` that is already there, and it does not
install that tool.

If the `bin` folder is not in your `PATH`, add it in your shell startup file:

```sh
export PATH="$HOME/.local/bin:$PATH"
```

## Shared home folder

If x86 and RISC-V machines share one `$HOME`, do not use the default folder. A RISC-V `claude` in `~/.local/bin`
breaks `claude` on x86. Use another folder:

```sh
curl -fsSL .../install.sh | bash -s -- --prefix ~/.local/riscv64
```

Then add the folder to `PATH` only on RISC-V, in your shell startup file:

```sh
if [ "$(uname -m)" = riscv64 ]; then
    export PATH="$HOME/.local/riscv64/bin:$PATH"
fi
```

Use the same `--prefix` each time you run `install.sh` or `uninstall.sh`.

All machines share `~/.claude`, `~/.claude.json`, `~/.codex` and `~/.gemini`, so you log in once. RISC-V
machines with different CPU features (such as VLEN) do not load each other's saved translations. This is safe,
but a machine may need to translate again.

## Commands

Each launcher has the same commands. They are shown here for `claude`:

| Command                   | Use                             |
|---------------------------|---------------------------------|
| `claude update`           | Update to the latest version    |
| `claude update stable`    | Update to the stable version    |
| `claude update 2.1.346`   | Change to a set version         |
| `claude --box64-status`   | Show installed versions         |
| `claude --box64-rollback` | Go back to the previous version |

`codex update` takes `latest` or a version such as `0.177.4`. `agy update` always installs the latest version,
because its release server only offers that one.

`update` tests the new version first. If the test fails, you keep the old version. The tools do not update by
themselves. `claude install` and `agy install` do not work.

To update Box64 and the launchers, run the install command again with the same options.

## What the launchers change

All tools:

- Run under the shared Box64, with exact float to integer conversion (`BOX64_DYNAREC_FASTROUND=0`).

Claude Code:

- Adds `--allowedTools=Grep,Glob`. Without it, Claude Code replaces `grep` and `find` in Bash with x86 programs,
  which fail. Grep and Glob use your system `rg`.
- Turns off its own updates.

Codex:

- Runs commands without Codex's sandbox: it adds `-c sandbox_mode="danger-full-access"` unless you pick a
  sandbox with `-s`, `--sandbox`, `--full-auto` or `--dangerously-bypass-approvals-and-sandbox`. The sandbox is
  x86-64 code that filters x86-64 system call numbers, and it crashes here. Approvals still work as you set them.
- Keeps the x86 order of memory writes (`BOX64_DYNAREC_STRONGMEM=2`). Without it, Codex can crash at random. This
  makes CPU-heavy work about 1.8 times slower; Codex mostly waits for the network, so you will rarely notice.
- Replaces the x86 `rg` in the Codex package with a link to your system `rg`.
- Turns off the update check at startup.

agy:

- Sets `GODEBUG=asyncpreemptoff=1`. Go's preemption signal does not work under Box64 and corrupts memory.
  Programs that agy starts inherit this setting.
- Sets `BOX64_DYNAREC_BIGBLOCK=0`. Without it, the first start takes minutes.
- Turns off agy's own updates (`AGY_CLI_DISABLE_AUTO_UPDATE=true`).

## Check after an update

The update tests do not log in, so they cannot test the tools. Start a session and ask the agent to:

1. Run `type grep` (Claude Code) or `command -v rg` (Codex) in its shell. It must show a normal path, such as
   `/usr/bin/grep`.
2. Read a long file with non-English text. It must not say the file is not UTF-8.
3. Edit a file.

If something is wrong, run `<tool> --box64-rollback`.

## Remove

```sh
curl -fsSL https://raw.githubusercontent.com/kito-cheng/riscv-agents/main/uninstall.sh | bash
```

Add `-s -- --prefix DIR` if you installed with `--prefix`. This keeps `~/.claude`, `~/.claude.json`, `~/.codex`
and `~/.gemini`, which hold your logins and settings.

## Settings

Set these in your environment. To change the proxy choice, run the installer with `--noproxy` or `--keep-proxy`.

| Name                            | Use                                                                         |
|---------------------------------|-----------------------------------------------------------------------------|
| `BOX64_DYNAREC_FASTROUND`       | Default `0`. `2` also works. Do not use `1`: JavaScript number conversion   |
|                                 | gives wrong results                                                         |
| `BOX64_DYNAREC_STRONGMEM`       | Codex default `2`. With `0`, Codex can crash at random                      |
| `CLAUDE_BOX64_CHANNEL`          | Default version for `claude update`: `latest` or `stable`                   |
| `<TOOL>_BOX64_DYNACACHE_FOLDER` | Cache folder. `<TOOL>` is `CLAUDE`, `CODEX` or `AGY`                        |
| `<TOOL>_BOX64_BIN`              | Run this file instead of the installed version                              |
| `BOX64_RELEASE_URL`             | Where `install.sh` gets the prebuilt Box64                                  |
| `BOX64_REPO`, `BOX64_BRANCH`    | Box64 source for `--build-box64`                                            |
| `JOBS`                          | Build jobs for `--build-box64`                                              |

## Where files go

| Path                            | What                                                                         |
|---------------------------------|------------------------------------------------------------------------------|
| `DIR/bin/<tool>`                | Launchers `claude`, `codex` and `agy`. `DIR` is `~/.local` by default        |
| `DIR/share/claude-box64/`       | Box64, Claude Code and `config`. Keeps two Claude Code versions              |
| `DIR/share/codex-box64/`        | Codex. Keeps two versions                                                    |
| `DIR/share/agy-box64/`          | agy. Keeps two versions                                                      |
| `~/.cache/box64/<size>-<time>/` | Saved translations, one folder per Box64 build. Old folders stay; you can    |
|                                 | delete them                                                                  |
| `~/.cache/riscv-agents/`        | Box64 source and build from `--build-box64`, about 1.1 GB. You can delete it |

## Problems

| Problem                                                     | Fix                                                    |
|-------------------------------------------------------------|--------------------------------------------------------|
| `MISSING  Packages: ...`                                    | Install them with apt or apk, as the installer         |
|                                                             | suggests                                               |
| `... does not run on this machine`                          | Your glibc is too old for the prebuilt Box64. Use      |
|                                                             | `--build-box64`                                        |
| `Box64 needs a Linux distribution with glibc or musl`       | Use a distribution based on glibc (such as Debian) or  |
|                                                             | musl (such as Alpine)                                  |
| `Exec format error` from `grep`, `find` or `rg`             | Start the tool with this launcher, not the x86 file. A |
|                                                             | new version may also have changed how it works; roll   |
|                                                             | back                                                   |
| The file is "not UTF-8", or `~/.claude.json` is "corrupted" | Your Box64 is too old. Run the installer again         |
| Crash after an update                                       | `<tool> --box64-rollback`                              |
| The tool crashes                                            | Box64 writes its messages, with the crash dump, to     |
|                                                             | `~/.local/share/<tool>-box64/logs/box64-<pid>.log`     |
| `Not logged in`                                             | Run the tool and log in                                |
| `this only runs on riscv64`                                 | You are on x86. See "Shared home folder"               |

## Limits

- Tested on SpacemiT K3 (X100 cores, Bianbu 4.0, VLEN 256 and 1024) with the `rva23` build, and SpacemiT K1 (X60
  cores, Debian 13) with the `rv64gc` build. The K1 traps on misaligned vector accesses, so Box64 does not use the
  vector extension there, which makes it slower. On musl distributions such as Alpine, the `musl` build (rv64gc)
  is tested on a StarFive VisionFive 2 (U74 cores, Alpine 3.25).
- Background sessions (`claude --bg`) are not tested.
- Codex runs commands without its sandbox (see above).
- Codex voice input is not supported: it needs x86 GStreamer libraries.
- The Claude Code `--allowedTools=Grep,Glob` change uses internal behavior that a new version may change.
- The Box64 patches are for personal use. They are not sent to upstream Box64. Upstream does not take AI-written
  pull requests, and these patches were written with AI.
- The tools are not part of this repo. The installer downloads them from Anthropic, npm (OpenAI) and Google.

