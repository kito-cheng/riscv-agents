# riscv-agents

[English](README.md)

在你的 RISC-V 開發板上執行 Claude Code、OpenAI Codex CLI 和 Google Antigravity CLI（`agy`）吧!

這些工具沒有 RISC-V 版本, 但是我們有神奇的 [Box64](https://github.com/ptitSeb/box64)!
他可以讓 x86 的程式快速的在不同架構執行.

目前測試過程中發現需要一些額外的修改才能正確的執行, 目前使用修改過的 Box64 版本
([kito-cheng/box64](https://github.com/kito-cheng/box64/tree/kito-dev)) 的 `kito-dev` 分支。
安裝程式會下載預先建置好的版本，或從原始碼建置。

只要透過以下指令安裝! 安裝程式會檢查你的系統缺少什麼，並告訴你怎麼補上。

```sh
curl -fsSL https://raw.githubusercontent.com/kito-cheng/riscv-agents/main/install.sh | bash
```

預設會安裝 claude, codex 以及 agy, 但如果你只想安裝其中一個, 可以在安裝過程中選擇，或是透過 `--agents` 指定：

```sh
curl -fsSL https://raw.githubusercontent.com/kito-cheng/riscv-agents/main/install.sh \
    | bash -s -- --agents codex
```

所有的選項如下：

| 選項               | 用途                                                                      |
|--------------------|---------------------------------------------------------------------------|
| `--prefix DIR`     | 安裝到 `DIR/bin` 和 `DIR/share`。預設：`~/.local`                         |
| `--agents LIST`    | 要安裝的工具，從 `claude,codex,agy` 中選。預設：上次的清單，或全部三個    |
| `--build-box64`    | 從原始碼建置 Box64，而不是下載                                            |
| `--noproxy`        | 工具啟動時清除 proxy 設定                                                 |
| `--keep-proxy`     | 保留 proxy 設定。這是預設值                                               |
| `--force`          | 取代不是這個安裝程式裝的 `claude`、`codex` 或 `agy` 指令。舊檔案會改名為  |
|                    | `<name>.bak.<time>`                                                       |
| `--claude VERSION` | 安裝這個 Claude Code 版本：`latest`、`stable` 或像 `2.1.346` 這樣的版本號 |
| `-y`, `--yes`      | 不問任何問題。沒有終端機時也是這樣                                        |

沒有 `--force` 時，腳本不會動到已經存在的 `claude`、`codex` 或 `agy`，也不會安裝那個工具。

如果 `bin` 資料夾不在 `PATH` 裡，請在 shell 的啟動檔中加入：

```sh
export PATH="$HOME/.local/bin:$PATH"
```

## 共用的家目錄

如果 x86 和 RISC-V 機器共用同一個 `$HOME`，不要用預設的資料夾。放在 `~/.local/bin` 的 RISC-V `claude` 會讓
x86 上的 `claude` 壞掉。請改用另一個資料夾：

```sh
curl -fsSL .../install.sh | bash -s -- --prefix ~/.local/riscv64
```

然後在 shell 啟動檔中，只在 RISC-V 上把這個資料夾加進 `PATH`：

```sh
if [ "$(uname -m)" = riscv64 ]; then
    export PATH="$HOME/.local/riscv64/bin:$PATH"
fi
```

每次執行 `install.sh` 或 `uninstall.sh` 都要用同樣的 `--prefix`。

所有機器共用 `~/.claude`、`~/.claude.json`、`~/.codex` 和 `~/.gemini`，所以只要登入一次。CPU 功能不同（例如
VLEN 不同）的 RISC-V 機器不會載入彼此存下的轉譯結果。這是安全的，只是某台機器可能需要重新轉譯。

## 指令

每個啟動器都有相同的指令。這裡以 `claude` 為例：

| 指令                      | 用途               |
|---------------------------|--------------------|
| `claude update`           | 更新到最新版本     |
| `claude update stable`    | 更新到 stable 版本 |
| `claude update 2.1.346`   | 換成指定版本       |
| `claude --box64-status`   | 顯示已安裝的版本   |
| `claude --box64-rollback` | 回到前一個版本     |

`codex update` 接受 `latest` 或像 `0.177.4` 這樣的版本號。`agy update` 永遠安裝最新版本，因為它的發布伺服器
只提供最新版。

`update` 會先測試新版本。測試失敗的話，會保留舊版本。這些工具不會自己更新。`claude install` 和 `agy install`
無法使用。

要更新 Box64 和啟動器，用同樣的選項再執行一次安裝指令。

## 啟動器做了哪些改變

所有工具：

- 在共用的 Box64 下執行，並使用精確的浮點數轉整數（`BOX64_DYNAREC_FASTROUND=0`）。

Claude Code：

- 加上 `--allowedTools=Grep,Glob`。沒有這個的話，Claude Code 會把 Bash 裡的 `grep` 和 `find` 換成 x86 程式，
  而那會失敗。Grep 和 Glob 會使用你系統上的 `rg`。
- 關閉它自己的更新。

Codex：

- 不用 Codex 的 sandbox 執行指令：除非你用 `-s`、`--sandbox`、`--full-auto` 或
  `--dangerously-bypass-approvals-and-sandbox` 選了 sandbox，否則會加上 `-c sandbox_mode="danger-full-access"`。
  sandbox 是過濾 x86-64 系統呼叫編號的 x86-64 程式碼，在這裡會 crash。核准（approval）設定照常有效。
- 保持 x86 的記憶體寫入順序（`BOX64_DYNAREC_STRONGMEM=2`）。沒有這個的話，Codex 可能隨機 crash。這會讓吃 CPU
  的工作慢約 1.8 倍；不過 Codex 大多時間在等網路，所以你很少會感覺到。
- 把 Codex 套件裡的 x86 `rg` 換成指向系統 `rg` 的連結。
- 關閉啟動時的更新檢查。

agy：

- 設定 `GODEBUG=asyncpreemptoff=1`。Go 的 preemption 信號在 Box64 下無法正常運作，會破壞記憶體。agy 啟動的
  程式會繼承這個設定。
- 設定 `BOX64_DYNAREC_BIGBLOCK=0`。沒有這個的話，第一次啟動要花好幾分鐘。
- 關閉 agy 自己的更新（`AGY_CLI_DISABLE_AUTO_UPDATE=true`）。

## 更新後的檢查

更新時的測試不會登入，所以沒辦法真正測試工具。請開一個 session，請 agent：

1. 在它的 shell 中執行 `type grep`（Claude Code）或 `command -v rg`（Codex）。必須顯示一般的路徑，例如
   `/usr/bin/grep`。
2. 讀一個含有非英文文字的長檔案。它不能說這個檔案不是 UTF-8。
3. 編輯一個檔案。

如果有問題，執行 `<tool> --box64-rollback`。

## 移除

```sh
curl -fsSL https://raw.githubusercontent.com/kito-cheng/riscv-agents/main/uninstall.sh | bash
```

如果安裝時用了 `--prefix`，加上 `-s -- --prefix DIR`。這會保留 `~/.claude`、`~/.claude.json`、`~/.codex` 和
`~/.gemini`，裡面有你的登入資訊和設定。

## 設定

在環境變數中設定這些。要改變 proxy 的選擇，用 `--noproxy` 或 `--keep-proxy` 執行安裝程式。

| 名稱                            | 用途                                                                  |
|---------------------------------|-----------------------------------------------------------------------|
| `BOX64_DYNAREC_FASTROUND`       | 預設 `0`。`2` 也可以。不要用 `1`：JavaScript 的數字轉換會得到錯誤結果 |
| `BOX64_DYNAREC_STRONGMEM`       | Codex 預設 `2`。設成 `0` 的話，Codex 可能隨機 crash                   |
| `CLAUDE_BOX64_CHANNEL`          | `claude update` 的預設版本：`latest` 或 `stable`                      |
| `<TOOL>_BOX64_DYNACACHE_FOLDER` | 快取資料夾。`<TOOL>` 是 `CLAUDE`、`CODEX` 或 `AGY`                    |
| `<TOOL>_BOX64_BIN`              | 執行這個檔案，而不是已安裝的版本                                      |
| `BOX64_RELEASE_URL`             | `install.sh` 取得預先建置 Box64 的位置                                |
| `BOX64_REPO`, `BOX64_BRANCH`    | `--build-box64` 使用的 Box64 原始碼                                   |
| `JOBS`                          | `--build-box64` 的平行建置數                                          |

## 檔案放在哪裡

| 路徑                            | 內容                                                                |
|---------------------------------|---------------------------------------------------------------------|
| `DIR/bin/<tool>`                | 啟動器 `claude`、`codex` 和 `agy`。`DIR` 預設是 `~/.local`          |
| `DIR/share/claude-box64/`       | Box64、Claude Code 和 `config`。保留兩個 Claude Code 版本           |
| `DIR/share/codex-box64/`        | Codex。保留兩個版本                                                 |
| `DIR/share/agy-box64/`          | agy。保留兩個版本                                                   |
| `~/.cache/box64/<size>-<time>/` | 存下的轉譯結果，每個 Box64 建置一個資料夾。舊資料夾會留著，可以刪除 |
| `~/.cache/riscv-agents/`        | `--build-box64` 的 Box64 原始碼和建置目錄，約 1.1 GB。可以刪除      |

## 問題排除

| 問題                                                  | 解法                                                       |
|-------------------------------------------------------|------------------------------------------------------------|
| `MISSING  Packages: ...`                              | 照安裝程式的提示用 apt 或 apk 安裝                         |
| `... does not run on this machine`                    | 你的 glibc 對預先建置的 Box64 來說太舊。用 `--build-box64` |
| `Box64 needs a Linux distribution with glibc or musl` | 請改用以 glibc（如 Debian）或 musl（如 Alpine）為基礎      |
|                                                       | 的發行版                                                   |
| `grep`、`find` 或 `rg` 出現 `Exec format error`       | 用這個啟動器啟動工具，不要直接執行 x86 檔案。也可能是      |
|                                                       | 新版本改了運作方式；請 rollback                            |
| 檔案「不是 UTF-8」，或 `~/.claude.json`「損壞」       | 你的 Box64 太舊。重新執行安裝程式                          |
| 更新後 crash                                          | `<tool> --box64-rollback`                                  |
| 工具 crash                                            | Box64 的訊息和 crash dump 寫在                             |
|                                                       | `~/.local/share/<tool>-box64/logs/box64-<pid>.log`         |
| `Not logged in`                                       | 執行工具並登入                                             |
| `this only runs on riscv64`                           | 你在 x86 上。請看「共用的家目錄」                          |

## 限制

- 測試過的環境：SpacemiT K3（X100 核心，Bianbu 4.0，VLEN 256 和 1024）搭配 `rva23` 版本，以及 SpacemiT K1（X60
  核心，Debian 13）搭配 `rv64gc` 版本。K1 遇到未對齊的 vector 存取會 trap，所以 Box64 在那裡不使用 vector
  擴充，速度會比較慢。Alpine 等 musl 發行版使用 `musl` 版本（rv64gc），在 StarFive VisionFive 2（U74 核心，
  Alpine 3.25）上測試過。
- 背景 session（`claude --bg`）沒有測試過。
- Codex 執行指令時不使用它的 sandbox（見上文）。
- 不支援 Codex 的語音輸入：它需要 x86 的 GStreamer 函式庫。
- Claude Code 的 `--allowedTools=Grep,Glob` 改動依賴內部行為，新版本可能會改變。
- Box64 的 patch 是個人使用。不會送到上游 Box64。上游不接受 AI 寫的 pull request，而這些 patch 是用 AI 寫的。
- 這些工具不屬於這個 repo。安裝程式會從 Anthropic、npm（OpenAI）和 Google 下載它們。
