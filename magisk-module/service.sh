#!/system/bin/sh
# OpenEUICC Magisk/KernelSU module late-start service.
#
# After boot we know the real mount state of /system_ext:
#
#  * /system_ext/priv-app/OpenEUICC/OpenEUICC.apk visible
#      -> promote the system app: remove a stale /data/app copy that would
#         shadow it and run unprivileged, then grant runtime permissions.
#  * APK missing
#      -> /system_ext was not mounted. On KernelSU, install the bundled
#         meta-hybrid_mount metamodule (ksud module install) so the next boot
#         can mount the module; install the APK as a normal app in the
#         meantime so the app is never missing.
#
# Everything is written to /data/local/tmp/openeuicc-boot.log.

MODDIR=${0%/*}
LOG=/data/local/tmp/openeuicc-boot.log
SYSTEM_APK=/system_ext/priv-app/OpenEUICC/OpenEUICC.apk
MODULE_APK="$MODDIR/system/system_ext/priv-app/OpenEUICC/OpenEUICC.apk"
HYBRID_ZIP="$MODDIR/meta-hybrid_mount.zip"

i=0
while [ "$(getprop sys.boot_completed)" != "1" ] && [ "$i" -lt 120 ]; do
  sleep 5
  i=$((i + 1))
done
sleep 5

current_path() {
  path="$(pm path im.angry.openeuicc 2>/dev/null | head -n 1 || true)"
  echo "${path#package:}"
}

metamodule_id() {
  if [ -f /data/adb/metamodule/module.prop ]; then
    sed -n 's/^id=//p' /data/adb/metamodule/module.prop 2>/dev/null | head -n 1
  elif [ -L /data/adb/metamodule ]; then
    target="$(readlink /data/adb/metamodule 2>/dev/null || true)"
    if [ -n "$target" ] && [ -f "$target/module.prop" ]; then
      sed -n 's/^id=//p' "$target/module.prop" 2>/dev/null | head -n 1
    fi
  fi
}

APK_PATH="$(current_path)"
META_ID="$(metamodule_id)"

{
  echo "== openeuicc $(date) =="
  echo "module dir: $MODDIR"
  echo "system_ext apk: $([ -f "$SYSTEM_APK" ] && echo present || echo missing)"
  echo "module apk: $([ -f "$MODULE_APK" ] && echo present || echo missing)"
  echo "sys.boot_completed: $(getprop sys.boot_completed)"
  echo "active metamodule: ${META_ID:-none}"
  echo "pm path: ${APK_PATH:-none}"
} > "$LOG" 2>&1

if [ -f "$SYSTEM_APK" ]; then
  echo "system_ext mount: ok" >> "$LOG"
  # Promote the system app: drop a stale /data/app copy that shadows it.
  attempt=0
  while [ "$attempt" -lt 3 ]; do
    case "$APK_PATH" in
      /data/app/*) ;;
      *) break ;;
    esac
    attempt=$((attempt + 1))
    echo "removing unprivileged copy (attempt $attempt): $APK_PATH" >> "$LOG"
    pm uninstall im.angry.openeuicc >> "$LOG" 2>&1
    pm install-existing --user 0 im.angry.openeuicc >> "$LOG" 2>&1
    APK_PATH="$(current_path)"
    echo "pm path after heal: ${APK_PATH:-none}" >> "$LOG"
    case "$APK_PATH" in
      /data/app/*) sleep 10 ;;
      *) break ;;
    esac
  done
else
  echo "system_ext mount: FAILED (module not mounted)" >> "$LOG"
  echo "system_ext dir: $([ -d /system_ext ] && echo present || echo missing)" >> "$LOG"

  if [ -z "$META_ID" ]; then
    if [ -f "$HYBRID_ZIP" ]; then
      KSUD_BIN=""
      if [ -x /data/adb/ksud ]; then
        KSUD_BIN=/data/adb/ksud
      elif [ -x /data/adb/ksu/bin/ksud ]; then
        KSUD_BIN=/data/adb/ksu/bin/ksud
      else
        KSUD_BIN="$(command -v ksud 2>/dev/null || true)"
      fi
      if [ -n "$KSUD_BIN" ]; then
        echo "installing meta-hybrid_mount from $HYBRID_ZIP" >> "$LOG"
        "$KSUD_BIN" module install "$HYBRID_ZIP" >> "$LOG" 2>&1
        rc=$?
        echo "meta-hybrid_mount install exit code: $rc" >> "$LOG"
        if [ "$rc" -eq 0 ]; then
          echo "REBOOT REQUIRED: meta-hybrid_mount installed; reboot to mount /system_ext" >> "$LOG"
        fi
      else
        echo "ksud not found; cannot install meta-hybrid_mount automatically" >> "$LOG"
      fi
    else
      echo "bundled meta-hybrid_mount zip missing: $HYBRID_ZIP" >> "$LOG"
    fi
  elif [ "$META_ID" = "hybrid_mount" ]; then
    echo "meta-hybrid_mount is already installed but /system_ext is still not mounted; check /data/adb/hybrid-mount/config.toml and /data/local/tmp/openeuicc-boot.log" >> "$LOG"
  else
    echo "another metamodule is active: $META_ID (not replacing automatically)" >> "$LOG"
  fi

  if [ -z "$APK_PATH" ] && [ -f "$MODULE_APK" ]; then
    # Never leave the user without an app while the mount is being fixed.
    echo "module not mounted; installing fallback normal app" >> "$LOG"
    tmp_apk=/data/local/tmp/OpenEUICC-fallback.apk
    cp -f "$MODULE_APK" "$tmp_apk" >> "$LOG" 2>&1
    chmod 0644 "$tmp_apk" >> "$LOG" 2>&1
    pm install -r "$tmp_apk" >> "$LOG" 2>&1
    rm -f "$tmp_apk"
    echo "pm path after fallback: $(current_path)" >> "$LOG"
  fi
fi

# Make sure a stale "disabled" state does not hide the app, and grant runtime permissions.
pm enable im.angry.openeuicc >> "$LOG" 2>&1
pm grant im.angry.openeuicc android.permission.READ_PHONE_STATE >> "$LOG" 2>&1
pm grant im.angry.openeuicc android.permission.POST_NOTIFICATIONS >> "$LOG" 2>&1

exit 0
