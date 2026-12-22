# Nuki Sesami Workspace

Unified multi-repository development, testing, preview, and release workspace for the two coupled **Nuki Sesami** projects:

- **[nuki-sesami](https://github.com/michelm/nuki-sesami)** — Python (`>= 3.11`) electric door controller, Bluetooth RFCOMM bridge, and optional `aiohttp` Web UI for Raspberry Pi.
- **[nuki-sesami-app](https://github.com/michelm/nuki-sesami-app)** — Kotlin / Jetpack Compose Android client (`minSdk = 29`, `targetSdk = 34`, `compileSdk = 35`).

## Purpose

Both repositories share an implicit MQTT topic/enum contract and a Bluetooth JSON-RPC 2.0 protocol, and are developed across heterogeneous Linux machines (a resource-constrained laptop and a full Linux workstation). This workspace repository keeps the shared tooling, host profiles, cross-repo verification commands, and AI agent instructions in version control without merging the two independently released repositories into a monorepo or introducing Git submodule overhead.

What this workspace provides:

- **Idempotent machine bootstrapping** (`scripts/bootstrap-workstation.sh`) with dedicated `laptop` and `workstation` profiles.
- **Unified task runner** (`justfile`) for linting, unit tests, cross-repo protocol contract checks, live containerized MQTT/Web UI integration tests, Debian Bookworm/Trixie deployment tests, headless Android UI snapshots, and ADB device deployment.
- **Multi-root editor setup** (`nuki.code-workspace`) for reviewing code, Git diffs, Markdown docs, Web UI, and rendered Android UI PNG snapshots in VS Code.
- **Workspace rules** (`AGENTS.md`) for Antigravity CLI (`agy`) enforcing host-aware execution, protocol synchronization, and release hygiene.

## Requirements

### 1. Lightweight Laptop (`--profile laptop`)

For portable coding, code review, Python development, headless Android builds/tests, and containerized integration checks on low-RAM Linux systems (e.g., ChromeOS Crostini or a 6–8 GiB RAM Linux laptop without swap):

- Debian-based Linux (`x86_64`), **>= 6 GiB RAM**
- **Antigravity CLI (`agy`)** and **VS Code** (code review, Git diffs, Markdown & PNG preview)
- **OpenJDK 17**, **Android SDK `cmdline-tools`** (`platform-tools`, `platforms;android-35`, `build-tools;35.0.0`), and `adb` *(no Android Studio or local AVD emulator required)*
- **Python toolchain**: `uv`, `hatch >= 1.17`, Python 3.11–3.13
- **Container runtime**: Docker or Podman (rootless or rootful via `sudo`)
- **Task runner**: `just` (and optionally `gh` CLI)
- Gradle configured conservatively in `~/.gradle/gradle.properties` (`-Xmx1536m`, `org.gradle.daemon=false`, `org.gradle.workers.max=2`)

### 2. Workstation (`--profile workstation`)

For full interactive Android UI development, Compose `@Preview`, Layout Inspector, and hardware-accelerated Android Emulator testing:

- Debian-based Linux (`x86_64`), **>= 16 GiB RAM**, SSD, **KVM** virtualization support, and dedicated/accelerated GPU
- Everything in the `laptop` profile, plus:
  - **Android Studio** (interactive Compose `@Preview`, Layout Inspector, Logcat, APK Analyzer)
  - **Android Emulator + KVM system images** (API 29 `minSdk` and API 34 `targetSdk`) for Gradle Managed Devices (`just test-android-gmd`)
  - Optional `scrcpy` for mirroring a connected Android smartphone
- Gradle configured for throughput in `~/.gradle/gradle.properties` (`-Xmx4096m`, `org.gradle.parallel=true`, `org.gradle.caching=true`)

### 3. Android Smartphone *(Physical Test Target)*

- Android **10** (API 29) or higher (**Android 12+** recommended to exercise runtime `BLUETOOTH_CONNECT` / `BLUETOOTH_SCAN` permissions)
- **Developer Options** enabled with **USB debugging** or **Wireless debugging** (ADB)
- Paired via Bluetooth with the target Raspberry Pi and/or connected to the local Wi-Fi network for MQTT testing

### 4. Target Raspberry Pi *(Hardware Canary & Production)*

- Raspberry Pi 3 Model B or newer running Raspberry Pi OS **Bookworm** or **Trixie** (`Python >= 3.11`), Mosquitto, Waveshare RPi Relay Board, and a Nuki 3.0 Pro smart lock.

## Setup & Usage

### 1. Clone the Workspace and Sibling Repositories

```bash
git clone git@github.com:michelm/nuki-sesami-workspace.git ~/dev/nuki
cd ~/dev/nuki
just init
```

*(If `just` is not installed yet, run the bootstrap script first and then `just init`.)*

### 2. Bootstrap the Machine Toolchain

Choose the profile matching the current machine:

```bash
# On a lightweight laptop (low-RAM Gradle + Android cmdline-tools only):
./scripts/bootstrap-workstation.sh --profile laptop

# On a full Linux workstation (high-RAM Gradle + KVM + emulator images):
./scripts/bootstrap-workstation.sh --profile workstation
```

Ensure your shell profile exports:

```bash
export ANDROID_HOME="$HOME/android/sdk"
export PATH="$HOME/.local/bin:$ANDROID_HOME/platform-tools:$PATH"
```

### 3. Open in VS Code / Android Studio

- **VS Code (laptop or workstation)**: open `nuki.code-workspace` (`code ~/dev/nuki/nuki.code-workspace`) to inspect both repositories, Git diffs, Markdown previews, and headless Android UI snapshots side by side.
- **Android Studio (workstation)**: open `~/dev/nuki/nuki-sesami-app` for interactive Compose `@Preview`, Layout Inspector, and emulator debugging.

### 4. Common Commands (`just`)

Run `just` from `~/dev/nuki` to list all tasks:

| Command | Description |
| --- | --- |
| `just init` | Clone `nuki-sesami` and `nuki-sesami-app` if not present |
| `just pull-all` | Fast-forward pull workspace and both sibling repos |
| `just status` | Show `git status -sb` across workspace and both repos |
| `just check` | Run all static checks, linting, type checks, unit tests, and snapshot checks in both repos |
| `just check-sesami` | Run Ruff, Mypy, Pytest, and wheel verification (`nuki-sesami/build.sh`) |
| `just check-app` | Run `ktlintCheck`, `lintDebug`, `testDebugUnitTest`, and `verifyRoborazziDebug` |
| `just test-contracts` | Verify `protocol_contract.json` parity and run contract tests in both repos |
| `just sync-contracts` | Copy canonical `protocol_contract.json` from `nuki-sesami` into `nuki-sesami-app` |
| `just preview-web` | Launch containerized Mosquitto + Nuki simulator + mock-GPIO controller + Web UI at `http://127.0.0.1:18080` (`admin` / `web-test-pass`) |
| `just preview-android` | Regenerate headless Roborazzi PNG previews under `nuki-sesami-app/app/src/test/snapshots/images/` for inspection in VS Code |
| `just deploy-device` | Build debug APK and install/launch on a connected Android smartphone via ADB |
| `just test-device` | Run instrumented Compose UI tests on a connected Android smartphone via ADB |
| `just test-android-gmd` | Run KVM/GPU Gradle Managed Device tests (API 29 & API 34 — workstation profile) |
| `just test-integration` | Run end-to-end containerized Mosquitto + Web UI + Android Paho MQTTv5 integration tests |
| `just test-deploy` | Install and verify the built `nuki-sesami` wheel inside Debian Bookworm and Trixie containers |

## Local Release Signing & Hardware Canary Notes

- **Android release signing** *(never committed)*: Place your release keystore at `~/.config/nuki-sesami-app/release.keystore` and create `~/.config/nuki-sesami-app/signing.properties` (`chmod 600`) with `storeFile`, `storePassword`, `keyAlias`, and `keyPassword`. CI release builds read the same credentials from GitHub Actions `release` Environment Secrets (`KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD`).
- **Raspberry Pi pre-release canary**: Install RC wheels into an isolated staging virtual environment (`$HOME/nuki-sesami-rc`), activate it, preview with `nuki-sesami-admin setup --dryrun --verbose`, and keep `$HOME/nuki-sesami` intact for instant rollback.

## Workspace Layout

```text
~/dev/nuki/                     # git@github.com:michelm/nuki-sesami-workspace.git
├── AGENTS.md                   # Antigravity CLI workspace rules
├── README.md                   # This guide
├── justfile                    # Cross-repo task runner
├── nuki.code-workspace         # Multi-root VS Code workspace
├── scripts/
│   └── bootstrap-workstation.sh
├── nuki-sesami/                # gitignored — cloned via `just init`
└── nuki-sesami-app/            # gitignored — cloned via `just init`
```

## License

MIT
