#include "mpris_bridge.h"

#include <gio/gio.h>
#include <string.h>

static const gchar* kMprisIntrospectionXml =
    "<node>"
    "  <interface name='org.mpris.MediaPlayer2'>"
    "    <method name='Raise'/>"
    "    <method name='Quit'/>"
    "    <property name='CanQuit' type='b' access='read'/>"
    "    <property name='CanRaise' type='b' access='read'/>"
    "    <property name='HasTrackList' type='b' access='read'/>"
    "    <property name='Identity' type='s' access='read'/>"
    "    <property name='DesktopEntry' type='s' access='read'/>"
    "    <property name='SupportedUriSchemes' type='as' access='read'/>"
    "    <property name='SupportedMimeTypes' type='as' access='read'/>"
    "  </interface>"
    "  <interface name='org.mpris.MediaPlayer2.Player'>"
    "    <method name='Next'/>"
    "    <method name='Previous'/>"
    "    <method name='Pause'/>"
    "    <method name='PlayPause'/>"
    "    <method name='Stop'/>"
    "    <method name='Play'/>"
    "    <method name='Seek'>"
    "      <arg direction='in' name='Offset' type='x'/>"
    "    </method>"
    "    <method name='SetPosition'>"
    "      <arg direction='in' name='TrackId' type='o'/>"
    "      <arg direction='in' name='Position' type='x'/>"
    "    </method>"
    "    <property name='PlaybackStatus' type='s' access='read'/>"
    "    <property name='Metadata' type='a{sv}' access='read'/>"
    "    <property name='Volume' type='d' access='readwrite'/>"
    "    <property name='Position' type='x' access='read'/>"
    "    <property name='CanGoNext' type='b' access='read'/>"
    "    <property name='CanGoPrevious' type='b' access='read'/>"
    "    <property name='CanPlay' type='b' access='read'/>"
    "    <property name='CanPause' type='b' access='read'/>"
    "    <property name='CanSeek' type='b' access='read'/>"
    "    <property name='CanControl' type='b' access='read'/>"
    "  </interface>"
    "</node>";

static const gchar* kMprisBusName = "org.mpris.MediaPlayer2.sayuri";
static const gchar* kMprisObjectPath = "/org/mpris/MediaPlayer2";
static const gchar* kMprisTrackPath = "/com/sayuri/sayuri/track/current";

struct _SayuriMprisBridge {
  FlMethodChannel* channel;
  GtkWindow* window;
  GDBusConnection* connection;
  GDBusNodeInfo* introspection;
  guint bus_owner_id;
  guint root_reg_id;
  guint player_reg_id;

  gchar* title;
  gchar* artist;
  gchar* album;
  gchar* artwork_path;
  gint64 duration_ms;
  gint64 position_ms;
  gboolean playing;
  gboolean can_next;
  gboolean can_previous;
};

static void send_command(SayuriMprisBridge* bridge,
                         const gchar* action,
                         gdouble argument) {
  if (!bridge || !bridge->channel) return;
  g_autoptr(FlValue) args = fl_value_new_map();
  fl_value_set_string_take(args, "action", fl_value_new_string(action));
  fl_value_set_string_take(args, "argument", fl_value_new_float(argument));
  fl_method_channel_invoke_method(bridge->channel, "command", args, nullptr,
                                  nullptr, nullptr);
}

static GVariant* build_metadata(SayuriMprisBridge* bridge) {
  GVariantBuilder builder;
  g_variant_builder_init(&builder, G_VARIANT_TYPE("a{sv}"));
  if (!bridge->title || bridge->title[0] == '\0') {
    return g_variant_builder_end(&builder);
  }
  g_variant_builder_add(&builder, "{sv}", "mpris:trackid",
                        g_variant_new_object_path(kMprisTrackPath));
  g_variant_builder_add(&builder, "{sv}", "mpris:length",
                        g_variant_new_int64(bridge->duration_ms * 1000));
  g_variant_builder_add(&builder, "{sv}", "xesam:title",
                        g_variant_new_string(bridge->title));
  if (bridge->artist && bridge->artist[0] != '\0') {
    GVariantBuilder artists;
    g_variant_builder_init(&artists, G_VARIANT_TYPE("as"));
    g_variant_builder_add(&artists, "s", bridge->artist);
    g_variant_builder_add(&builder, "{sv}", "xesam:artist",
                          g_variant_builder_end(&artists));
  }
  if (bridge->album && bridge->album[0] != '\0') {
    g_variant_builder_add(&builder, "{sv}", "xesam:album",
                          g_variant_new_string(bridge->album));
  }
  if (bridge->artwork_path && bridge->artwork_path[0] != '\0') {
    g_autofree gchar* art_uri =
        g_filename_to_uri(bridge->artwork_path, nullptr, nullptr);
    if (art_uri) {
      g_variant_builder_add(&builder, "{sv}", "mpris:artUrl",
                            g_variant_new_string(art_uri));
    }
  }
  return g_variant_builder_end(&builder);
}

static const gchar* playback_status(SayuriMprisBridge* bridge) {
  if (!bridge->title || bridge->title[0] == '\0') return "Stopped";
  return bridge->playing ? "Playing" : "Paused";
}

static void emit_player_properties(SayuriMprisBridge* bridge) {
  if (!bridge->connection) return;
  GVariantBuilder changed;
  g_variant_builder_init(&changed, G_VARIANT_TYPE("a{sv}"));
  g_variant_builder_add(&changed, "{sv}", "PlaybackStatus",
                        g_variant_new_string(playback_status(bridge)));
  g_variant_builder_add(&changed, "{sv}", "Metadata", build_metadata(bridge));
  g_variant_builder_add(&changed, "{sv}", "CanGoNext",
                        g_variant_new_boolean(bridge->can_next));
  g_variant_builder_add(&changed, "{sv}", "CanGoPrevious",
                        g_variant_new_boolean(bridge->can_previous));
  g_variant_builder_add(&changed, "{sv}", "Position",
                        g_variant_new_int64(bridge->position_ms * 1000));
  g_variant_builder_add(
      &changed, "{sv}", "CanPlay",
      g_variant_new_boolean(bridge->title && bridge->title[0] != '\0'));
  g_variant_builder_add(
      &changed, "{sv}", "CanPause",
      g_variant_new_boolean(bridge->title && bridge->title[0] != '\0'));

  GVariantBuilder invalidated;
  g_variant_builder_init(&invalidated, G_VARIANT_TYPE("as"));

  g_dbus_connection_emit_signal(
      bridge->connection, nullptr, kMprisObjectPath,
      "org.freedesktop.DBus.Properties", "PropertiesChanged",
      g_variant_new("(sa{sv}as)", "org.mpris.MediaPlayer2.Player", &changed,
                    &invalidated),
      nullptr);
}

static void handle_root_method(GDBusConnection*, const gchar*, const gchar*,
                               const gchar*, const gchar* method_name,
                               GVariant*, GDBusMethodInvocation* invocation,
                               gpointer user_data) {
  auto* bridge = static_cast<SayuriMprisBridge*>(user_data);
  if (g_strcmp0(method_name, "Raise") == 0) {
    if (bridge->window) {
      gtk_window_present(bridge->window);
    }
    g_dbus_method_invocation_return_value(invocation, nullptr);
  } else if (g_strcmp0(method_name, "Quit") == 0) {
    if (bridge->window) {
      gtk_window_close(bridge->window);
    }
    g_dbus_method_invocation_return_value(invocation, nullptr);
  } else {
    g_dbus_method_invocation_return_error(invocation, G_DBUS_ERROR,
                                          G_DBUS_ERROR_UNKNOWN_METHOD,
                                          "Unknown method %s", method_name);
  }
}

static GVariant* handle_root_get_property(GDBusConnection*, const gchar*,
                                          const gchar*, const gchar*,
                                          const gchar* property_name, GError**,
                                          gpointer) {
  if (g_strcmp0(property_name, "CanQuit") == 0) return g_variant_new_boolean(TRUE);
  if (g_strcmp0(property_name, "CanRaise") == 0) return g_variant_new_boolean(TRUE);
  if (g_strcmp0(property_name, "HasTrackList") == 0) {
    return g_variant_new_boolean(FALSE);
  }
  if (g_strcmp0(property_name, "Identity") == 0) {
    return g_variant_new_string("Sayuri");
  }
  if (g_strcmp0(property_name, "DesktopEntry") == 0) {
    return g_variant_new_string(APPLICATION_ID);
  }
  if (g_strcmp0(property_name, "SupportedUriSchemes") == 0 ||
      g_strcmp0(property_name, "SupportedMimeTypes") == 0) {
    GVariantBuilder b;
    g_variant_builder_init(&b, G_VARIANT_TYPE("as"));
    return g_variant_builder_end(&b);
  }
  return nullptr;
}

static void handle_player_method(GDBusConnection*, const gchar*, const gchar*,
                                 const gchar*, const gchar* method_name,
                                 GVariant* parameters,
                                 GDBusMethodInvocation* invocation,
                                 gpointer user_data) {
  auto* bridge = static_cast<SayuriMprisBridge*>(user_data);
  if (g_strcmp0(method_name, "Play") == 0) {
    send_command(bridge, "play", 0.0);
  } else if (g_strcmp0(method_name, "Pause") == 0) {
    send_command(bridge, "pause", 0.0);
  } else if (g_strcmp0(method_name, "PlayPause") == 0) {
    send_command(bridge, "toggle", 0.0);
  } else if (g_strcmp0(method_name, "Stop") == 0) {
    send_command(bridge, "pause", 0.0);
  } else if (g_strcmp0(method_name, "Next") == 0) {
    send_command(bridge, "next", 0.0);
  } else if (g_strcmp0(method_name, "Previous") == 0) {
    send_command(bridge, "previous", 0.0);
  } else if (g_strcmp0(method_name, "Seek") == 0) {
    gint64 offset_us = 0;
    g_variant_get(parameters, "(x)", &offset_us);
    gint64 target_ms = bridge->position_ms + (offset_us / 1000);
    if (target_ms < 0) target_ms = 0;
    if (bridge->duration_ms > 0 && target_ms > bridge->duration_ms) {
      target_ms = bridge->duration_ms;
    }
    send_command(bridge, "seek", static_cast<gdouble>(target_ms));
  } else if (g_strcmp0(method_name, "SetPosition") == 0) {
    const gchar* track_id = nullptr;
    gint64 position_us = 0;
    g_variant_get(parameters, "(&ox)", &track_id, &position_us);
    gint64 target_ms = position_us / 1000;
    if (target_ms < 0) target_ms = 0;
    send_command(bridge, "seek", static_cast<gdouble>(target_ms));
  }
  g_dbus_method_invocation_return_value(invocation, nullptr);
}

static GVariant* handle_player_get_property(GDBusConnection*, const gchar*,
                                            const gchar*, const gchar*,
                                            const gchar* property_name,
                                            GError**, gpointer user_data) {
  auto* bridge = static_cast<SayuriMprisBridge*>(user_data);
  const gboolean has_song = bridge->title && bridge->title[0] != '\0';
  if (g_strcmp0(property_name, "PlaybackStatus") == 0) {
    return g_variant_new_string(playback_status(bridge));
  }
  if (g_strcmp0(property_name, "Metadata") == 0) {
    return build_metadata(bridge);
  }
  if (g_strcmp0(property_name, "Volume") == 0) {
    return g_variant_new_double(1.0);
  }
  if (g_strcmp0(property_name, "Position") == 0) {
    return g_variant_new_int64(bridge->position_ms * 1000);
  }
  if (g_strcmp0(property_name, "CanGoNext") == 0) {
    return g_variant_new_boolean(bridge->can_next);
  }
  if (g_strcmp0(property_name, "CanGoPrevious") == 0) {
    return g_variant_new_boolean(bridge->can_previous);
  }
  if (g_strcmp0(property_name, "CanPlay") == 0 ||
      g_strcmp0(property_name, "CanPause") == 0 ||
      g_strcmp0(property_name, "CanSeek") == 0) {
    return g_variant_new_boolean(has_song);
  }
  if (g_strcmp0(property_name, "CanControl") == 0) {
    return g_variant_new_boolean(TRUE);
  }
  return nullptr;
}

static const GDBusInterfaceVTable kRootVTable = {
    handle_root_method,
    handle_root_get_property,
    nullptr,
    {nullptr},
};

static const GDBusInterfaceVTable kPlayerVTable = {
    handle_player_method,
    handle_player_get_property,
    nullptr,
    {nullptr},
};

static void on_bus_acquired(GDBusConnection* connection, const gchar*,
                            gpointer user_data) {
  auto* bridge = static_cast<SayuriMprisBridge*>(user_data);
  bridge->connection = G_DBUS_CONNECTION(g_object_ref(connection));
  if (!bridge->introspection) return;
  bridge->root_reg_id = g_dbus_connection_register_object(
      connection, kMprisObjectPath, bridge->introspection->interfaces[0],
      &kRootVTable, bridge, nullptr, nullptr);
  bridge->player_reg_id = g_dbus_connection_register_object(
      connection, kMprisObjectPath, bridge->introspection->interfaces[1],
      &kPlayerVTable, bridge, nullptr, nullptr);
}

static const gchar* map_string(FlValue* map, const gchar* key) {
  FlValue* v = fl_value_lookup_string(map, key);
  return (v && fl_value_get_type(v) == FL_VALUE_TYPE_STRING)
             ? fl_value_get_string(v)
             : "";
}

static gint64 map_int(FlValue* map, const gchar* key) {
  FlValue* v = fl_value_lookup_string(map, key);
  if (!v) return 0;
  if (fl_value_get_type(v) == FL_VALUE_TYPE_INT) return fl_value_get_int(v);
  if (fl_value_get_type(v) == FL_VALUE_TYPE_FLOAT) {
    return static_cast<gint64>(fl_value_get_float(v));
  }
  return 0;
}

static gboolean map_bool(FlValue* map, const gchar* key) {
  FlValue* v = fl_value_lookup_string(map, key);
  return (v && fl_value_get_type(v) == FL_VALUE_TYPE_BOOL)
             ? fl_value_get_bool(v)
             : FALSE;
}

static void on_method_call(FlMethodChannel*, FlMethodCall* call,
                           gpointer user_data) {
  auto* bridge = static_cast<SayuriMprisBridge*>(user_data);
  const gchar* method = fl_method_call_get_name(call);
  if (g_strcmp0(method, "update") == 0) {
    FlValue* args = fl_method_call_get_args(call);
    if (args && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      g_free(bridge->title);
      g_free(bridge->artist);
      g_free(bridge->album);
      g_free(bridge->artwork_path);
      bridge->title = g_strdup(map_string(args, "title"));
      bridge->artist = g_strdup(map_string(args, "artist"));
      bridge->album = g_strdup(map_string(args, "album"));
      bridge->artwork_path = g_strdup(map_string(args, "artworkPath"));
      bridge->duration_ms = map_int(args, "durationMs");
      bridge->position_ms = map_int(args, "positionMs");
      bridge->playing = map_bool(args, "playing");
      bridge->can_next = map_bool(args, "canSkipNext");
      bridge->can_previous = map_bool(args, "canSkipPrevious");
      emit_player_properties(bridge);
    }
    fl_method_call_respond_success(call, nullptr, nullptr);
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
  }
}

SayuriMprisBridge* sayuri_mpris_bridge_new(FlBinaryMessenger* messenger,
                                           GtkWindow* window) {
  auto* bridge = g_new0(SayuriMprisBridge, 1);
  bridge->window = window;

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  bridge->channel = fl_method_channel_new(messenger, "com.sayuri/now-playing",
                                          FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(bridge->channel, on_method_call,
                                            bridge, nullptr);

  g_autoptr(GError) error = nullptr;
  bridge->introspection =
      g_dbus_node_info_new_for_xml(kMprisIntrospectionXml, &error);
  if (bridge->introspection) {
    bridge->bus_owner_id =
        g_bus_own_name(G_BUS_TYPE_SESSION, kMprisBusName,
                       G_BUS_NAME_OWNER_FLAGS_NONE, on_bus_acquired, nullptr,
                       nullptr, bridge, nullptr);
  }
  return bridge;
}

void sayuri_mpris_bridge_free(SayuriMprisBridge* bridge) {
  if (!bridge) return;
  if (bridge->bus_owner_id > 0) {
    g_bus_unown_name(bridge->bus_owner_id);
    bridge->bus_owner_id = 0;
  }
  if (bridge->connection) {
    if (bridge->root_reg_id > 0) {
      g_dbus_connection_unregister_object(bridge->connection,
                                          bridge->root_reg_id);
    }
    if (bridge->player_reg_id > 0) {
      g_dbus_connection_unregister_object(bridge->connection,
                                          bridge->player_reg_id);
    }
    g_clear_object(&bridge->connection);
  }
  g_clear_pointer(&bridge->introspection, g_dbus_node_info_unref);
  g_clear_object(&bridge->channel);
  g_free(bridge->title);
  g_free(bridge->artist);
  g_free(bridge->album);
  g_free(bridge->artwork_path);
  g_free(bridge);
}
