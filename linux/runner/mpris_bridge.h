#ifndef RUNNER_MPRIS_BRIDGE_H_
#define RUNNER_MPRIS_BRIDGE_H_

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

G_BEGIN_DECLS

typedef struct _SayuriMprisBridge SayuriMprisBridge;

SayuriMprisBridge* sayuri_mpris_bridge_new(FlBinaryMessenger* messenger,
                                           GtkWindow* window);
void sayuri_mpris_bridge_free(SayuriMprisBridge* bridge);

G_END_DECLS

#endif  // RUNNER_MPRIS_BRIDGE_H_
