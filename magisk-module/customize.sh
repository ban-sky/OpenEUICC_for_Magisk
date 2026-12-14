#!/system/bin/sh
# OpenEUICC Magisk/KernelSU module install hook.
#
# The privileged APK ships once, as a system app in /system_ext/priv-app.
#
# We deliberately do NOT run `pm install` here and we do NOT uninstall anything
# here. Installing the APK into /data/app creates an unprivileged copy that
# shadows the system app (the original Android 16 crash), and uninstalling at
# install time can leave the user with no app at all if the module turns out not
# to be mounted after the reboot. service.sh makes that decision at boot, when
# the real mount state is known; it also installs the bundled
# meta-hybrid_mount metamodule if /system_ext was not mounted.

SKIPUNZIP=0

ui_print "- Installing OpenEUICC as a privileged system app"

for f in \
  "$MODPATH/system/system_ext/priv-app/OpenEUICC/OpenEUICC.apk" \
  "$MODPATH/system/system_ext/etc/permissions/privapp_whitelist_im.angry.openeuicc.xml" \
  "$MODPATH/system/system_ext/etc/default-permissions/openeuicc.xml" \
  "$MODPATH/meta-hybrid_mount.zip"; do
  if [ -f "$f" ]; then
    set_perm "$f" 0 0 0644
  fi
done

if [ -f "$MODPATH/service.sh" ]; then
  set_perm "$MODPATH/service.sh" 0 0 0755
fi
if [ -f "$MODPATH/uninstall.sh" ]; then
  set_perm "$MODPATH/uninstall.sh" 0 0 0755
fi

if [ -f "$MODPATH/system/system_ext/priv-app/OpenEUICC/OpenEUICC.apk" ]; then
  ui_print "- APK packaged for /system_ext/priv-app"
else
  ui_print "! OpenEUICC.apk missing from the module archive"
  ui_print "! The module will not provide the app; re-download the zip"
fi

ui_print "- Reboot to activate the system app."
ui_print "- After boot, /data/local/tmp/openeuicc-boot.log records whether"
ui_print "  /system_ext was mounted. If it was not, the bundled"
ui_print "  meta-hybrid_mount metamodule is installed automatically (KernelSU)"
ui_print "  and the app is installed as a normal app as a fallback."
