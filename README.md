# ai-agent-riscv-port-collection

Run Claude Code, OpenAI Codex CLI and Google Antigravity CLI (`agy`) on RISC-V Linux.

These tools have no RISC-V build. This repo runs their official x86-64 builds with
[Box64](https://github.com/ptitSeb/box64), which runs x86-64 programs on RISC-V. It needs a patched Box64, from
the `kito-dev` branch of [kito-cheng/box64](https://github.com/kito-cheng/box64/tree/kito-dev). The installer
downloads a prebuilt copy of it, or builds it from source.

You do not need x86 builds of the tools, QEMU or x86 libraries.

## What you need

- riscv64 Linux with glibc. The prebuilt Box64 comes in two builds, and the installer picks one:

  | Build    | For                                         | Needs           |
  |----------|---------------------------------------------|-----------------|
  | `rva23`  | RVA23 CPUs, such as the SpacemiT K3         | glibc 2.38      |
  | `rv64gc` | Other RISC-V CPUs, such as the SpacemiT K1  | glibc 2.38      |

  With an older glibc, use `--build-box64`.
- 2 GB of free disk for Claude Code, plus 1 GB each for Codex and agy
- These packages (Debian or Ubuntu names):

```sh
sudo apt install curl ripgrep util-linux python3
```

`jq` can replace `python3`. To build Box64 from source, you also need:

```sh
sudo apt install git cmake make gcc binutils
```

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/kito-cheng/ai-agent-riscv-port-collection/main/install.sh | bash
```

To pass options, add `-s --` and the options:

```sh
curl -fsSL https://raw.githubusercontent.com/kito-cheng/ai-agent-riscv-port-collection/main/install.sh \
    | bash -s -- --agents claude,codex
```

From a clone of this repo, run `./install.sh` with the same options.

The script does these steps:

1. Downloads the prebuilt Box64 for your CPU and checks its checksum. With `--build-box64`, it builds Box64
   instead, which takes about 20 minutes on 8 cores.
2. Copies Box64 to `~/.local/share/claude-box64/`. All launchers use this copy.
3. Copies the launchers to `~/.local/bin/`: `claude`, `codex` and `agy`.
4. Downloads each tool from its official source and checks its checksum.
5. Tests that each tool runs.

It saves the `--agents` list and the proxy choice, so a later run updates the same tools.

Options:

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

## First run

```sh
claude      # or: codex, agy
```

Log in when it asks. The first run is slow because Box64 must translate the code. It saves the result, so later
runs are faster.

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
curl -fsSL https://raw.githubusercontent.com/kito-cheng/ai-agent-riscv-port-collection/main/uninstall.sh | bash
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
| `~/.cache/ai-agent-riscv/`      | Box64 source and build from `--build-box64`, about 1.1 GB. You can delete it |

## Problems

| Problem                                                     | Fix                                                    |
|-------------------------------------------------------------|--------------------------------------------------------|
| `missing tool: ...`                                         | Install the packages above                             |
| `... does not run on this machine`                          | Your glibc is too old for the prebuilt Box64. Use      |
|                                                             | `--build-box64`                                        |
| `Exec format error` from `grep`, `find` or `rg`             | Start the tool with this launcher, not the x86 file. A |
|                                                             | new version may also have changed how it works; roll   |
|                                                             | back                                                   |
| The file is "not UTF-8", or `~/.claude.json` is "corrupted" | Your Box64 is too old. Run the installer again         |
| Crash after an update                                       | `<tool> --box64-rollback`                              |
| `Not logged in`                                             | Run the tool and log in                                |
| `this only runs on riscv64`                                 | You are on x86. See "Shared home folder"               |

## Limits

- Tested on SpacemiT K3 (X100 cores, Bianbu 4.0, VLEN 256 and 1024) with the `rva23` build, and SpacemiT K1 (X60
  cores, Debian 13) with the `rv64gc` build. The K1 traps on misaligned vector accesses, so Box64 does not use the
  vector extension there, which makes it slower.
- Background sessions (`claude --bg`) are not tested.
- Codex runs commands without its sandbox (see above).
- Codex voice input is not supported: it needs x86 GStreamer libraries.
- The Claude Code `--allowedTools=Grep,Glob` change uses internal behavior that a new version may change.
- The Box64 patches are for personal use. They are not sent to upstream Box64. Upstream does not take AI-written
  pull requests, and these patches were written with AI.
- The tools are not part of this repo. The installer downloads them from Anthropic, npm (OpenAI) and Google.

## Making a Box64 release

The prebuilt Box64 is a release of [kito-cheng/box64](https://github.com/kito-cheng/box64/releases). Build the
`rva23` archive on an RVA23 machine with GCC 15, and the `rv64gc` archive on a machine with the oldest glibc you
want to support:

```sh
scripts/build-box64.sh --rva23 --package box64-riscv64-rva23.tar.gz
scripts/build-box64.sh --package box64-riscv64-rv64gc.tar.gz
```

Test them, then upload both archives and their `.sha256` files to a new release and mark it as the latest.
`install.sh` always takes the latest release.
