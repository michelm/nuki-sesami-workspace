set shell := ["bash", "-euo", "pipefail", "-c"]

# List available workspace tasks
default:
    @just --list

# Clone nuki-sesami and nuki-sesami-app sibling repositories if missing
init:
    @if [ ! -d nuki-sesami/.git ]; then git clone git@github.com:michelm/nuki-sesami.git nuki-sesami; else echo "nuki-sesami already present"; fi
    @if [ ! -d nuki-sesami-app/.git ]; then git clone git@github.com:michelm/nuki-sesami-app.git nuki-sesami-app; else echo "nuki-sesami-app already present"; fi

# Fetch and fast-forward workspace and both sibling repositories
pull-all:
    @if [ -d .git ]; then echo "=== workspace ===" && git pull --ff-only; fi
    @echo "=== nuki-sesami ===" && git -C nuki-sesami pull --ff-only
    @echo "=== nuki-sesami-app ===" && git -C nuki-sesami-app pull --ff-only

# Show git status across workspace and both repositories
status:
    @if [ -d .git ]; then echo "=== workspace ===" && git status -sb; fi
    @echo "=== nuki-sesami ==="
    @git -C nuki-sesami status -sb
    @echo "=== nuki-sesami-app ==="
    @git -C nuki-sesami-app status -sb

# Run static checks and unit tests for both projects
check: check-sesami check-app

# Run formatting, lint, type-check, unit tests, and wheel verification for nuki-sesami
check-sesami:
    cd nuki-sesami && ./build.sh

# Run ktlint, Android Lint, JVM unit tests, and Roborazzi verification for nuki-sesami-app
check-app:
    cd nuki-sesami-app && ./gradlew ktlintCheck lintDebug testDebugUnitTest verifyRoborazziDebug

# Run cross-project protocol contract tests in both repositories (and verify contract parity)
test-contracts:
    diff -u nuki-sesami/tests/contracts/protocol_contract.json nuki-sesami-app/app/src/test/resources/protocol_contract.json
    cd nuki-sesami && hatch run test tests/test_protocol_contract.py
    cd nuki-sesami-app && ./gradlew testDebugUnitTest --tests "com.example.nuki_sesami_app.ProtocolContractTest"

# Sync canonical protocol_contract.json from nuki-sesami into nuki-sesami-app
sync-contracts:
    cp nuki-sesami/tests/contracts/protocol_contract.json nuki-sesami-app/app/src/test/resources/protocol_contract.json

# Regenerate Roborazzi PNG previews of Android Compose screens (reviewable in VS Code)
preview-android:
    cd nuki-sesami-app && ./gradlew recordRoborazziDebug
    @echo "PNG snapshots written under nuki-sesami-app/app/src/test/snapshots/images/"

# Start local Mosquitto + mock-GPIO nuki-sesami + nuki-sesami-web for browser UI preview
preview-web:
    cd nuki-sesami && ./tests/integration/run_preview.sh

# Build debug APK and install/launch on connected Android smartphone (USB or Wireless ADB)
deploy-device:
    cd nuki-sesami-app && ./gradlew installDebug
    adb shell am start -n com.example.nuki_sesami_app/.MainActivity

# Run instrumented Android UI tests on connected Android smartphone via ADB
test-device:
    cd nuki-sesami-app && ./gradlew connectedDebugAndroidTest

# Run Gradle Managed Device emulator tests (workstation with KVM + GPU)
test-android-gmd:
    cd nuki-sesami-app && ./gradlew pixel6Api31DebugAndroidTest pixel6Api34DebugAndroidTest

# Run live Mosquitto + mock-GPIO + Web UI + Android Paho MQTTv5 integration tests
test-integration:
    #!/usr/bin/env bash
    set -euo pipefail
    trap './nuki-sesami/tests/integration/run_integration.sh --down' EXIT
    (cd nuki-sesami && NUKI_KEEP_INTEGRATION_UP=1 ./tests/integration/run_integration.sh)
    (cd nuki-sesami-app && NUKI_INTEGRATION_MQTT=1 ./gradlew testDebugUnitTest --rerun --tests "com.example.nuki_sesami_app.MqttLiveIntegrationTest")

# Run Debian Bookworm & Trixie wheel deployment tests for nuki-sesami
test-deploy:
    cd nuki-sesami && ./tests/deploy/run_deploy_tests.sh

# Bootstrap toolchain for a lightweight laptop (low-RAM Linux / Crostini profile)
bootstrap-laptop:
    ./scripts/bootstrap-workstation.sh --profile laptop

# Bootstrap toolchain for a Linux workstation (16+ GiB RAM, KVM, Android Studio profile)
bootstrap-workstation:
    ./scripts/bootstrap-workstation.sh --profile workstation
