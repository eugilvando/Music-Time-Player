#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  // Files dragged over the window.
  FlMethodChannel* files_channel;
  FlValue* dragged;
  gboolean dropping;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Whether the app was started with |name| in the command line.
static gboolean has_argument(MyApplication* self, const gchar* name) {
  return self->dart_entrypoint_arguments != nullptr &&
         g_strv_contains(self->dart_entrypoint_arguments, name);
}

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  // Started in the tray: the window waits until someone asks for it.
  if (has_argument(self, "--tray")) return;
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Tells the app what is being dragged and where the pointer is.
static void send_files(MyApplication* self, const gchar* event, FlValue* paths,
                       gint x, gint y) {
  if (self->files_channel == nullptr) return;
  g_autoptr(FlValue) arguments = fl_value_new_map();
  if (paths != nullptr) {
    fl_value_set_string(arguments, "paths", paths);
  } else {
    fl_value_set_string_take(arguments, "paths", fl_value_new_list());
  }
  fl_value_set_string_take(arguments, "x", fl_value_new_int(x));
  fl_value_set_string_take(arguments, "y", fl_value_new_int(y));
  fl_method_channel_invoke_method(self->files_channel, event, arguments,
                                  nullptr, nullptr, nullptr);
}

static gboolean drag_motion_cb(GtkWidget* widget, GdkDragContext* context,
                               gint x, gint y, guint time, gpointer data) {
  MyApplication* self = MY_APPLICATION(data);
  const GdkAtom target = gtk_drag_dest_find_target(widget, context, nullptr);
  if (target == GDK_NONE) {
    gdk_drag_status(context, static_cast<GdkDragAction>(0), time);
    return FALSE;
  }
  gdk_drag_status(context, GDK_ACTION_COPY, time);
  if (self->dragged == nullptr) {
    // The paths are asked for once, when the pointer comes in.
    self->dragged = fl_value_new_list();
    self->dropping = FALSE;
    gtk_drag_get_data(widget, context, target, time);
  } else {
    send_files(self, "dragMove", nullptr, x, y);
  }
  return TRUE;
}

static void drag_leave_cb(GtkWidget* widget, GdkDragContext* context,
                          guint time, gpointer data) {
  MyApplication* self = MY_APPLICATION(data);
  if (self->dragged == nullptr) return;
  g_clear_pointer(&self->dragged, fl_value_unref);
  // GTK also leaves right before a drop, which then brings the paths.
  send_files(self, "dragLeave", nullptr, 0, 0);
}

static gboolean drag_drop_cb(GtkWidget* widget, GdkDragContext* context, gint x,
                             gint y, guint time, gpointer data) {
  MyApplication* self = MY_APPLICATION(data);
  const GdkAtom target = gtk_drag_dest_find_target(widget, context, nullptr);
  if (target == GDK_NONE) return FALSE;
  self->dropping = TRUE;
  gtk_drag_get_data(widget, context, target, time);
  return TRUE;
}

static void drag_data_received_cb(GtkWidget* widget, GdkDragContext* context,
                                  gint x, gint y, GtkSelectionData* selection,
                                  guint info, guint time, gpointer data) {
  MyApplication* self = MY_APPLICATION(data);
  g_autoptr(FlValue) paths = fl_value_new_list();
  g_auto(GStrv) uris = gtk_selection_data_get_uris(selection);
  for (gchar** uri = uris; uri != nullptr && *uri != nullptr; ++uri) {
    g_autofree gchar* path = g_filename_from_uri(*uri, nullptr, nullptr);
    if (path != nullptr) {
      fl_value_append_take(paths, fl_value_new_string(path));
    }
  }
  if (self->dropping) {
    self->dropping = FALSE;
    send_files(self, "drop", paths, x, y);
    gtk_drag_finish(context, TRUE, FALSE, time);
  } else if (self->dragged != nullptr) {
    send_files(self, "dragEnter", paths, x, y);
  }
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));

  // Use a header bar when running in GNOME as this is the common style used
  // by applications and is the setup most users will be using (e.g. Ubuntu
  // desktop).
  // If running on X and not using GNOME then just use a traditional title bar
  // in case the window manager does more exotic layout, e.g. tiling.
  // If running on Wayland assume the header bar will work (may need changing
  // if future cases occur).
  gboolean use_header_bar = TRUE;
#ifdef GDK_WINDOWING_X11
  GdkScreen* screen = gtk_window_get_screen(window);
  if (GDK_IS_X11_SCREEN(screen)) {
    const gchar* wm_name = gdk_x11_screen_get_window_manager_name(screen);
    if (g_strcmp0(wm_name, "GNOME Shell") != 0) {
      use_header_bar = FALSE;
    }
  }
#endif
  if (use_header_bar) {
    GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
    gtk_widget_show(GTK_WIDGET(header_bar));
    gtk_header_bar_set_title(header_bar, "Music Time");
    gtk_header_bar_set_show_close_button(header_bar, TRUE);
    gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));
  } else {
    gtk_window_set_title(window, "Music Time");
  }

  // The desktop filename and themed icon use the existing application ID.
  // Keep the ID unchanged: it also identifies the existing user profile.
  gtk_window_set_icon_name(window, APPLICATION_ID);
  gtk_window_set_default_size(window, 1280, 720);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  // Impeller can produce corrupt geometry with virtual GPU drivers. Keep the
  // application on Skia; its launcher chooses Mesa software GL or a CPU fallback.
  fl_dart_project_set_enable_impeller(project, FALSE);
  g_message("Music Time graphics: renderer=%s; impeller=disabled; software_gl=%s",
            g_getenv("FLUTTER_LINUX_RENDERER") != nullptr
                ? g_getenv("FLUTTER_LINUX_RENDERER") : "opengl",
            g_getenv("LIBGL_ALWAYS_SOFTWARE") != nullptr
                ? g_getenv("LIBGL_ALWAYS_SOFTWARE") : "unset");
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->files_channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "music_time/files", FL_METHOD_CODEC(codec));
  gtk_drag_dest_set(GTK_WIDGET(view), static_cast<GtkDestDefaults>(0), nullptr,
                    0, GDK_ACTION_COPY);
  gtk_drag_dest_add_uri_targets(GTK_WIDGET(view));
  g_signal_connect(view, "drag-motion", G_CALLBACK(drag_motion_cb), self);
  g_signal_connect(view, "drag-leave", G_CALLBACK(drag_leave_cb), self);
  g_signal_connect(view, "drag-drop", G_CALLBACK(drag_drop_cb), self);
  g_signal_connect(view, "drag-data-received",
                   G_CALLBACK(drag_data_received_cb), self);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  g_clear_pointer(&self->dragged, fl_value_unref);
  g_clear_object(&self->files_channel);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
