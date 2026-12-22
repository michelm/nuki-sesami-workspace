# Nuki Sesami Workspace Rules (Antigravity CLI)

This workspace coordinates two coupled repositories:

- `nuki-sesami/` — Python >= 3.11 door controller, Bluetooth RFCOMM bridge, optional `aiohttp` Web UI (Hatch + Pytest + Ruff + Mypy).
- `nuki-sesami-app/` — Kotlin / Jetpack Compose Android app (Gradle 8.9 + AGP 8.7.3 + JUnit + Robolectric + Roborazzi).

## 1. Host-Aware Execution (Lightweight Laptop vs Workstation)

All development, test, and release workflows run across two host profiles:

- **Lightweight Laptop (`laptop` profile — low-RAM Linux / Crostini, ~6–8 GiB RAM, 0 swap)**:
  - Never launch Android Studio or an Android Emulator (AVD) locally.
  - Keep Gradle lightweight (`~/.gradle/gradle.properties`: `-Xmx1536m`, `org.gradle.daemon=false`, `org.gradle.workers.max=2`).
  - For Android Compose GUI previews, run headless **Roborazzi** PNG snapshots (`just preview-android`) and inspect images in VS Code, or deploy directly to a connected **Android smartphone** via USB/Wireless ADB (`just deploy-device`).
- **Workstation (`workstation` profile — Linux desktop, 16+ GiB RAM, KVM, GPU)**:
  - Full **Android Studio** for interactive Compose `@Preview` and Layout Inspector.
  - KVM + GPU-accelerated **Gradle Managed Devices** (API 29 `minSdk` and API 34/35 `targetSdk`) for instrumented UI tests (`just test-android-gmd`), plus physical Android smartphone testing via ADB.

## 2. Standard Verification Gates

Always use the unified `justfile` targets before committing or opening a PR:

- `just check` — runs formatting, linting, type checking, and unit tests for both repos.
- `just test-contracts` — verifies MQTT topic patterns, enum integer codes, and Bluetooth JSON-RPC 2.0 frames match across `nuki-sesami` and `nuki-sesami-app`.
- `just test-integration` — spins up the containerized Mosquitto + mock-GPIO `nuki-sesami` + `nuki-sesami-web` + Nuki lock simulator stack and runs end-to-end Python & Android Paho MQTTv5 integration tests.
- `just test-deploy` — installs the built `nuki-sesami` wheel in Debian Bookworm & Trixie containers and verifies fresh install, config/secret permissions, Web UI auth, and isolated RC canary dry-runs.

## 3. Protocol Synchronization Rule

Any change to MQTT topics (`nuki/<DEVID>/*`, `sesami/<DEVID>/*`), enum integer values (`DoorState`, `DoorMode`, `DoorRequestState`, `NukiLockState`, `NukiDoorsensorState`, `NukiLockAction`, `NukiLockTrigger`), or Bluetooth JSON-RPC 2.0 payloads (`status`, `set`, `alive`) MUST:

1. Update the canonical contract fixture (`nuki-sesami/tests/contracts/protocol_contract.json`) and sync it to `nuki-sesami-app/app/src/test/resources/protocol_contract.json` (`just sync-contracts`).
2. Pass contract tests in both `nuki-sesami` and `nuki-sesami-app`.
3. Stay backward-compatible across minor/patch releases (major bump required for breaking changes).

## 4. Branching & Release Rules

- Always develop on short-lived branches (`feat/...`, `fix/...`); push WIP branches to GitHub when switching between machines.
- **Never commit** keystores (`*.jks`, `*.keystore`), `signing.properties`, `local.properties`, or built APKs (`app/debug/`, `app/release/`).
- **`nuki-sesami` canary**: Always test pre-releases on the target Raspberry Pi using an isolated staging venv (`$HOME/nuki-sesami-rc`) and `nuki-sesami-admin setup --dryrun` before switching live services.
- **`nuki-sesami-app` releases**: Always sign with the existing release keystore and ensure SemVer-derived `versionCode` strictly increases so sideload upgrades on Android smartphones preserve user preferences.
