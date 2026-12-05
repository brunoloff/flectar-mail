#!/usr/bin/env bash
# brunoloff fork-local: never include in upstream PRs.
#
# Build a release binary and install it for the current user with a desktop
# launcher (KDE, GNOME, anything that reads XDG .desktop files):
#   ~/.local/bin/flectar-mail
#   ~/.local/share/applications/com.flectar.mail.desktop
#   ~/.local/share/icons/hicolor/{512x512,scalable}/apps/com.flectar.mail.*
#
# Usage: scripts/brunoloff-install-local.sh [--no-build] [--uninstall]
#
# Upstream's release profile (codegen-units = 1 + thin LTO) peaks near 15 GB
# of RAM. For a personal build we trade a little runtime speed for a much
# lower peak, and run cargo in its own memory-capped systemd scope so an
# out-of-memory kill takes down only the build, not the desktop session.
# The app crate itself is built at FLECTAR_APP_OPT_LEVEL (default 1).
# The cap (FLECTAR_BUILD_MEMORY_MAX, default 12G) limits RAM only: past it the
# build spills into swap instead of being killed. The app crate alone needs
# more than 10 GB even at opt-level 1, so a machine with little free RAM needs
# swap for this build to finish.
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
bin_dir=${XDG_BIN_HOME:-$HOME/.local/bin}
data_dir=${XDG_DATA_HOME:-$HOME/.local/share}
app_id=com.flectar.mail

refresh_caches() {
    command -v update-desktop-database >/dev/null && update-desktop-database -q "$data_dir/applications" || true
    command -v gtk-update-icon-cache >/dev/null && gtk-update-icon-cache -q -t "$data_dir/icons/hicolor" 2>/dev/null || true
    for k in kbuildsycoca6 kbuildsycoca5; do
        command -v "$k" >/dev/null && { "$k" >/dev/null 2>&1 || true; break; }
    done
}

if [[ ${1:-} == --uninstall ]]; then
    rm -fv "$bin_dir/flectar-mail" \
        "$data_dir/applications/$app_id.desktop" \
        "$data_dir/metainfo/$app_id.metainfo.xml" \
        "$data_dir/icons/hicolor/512x512/apps/$app_id.png" \
        "$data_dir/icons/hicolor/scalable/apps/$app_id.svg"
    refresh_caches
    exit 0
fi

cd "$repo"

if [[ ${1:-} != --no-build ]]; then
    export CARGO_PROFILE_RELEASE_CODEGEN_UNITS=16
    export CARGO_PROFILE_RELEASE_LTO=false
    # The app crate holds the Slint-generated UI code; optimising it at
    # opt-level 3 alone exceeds 9 GB. Dependencies stay at opt-level 3.
    build=(cargo build --release --locked --bin flectar-mail
        --config "profile.release.package.flectar-mail.opt-level=${FLECTAR_APP_OPT_LEVEL:-1}")
    # A scope runs cargo directly, inheriting this environment.
    if command -v systemd-run >/dev/null && systemd-run --user --scope --quiet true 2>/dev/null; then
        systemd-run --user --scope --quiet --collect \
            -p MemoryMax="${FLECTAR_BUILD_MEMORY_MAX:-12G}" "${build[@]}"
    else
        "${build[@]}"
    fi
fi

install -Dm0755 target/release/flectar-mail "$bin_dir/flectar-mail"
install -Dm0644 resources/app-icon/flectar-mail-masked-512.png "$data_dir/icons/hicolor/512x512/apps/$app_id.png"
install -Dm0644 resources/app-icon/flectar-mail-masked.svg "$data_dir/icons/hicolor/scalable/apps/$app_id.svg"

stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
python3 scripts/stage-linux-metadata.py --arch "$(uname -m)" "$stage" >/dev/null
# Absolute Exec path: the Plasma session's PATH may not include ~/.local/bin.
sed -i "s|^Exec=flectar-mail|Exec=$bin_dir/flectar-mail|" "$stage/usr/share/applications/$app_id.desktop"
install -Dm0644 "$stage/usr/share/applications/$app_id.desktop" "$data_dir/applications/$app_id.desktop"
install -Dm0644 "$stage/usr/share/metainfo/$app_id.metainfo.xml" "$data_dir/metainfo/$app_id.metainfo.xml"

refresh_caches
echo "Installed $bin_dir/flectar-mail and the Flectar Mail launcher."
