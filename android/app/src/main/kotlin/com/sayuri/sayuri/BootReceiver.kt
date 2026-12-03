package com.sayuri.sayuri

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Restarts the backup scheduler after a device reboot.
 *
 * WorkManager persists its schedules across reboots, but the app's own desktop
 * timer scheduling and any custom schedule bookkeeping should be re-applied
 * once the device comes back up.
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED) {
            // Handled on the Flutter side via SettingsController; this receiver
            // exists primarily to satisfy the manifest declaration and give the
            // platform a hook if a native rescheduling path is added later.
        }
    }
}
