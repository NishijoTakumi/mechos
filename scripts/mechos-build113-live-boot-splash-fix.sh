#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="/workspace/archlive/airootfs"
ARCHIVE="$ROOT/usr/share/mechos/install-payload/mechos-rootfs.tar.zst"
REFERENCE="/workspace/branding/mechos-splash-reference.png"
SDDM="$ROOT/etc/sddm.conf.d/99-mechos-live.conf"
SYSTEMD="$ROOT/etc/systemd/system"
PACKAGES="/workspace/archlive/packages.x86_64"

log(){ printf '[MechOS Build 113 Live Boot] %s\n' "$*"; }
fail(){ printf '[MechOS Build 113 Live Boot] ERROR: %s\n' "$*" >&2; exit 1; }
trap 'rc=$?; printf "[MechOS Build 113 Live Boot] ERROR line %s: %s (exit %s)\n" "$LINENO" "$BASH_COMMAND" "$rc" >&2' ERR

[ -d "$ROOT" ] || fail "ArchISO rootfs missing"
[ -s "$REFERENCE" ] || fail "approved MechOS splash artwork missing"
[ -s "$ARCHIVE" ] || fail "installed payload missing"
[ -f "$SDDM" ] || fail "final Live SDDM configuration missing"
[ -f "$PACKAGES" ] || fail "ArchISO package manifest missing"

# ---------------------------------------------------------------------------
# Build 112 regression: the Live image could remain on a black screen forever.
# The final Live authority had changed SDDM's session from plasma.desktop to the
# bare word 'plasma'. This stage runs BEFORE mkarchiso installs package-owned
# files into airootfs, so checking /usr/share/wayland-sessions/plasma.desktop
# here is invalid and caused Build 115 to fail even though Plasma was selected.
# Validate the package contract instead; mkarchiso will install plasma-meta and
# its plasma-workspace dependency, which owns the Plasma session entry.
# ---------------------------------------------------------------------------
grep -qx 'plasma-meta' "$PACKAGES" || fail "plasma-meta is missing from the Live package manifest"
grep -qx 'sddm' "$PACKAGES" || fail "sddm is missing from the Live package manifest"
pacman -Si plasma-workspace >/dev/null 2>&1 || fail "plasma-workspace is unavailable from the synchronized Arch repositories"
sed -i -E 's/^Session=.*/Session=plasma.desktop/' "$SDDM"
grep -Fq 'Session=plasma.desktop' "$SDDM" || fail "Live SDDM session was not repaired"

# Release Plymouth before SDDM takes the graphical VT. This is intentionally a
# Live-only service: even if the normal plymouth-quit unit misses its handoff in
# a VM, the boot splash cannot permanently cover the desktop/installer.
mkdir -p "$SYSTEMD/sddm.service.d"
cat > "$SYSTEMD/mechos-live-plymouth-release.service" <<'EOF'
[Unit]
Description=Release MechOS Live boot splash before the desktop
After=systemd-user-sessions.service
Before=sddm.service display-manager.service

[Service]
Type=oneshot
ExecStart=/bin/sh -c '/usr/bin/plymouth --ping >/dev/null 2>&1 && /usr/bin/plymouth quit || true'
RemainAfterExit=yes
EOF

cat > "$SYSTEMD/sddm.service.d/10-mechos-live-prepare.conf" <<'EOF'
[Unit]
Wants=mechos-live-session-prepare.service mechos-live-plymouth-release.service
After=mechos-live-session-prepare.service mechos-live-plymouth-release.service
EOF

# ---------------------------------------------------------------------------
# Distinct Live and installed Plymouth identities.
# Both use the approved MechOS artwork, but Live says it is loading the Live
# environment while an installed system simply says it is starting MechOS.
# The artwork must be on a positive Z layer; the old -100 layer could be hidden
# behind Plymouth's background and render as a completely black screen.
# ---------------------------------------------------------------------------
write_script(){
  local path="$1"
  local title="$2"
  local subtitle="$3"
  cat > "$path" <<EOF
# MECHOS_BUILD113_VISIBLE_SPLASH_V1
# MECHOS_REFERENCE_SPLASH_V2
#
# The approved artwork is re-fitted whenever Plymouth's window size changes.
# AMDGPU takes over from SimpleDRM several seconds into boot; without this
# refresh pass the splash can remain sized and positioned for the early
# framebuffer and appear blank or off-screen after the handoff.
Window.SetBackgroundTopColor(0.004, 0.008, 0.020);
Window.SetBackgroundBottomColor(0.004, 0.008, 0.020);

reference.original = Image("mechos-splash-reference.png");
reference.sprite = Sprite();
reference.sprite.SetZ(10);

screen.w = -1;
screen.h = -1;

status.image = Image.Text("", 0.92, 0.94, 1.00);
status.sprite = Sprite(status.image);
status.sprite.SetZ(30);

mode.image = Image.Text("", 0.62, 0.72, 0.98);
mode.sprite = Sprite(mode.image);
mode.sprite.SetZ(30);

message.image = Image.Text("", 0.84, 0.90, 1.00);
message.sprite = Sprite(message.image);
message.sprite.SetZ(40);

title_text = "$title";
subtitle_text = "$subtitle";

run_mode = Plymouth.GetMode();
if (run_mode == "shutdown") {
    title_text = "SHUTTING DOWN MECHOS...";
    subtitle_text = "PLEASE WAIT";
}
if (run_mode == "reboot") {
    title_text = "RESTARTING MECHOS...";
    subtitle_text = "PLEASE WAIT";
}

fun layout_status() {
    status.image = Image.Text(title_text, 0.92, 0.94, 1.00);
    status.sprite.SetImage(status.image);
    status.sprite.SetX((Window.GetWidth() - status.image.GetWidth()) / 2);
    status.sprite.SetY(Window.GetHeight() - status.image.GetHeight() - 70);
    mode.image = Image.Text(subtitle_text, 0.62, 0.72, 0.98);
    mode.sprite.SetImage(mode.image);
    mode.sprite.SetX((Window.GetWidth() - mode.image.GetWidth()) / 2);
    mode.sprite.SetY(Window.GetHeight() - mode.image.GetHeight() - 38);
}

fun fit_reference() {
    w = Window.GetWidth();
    h = Window.GetHeight();
    if (w < 1) { return; }
    if (h < 1) { return; }
    if (w == screen.w) {
        if (h == screen.h) { return; }
    }
    screen.w = w;
    screen.h = h;
    image.w = reference.original.GetWidth();
    image.h = reference.original.GetHeight();
    scale.x = w / image.w;
    scale.y = h / image.h;
    scale = scale.x;
    if (scale.y < scale.x) { scale = scale.y; }
    reference.image = reference.original.Scale(image.w * scale, image.h * scale);
    reference.sprite.SetImage(reference.image);
    reference.sprite.SetX((w - reference.image.GetWidth()) / 2);
    reference.sprite.SetY((h - reference.image.GetHeight()) / 2);
    layout_status();
}

fun message_callback(text) {
    message.image = Image.Text(text, 0.84, 0.90, 1.00);
    message.sprite.SetImage(message.image);
    message.sprite.SetX((Window.GetWidth() - message.image.GetWidth()) / 2);
    message.sprite.SetY(28);
}

layout_status();
fit_reference();
Plymouth.SetRefreshFunction(fit_reference);
Plymouth.SetMessageFunction(message_callback);
EOF
}

write_shutdown_branding_hold(){
  local tree="$1"
  local unit
  for unit in plymouth-poweroff plymouth-reboot plymouth-halt; do
    install -d -m 0755 "$tree/etc/systemd/system/$unit.service.d"
    cat > "$tree/etc/systemd/system/$unit.service.d/10-mechos-branding-hold.conf" <<'EOF'
[Service]
ExecStartPost=/usr/bin/sleep 2
EOF
    chmod 0644 "$tree/etc/systemd/system/$unit.service.d/10-mechos-branding-hold.conf"
  done
}

ensure_simpledrm_cmdline(){
  local tree="$1"
  local file entry
  for file in "$tree/etc/default/grub" "$tree/etc/kernel/cmdline"; do
    [ -f "$file" ] || continue
    grep -Fq 'plymouth.use-simpledrm' "$file" && continue
    case "$file" in
      */default/grub)
        sed -i -E 's|^(GRUB_CMDLINE_LINUX_DEFAULT=".*)"$|\1 plymouth.use-simpledrm"|' "$file"
        ;;
      *)
        sed -i '1 s/$/ plymouth.use-simpledrm/' "$file"
        ;;
    esac
  done
  if [ -d "$tree/boot/loader/entries" ]; then
    for entry in "$tree"/boot/loader/entries/*.conf; do
      [ -f "$entry" ] || continue
      grep -Fq 'plymouth.use-simpledrm' "$entry" && continue
      if grep -q '^options ' "$entry"; then
        sed -i '/^options / s/$/ plymouth.use-simpledrm/' "$entry"
      fi
    done
  fi
}

# Live ISO theme: separate name/config so it can never inherit installed-system
# wording or accidentally be replaced by an installed-target theme pass.
LIVE_THEME="$ROOT/usr/share/plymouth/themes/mechos-live"
mkdir -p "$LIVE_THEME" "$ROOT/etc/plymouth"
install -m 0644 "$REFERENCE" "$LIVE_THEME/mechos-splash-reference.png"
cat > "$LIVE_THEME/mechos-live.plymouth" <<'EOF'
[Plymouth Theme]
Name=MechOS Live
Description=MechOS Live Environment boot splash
ModuleName=script

[script]
ImageDir=/usr/share/plymouth/themes/mechos-live
ScriptFile=/usr/share/plymouth/themes/mechos-live/mechos-live.script
EOF
write_script "$LIVE_THEME/mechos-live.script" \
  "LOADING MECHOS LIVE ENVIRONMENT..." \
  "MECHOS LIVE  >  TRY IT  >  INSTALL IT"
cat > "$ROOT/etc/plymouth/plymouthd.conf" <<'EOF'
[Daemon]
Theme=mechos-live
ShowDelay=0
DeviceTimeout=8
EOF
ln -sfn mechos-live/mechos-live.plymouth \
  "$ROOT/usr/share/plymouth/themes/default.plymouth"

# Installed-system theme lives inside the install payload. It intentionally does
# not contain Live/installer wording.
STAGE="$(mktemp -d /tmp/mechos-build113-installed-splash.XXXXXX)"
trap 'rm -rf "$STAGE"' EXIT
tar --zstd -xpf "$ARCHIVE" -C "$STAGE"
INSTALLED_THEME="$STAGE/usr/share/plymouth/themes/mechos"
mkdir -p "$INSTALLED_THEME" "$STAGE/etc/plymouth"
install -m 0644 "$REFERENCE" "$INSTALLED_THEME/mechos-splash-reference.png"
write_script "$INSTALLED_THEME/mechos.script" \
  "STARTING MECHOS..." \
  "GAMING + CREATOR OS"
cat > "$INSTALLED_THEME/mechos.plymouth" <<'EOF'
[Plymouth Theme]
Name=MechOS
Description=MechOS installed-system boot splash
ModuleName=script

[script]
ImageDir=/usr/share/plymouth/themes/mechos
ScriptFile=/usr/share/plymouth/themes/mechos/mechos.script
EOF
cat > "$STAGE/etc/plymouth/plymouthd.conf" <<'EOF'
[Daemon]
Theme=mechos
ShowDelay=0
DeviceTimeout=8
EOF
ln -sfn mechos/mechos.plymouth "$STAGE/usr/share/plymouth/themes/default.plymouth"

# Keep the splash visible for a moment after the shutdown/reboot Plymouth
# instance starts, and make sure every bootloader path asks Plymouth to use the
# early SimpleDRM framebuffer instead of waiting for the full AMDGPU driver.
ensure_simpledrm_cmdline "$ROOT"
ensure_simpledrm_cmdline "$STAGE"
write_shutdown_branding_hold "$ROOT"
write_shutdown_branding_hold "$STAGE"

# Add a second, systemd-user launch path for the Live installer. The XDG file
# is recreated authoritatively here because earlier install-payload cleanup may
# remove its temporary Live copy before this final Live-only stage runs. A lock
# wrapper prevents duplicate installer windows when both launch mechanisms fire.
mkdir -p \
  "$ROOT/usr/lib/systemd/user" \
  "$ROOT/etc/systemd/user/graphical-session.target.wants" \
  "$ROOT/etc/xdg/autostart" \
  "$ROOT/usr/local/bin"
cat > "$ROOT/usr/local/bin/mechos-live-autostart" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
[ "${USER:-}" = "mechos" ] || exit 0
if ! { [ -e /run/archiso/bootmnt ] || grep -q 'archiso' /proc/cmdline 2>/dev/null; }; then
  exit 0
fi
mkdir -p "${XDG_RUNTIME_DIR:-/tmp}"
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/mechos-live-installer.lock"
flock -n 9 || exit 0
exec /usr/local/bin/mechos-live-welcome
EOF
chmod 0755 "$ROOT/usr/local/bin/mechos-live-autostart"

cat > "$ROOT/etc/xdg/autostart/mechos-live-welcome.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=MechOS Live Welcome
Comment=Launch the MechOS Live installer
Exec=/usr/local/bin/mechos-live-autostart
OnlyShowIn=KDE;
X-KDE-autostart-after=panel
X-KDE-StartupNotify=false
Terminal=false
EOF
chmod 0644 "$ROOT/etc/xdg/autostart/mechos-live-welcome.desktop"

cat > "$ROOT/usr/lib/systemd/user/mechos-live-installer.service" <<'EOF'
[Unit]
Description=Launch MechOS Live installer
ConditionUser=mechos
ConditionPathExists=/run/archiso/bootmnt
After=graphical-session.target
PartOf=graphical-session.target

[Service]
Type=simple
ExecStart=/usr/local/bin/mechos-live-autostart
Restart=on-failure
RestartSec=3

[Install]
WantedBy=graphical-session.target
EOF
ln -sfn /usr/lib/systemd/user/mechos-live-installer.service \
  "$ROOT/etc/systemd/user/graphical-session.target.wants/mechos-live-installer.service"

# Repack installed payload only after its normal-boot theme is finalized.
TMP="$ARCHIVE.build113-splash"
tar --zstd -cpf "$TMP" -C "$STAGE" .
mv -f "$TMP" "$ARCHIVE"
rm -rf "$STAGE"
trap - EXIT

# Exact regression guards for the Build 112 VM failure.
grep -Fq 'Theme=mechos-live' "$ROOT/etc/plymouth/plymouthd.conf" \
  || fail "Live theme is not mechos-live"
grep -Fq 'reference.sprite.SetZ(10)' "$LIVE_THEME/mechos-live.script" \
  || fail "Live artwork is not on a visible layer"
grep -Fq 'Plymouth.SetRefreshFunction(fit_reference)' "$LIVE_THEME/mechos-live.script" \
  || fail "Live artwork is not re-fitted after the display handoff"
grep -Fq 'LOADING MECHOS LIVE ENVIRONMENT' "$LIVE_THEME/mechos-live.script" \
  || fail "Live splash identity is missing"
[ -f "$ROOT/etc/systemd/system/plymouth-poweroff.service.d/10-mechos-branding-hold.conf" ] \
  || fail "Live shutdown branding hold is missing"
grep -Fq 'Session=plasma.desktop' "$SDDM" \
  || fail "Live SDDM does not target plasma.desktop"
grep -Fq 'mechos-live-plymouth-release.service' \
  "$SYSTEMD/sddm.service.d/10-mechos-live-prepare.conf" \
  || fail "SDDM does not force-release Plymouth"
[ -L "$ROOT/etc/systemd/user/graphical-session.target.wants/mechos-live-installer.service" ] \
  || fail "Live installer user-service fallback is not enabled"
[ -f "$ROOT/etc/xdg/autostart/mechos-live-welcome.desktop" ] \
  || fail "Live XDG installer autostart is missing"
grep -Fq 'Exec=/usr/local/bin/mechos-live-autostart' \
  "$ROOT/etc/xdg/autostart/mechos-live-welcome.desktop" \
  || fail "Live XDG autostart does not use the single-instance wrapper"

CHECK="$(mktemp -d /tmp/mechos-build113-check.XXXXXX)"
tar --zstd -xpf "$ARCHIVE" -C "$CHECK"
grep -Fq 'Theme=mechos' "$CHECK/etc/plymouth/plymouthd.conf" \
  || fail "installed theme is not mechos"
grep -Fq 'reference.sprite.SetZ(10)' \
  "$CHECK/usr/share/plymouth/themes/mechos/mechos.script" \
  || fail "installed artwork is not on a visible layer"
grep -Fq 'Plymouth.SetRefreshFunction(fit_reference)' \
  "$CHECK/usr/share/plymouth/themes/mechos/mechos.script" \
  || fail "installed artwork is not re-fitted after the display handoff"
grep -Fq 'SHUTTING DOWN MECHOS' \
  "$CHECK/usr/share/plymouth/themes/mechos/mechos.script" \
  || fail "installed shutdown branding is missing"
[ -f "$CHECK/etc/systemd/system/plymouth-poweroff.service.d/10-mechos-branding-hold.conf" ] \
  || fail "installed shutdown branding hold is missing"
grep -Fq 'STARTING MECHOS' "$CHECK/usr/share/plymouth/themes/mechos/mechos.script" \
  || fail "installed splash identity is missing"
if grep -Fq 'MECHOS LIVE' "$CHECK/usr/share/plymouth/themes/mechos/mechos.script"; then
  fail "installed splash still contains Live wording"
fi
rm -rf "$CHECK"

log 'Build 113 fix applied: Plasma package contract verified, visible Live/installed splashes, plasma.desktop autologin, forced Plymouth release, and redundant single-instance Live installer launch'
