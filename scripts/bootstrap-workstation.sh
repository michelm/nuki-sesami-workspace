#!/usr/bin/env bash
set -euo pipefail

# Idempotent workstation bootstrapper for two host profiles:
#   --profile laptop       Lightweight laptop (low-RAM Linux / Crostini, Android cmdline-tools only)
#   --profile workstation  Full Linux workstation (16+ GiB RAM, KVM + GPU, Android Studio & AVDs)

PROFILE=""
SKIP_APT=0
SKIP_ANDROID_SDK=0

usage() {
    cat <<'EOF'
Usage: ./scripts/bootstrap-workstation.sh --profile <laptop|workstation> [--skip-apt] [--skip-android-sdk]

Options:
  --profile laptop       Configure low-RAM Gradle settings and Android cmdline-tools only.
  --profile workstation  Configure high-RAM Gradle settings, KVM groups, and Android SDK for Android Studio/AVDs.
  --skip-apt             Skip sudo apt-get package installation.
  --skip-android-sdk     Skip downloading/updating Android SDK command-line tools.
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --profile)
            PROFILE="${2:-}"
            shift 2
            ;;
        --skip-apt)
            SKIP_APT=1
            shift
            ;;
        --skip-android-sdk)
            SKIP_ANDROID_SDK=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Unknown argument: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

if [[ "$PROFILE" != "laptop" && "$PROFILE" != "workstation" ]]; then
    echo "Error: --profile must be 'laptop' or 'workstation'." >&2
    usage >&2
    exit 1
fi

WORKSPACE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
ANDROID_HOME="${ANDROID_HOME:-$HOME/android/sdk}"
CMDLINE_TOOLS_URL="https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip"

echo "==> Bootstrapping Nuki Sesami workspace toolchain (profile: $PROFILE)"

pick_apt_pkg() {
    local pkg candidate
    for pkg in "$@"; do
        candidate="$(LC_ALL=C apt-cache policy "$pkg" 2>/dev/null | awk '/Candidate:/ { print $2; exit }' || true)"
        if [[ -n "$candidate" && "$candidate" != "(none)" ]]; then
            echo "$pkg"
            return 0
        fi
    done
    return 1
}

# 1. System packages (OpenJDK 17/21, ADB, podman, mosquitto-clients, optional gh/scrcpy)
if [[ "$SKIP_APT" -eq 0 ]]; then
    echo "==> Installing system packages via apt..."
    sudo apt-get update

    JDK_PKG="$(pick_apt_pkg openjdk-17-jdk-headless openjdk-21-jdk-headless default-jdk-headless)" || {
        echo "Error: No supported OpenJDK headless package found in apt repositories." >&2
        exit 1
    }

    APT_PKGS=(
        curl
        unzip
        git
        "$JDK_PKG"
        adb
        podman
        podman-compose
        mosquitto-clients
    )
    if [[ "$PROFILE" == "workstation" ]]; then
        KVM_PKG="$(pick_apt_pkg qemu-kvm qemu-system-x86 || echo qemu-kvm)"
        APT_PKGS+=("$KVM_PKG" libvirt-daemon-system bridge-utils cpu-checker)
    fi
    sudo apt-get install -y "${APT_PKGS[@]}"

    for opt_pkg in gh scrcpy; do
        if ! command -v "$opt_pkg" >/dev/null 2>&1; then
            sudo apt-get install -y "$opt_pkg" || echo "Note: optional package '$opt_pkg' not available in current apt repos; skipping."
        fi
    done

    if [[ "$PROFILE" == "workstation" ]]; then
        if getent group kvm >/dev/null 2>&1; then
            sudo usermod -aG kvm "$USER" || true
        fi
    fi
fi

# 2. uv + Hatch + managed Python 3.11 / 3.12 / 3.13
export PATH="$HOME/.local/bin:$PATH"
if ! command -v uv >/dev/null 2>&1; then
    echo "==> Installing uv..."
    curl -LsSf https://astral.sh/uv/install.sh | sh
fi

echo "==> Installing hatch>=1.17 via uv tool..."
uv tool install --upgrade "hatch>=1.17"

echo "==> Ensuring Python 3.11, 3.12, and 3.13 are available via uv..."
uv python install 3.11 3.12 3.13

# 3. just command runner
if ! command -v just >/dev/null 2>&1; then
    echo "==> Installing just to ~/.local/bin..."
    mkdir -p "$HOME/.local/bin"
    curl --proto '=https' --tlsv1.2 -sSf https://just.systems/install.sh | bash -s -- --to "$HOME/.local/bin"
fi

# 4. Android SDK command-line tools (compileSdk 35 + build-tools 35.0.0 + platform-tools)
if [[ "$SKIP_ANDROID_SDK" -eq 0 ]]; then
    SDKMANAGER="$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager"
    if [[ ! -x "$SDKMANAGER" ]]; then
        echo "==> Installing Android SDK cmdline-tools into $ANDROID_HOME..."
        mkdir -p "$ANDROID_HOME/cmdline-tools"
        TMP_ZIP="$(mktemp /tmp/android-cmdline-tools.XXXXXX.zip)"
        TMP_DIR="$(mktemp -d /tmp/android-cmdline-tools.XXXXXX)"
        curl -fL "$CMDLINE_TOOLS_URL" -o "$TMP_ZIP"
        unzip -q "$TMP_ZIP" -d "$TMP_DIR"
        rm -rf "$ANDROID_HOME/cmdline-tools/latest"
        mv "$TMP_DIR/cmdline-tools" "$ANDROID_HOME/cmdline-tools/latest"
        rm -rf "$TMP_ZIP" "$TMP_DIR"
    fi

    echo "==> Accepting Android SDK licenses and installing API 35 packages..."
    yes | "$SDKMANAGER" --sdk_root="$ANDROID_HOME" --licenses >/dev/null || true
    SDK_PKGS=(
        "platform-tools"
        "platforms;android-35"
        "build-tools;35.0.0"
    )
    if [[ "$PROFILE" == "workstation" ]]; then
        SDK_PKGS+=(
            "emulator"
            "platforms;android-34"
            "platforms;android-31"
            "system-images;android-31;google_apis;x86_64"
            "system-images;android-34;google_apis;x86_64"
        )
    fi
    "$SDKMANAGER" --sdk_root="$ANDROID_HOME" "${SDK_PKGS[@]}"
fi

# 5. Per-machine ~/.gradle/gradle.properties
mkdir -p "$HOME/.gradle"
if [[ "$PROFILE" == "laptop" ]]; then
    cat > "$HOME/.gradle/gradle.properties" <<'EOF'
# Managed by nuki-sesami-workspace/scripts/bootstrap-workstation.sh (profile: laptop)
org.gradle.jvmargs=-Xmx1536m -Dfile.encoding=UTF-8
org.gradle.daemon=false
org.gradle.workers.max=2
org.gradle.caching=true
EOF
else
    cat > "$HOME/.gradle/gradle.properties" <<'EOF'
# Managed by nuki-sesami-workspace/scripts/bootstrap-workstation.sh (profile: workstation)
org.gradle.jvmargs=-Xmx4096m -Dfile.encoding=UTF-8
org.gradle.parallel=true
org.gradle.caching=true
EOF
fi
echo "==> Wrote $HOME/.gradle/gradle.properties for profile: $PROFILE"

# 6. Local Android SDK pointer for nuki-sesami-app (gitignored)
if [[ -d "$WORKSPACE_DIR/nuki-sesami-app" ]]; then
    cat > "$WORKSPACE_DIR/nuki-sesami-app/local.properties" <<EOF
# Auto-configured by scripts/bootstrap-workstation.sh
sdk.dir=$ANDROID_HOME
EOF
    echo "==> Updated $WORKSPACE_DIR/nuki-sesami-app/local.properties"
fi

cat <<EOF

==> Bootstrap complete for profile: $PROFILE

Next steps:
  1. Ensure your shell PATH includes:
       export PATH="\$HOME/.local/bin:\$HOME/android/sdk/platform-tools:\$PATH"
       export ANDROID_HOME="\$HOME/android/sdk"
  2. Clone sibling repos if not yet present:
       just init
  3. For signed local release APKs, place your release keystore at:
       ~/.config/nuki-sesami-app/release.keystore
     and create ~/.config/nuki-sesami-app/signing.properties (chmod 600):
       storeFile=$HOME/.config/nuki-sesami-app/release.keystore
       storePassword=<password>
       keyAlias=<alias>
       keyPassword=<password>
  4. Run 'just check' from $WORKSPACE_DIR to verify both projects.
EOF
