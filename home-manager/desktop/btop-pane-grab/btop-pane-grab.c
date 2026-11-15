// Fullscreen transparent layer-shell surface that sits above regular windows
// and catches pointer clicks outside a given rectangle. When clicked, it asks
// niri to close the popup window and exits. Used by btop-pane so the popup
// behaves like a real dropdown: clicking anywhere outside dismisses it.
//
// usage: btop-pane-grab NIRI_BIN WINDOW_ID X Y W H
//   X Y W H are the popup rect in output-local logical pixels.

#define _GNU_SOURCE
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/types.h>
#include <unistd.h>
#include <wayland-client.h>

#include "wlr-layer-shell-unstable-v1-client-protocol.h"

static struct wl_display *display;
static struct wl_compositor *compositor;
static struct wl_shm *shm;
static struct wl_seat *seat;
static struct zwlr_layer_shell_v1 *layer_shell;
static struct wl_surface *surface;
static struct zwlr_layer_surface_v1 *layer_surface;
static struct wl_pointer *pointer;

static const char *niri_path;
static const char *win_id;
static int rect_x, rect_y, rect_w, rect_h;
static int have_buffer;

static void close_window(void) {
    pid_t pid = fork();
    if (pid == 0) {
        execl(niri_path, "niri", "msg", "action", "close-window", "--id",
              win_id, (char *)NULL);
        _exit(1);
    }
    exit(0);
}

static void shm_format(void *data, struct wl_shm *s, uint32_t format) {
    (void)data;
    (void)s;
    (void)format;
}
static const struct wl_shm_listener shm_listener = { .format = shm_format };

static void layer_configure(void *data, struct zwlr_layer_surface_v1 *ls,
                            uint32_t serial, uint32_t width, uint32_t height) {
    (void)data;
    zwlr_layer_surface_v1_ack_configure(ls, serial);
    if (have_buffer || width == 0 || height == 0) {
        return;
    }

    int stride = (int)width * 4;
    int size = stride * (int)height;
    int fd = memfd_create("btop-pane-grab", MFD_CLOEXEC);
    if (fd < 0) {
        perror("btop-pane-grab: memfd_create");
        exit(1);
    }
    if (ftruncate(fd, size) < 0) {
        perror("btop-pane-grab: ftruncate");
        exit(1);
    }
    void *pixels = mmap(NULL, size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    if (pixels == MAP_FAILED) {
        perror("btop-pane-grab: mmap");
        exit(1);
    }
    memset(pixels, 0, size);

    struct wl_shm_pool *pool = wl_shm_create_pool(shm, fd, size);
    struct wl_buffer *buffer = wl_shm_pool_create_buffer(
        pool, 0, width, height, stride, WL_SHM_FORMAT_ARGB8888);
    wl_shm_pool_destroy(pool);
    close(fd);

    // Input region: everything except the popup rect (plus a small margin so
    // the focus ring / border around the popup stays clickable).
    int margin = 6;
    int x0 = rect_x - margin, y0 = rect_y - margin;
    int x1 = rect_x + rect_w + margin, y1 = rect_y + rect_h + margin;
    if (x0 < 0) x0 = 0;
    if (y0 < 0) y0 = 0;
    if (x1 > (int)width) x1 = (int)width;
    if (y1 > (int)height) y1 = (int)height;

    struct wl_region *region = wl_compositor_create_region(compositor);
    if (y0 > 0) wl_region_add(region, 0, 0, width, y0);
    if (y1 < (int)height) wl_region_add(region, 0, y1, width, height - y1);
    if (x0 > 0) wl_region_add(region, 0, y0, x0, y1 - y0);
    if (x1 < (int)width) wl_region_add(region, x1, y0, width - x1, y1 - y0);
    wl_surface_set_input_region(surface, region);
    wl_region_destroy(region);

    wl_surface_attach(surface, buffer, 0, 0);
    wl_surface_damage_buffer(surface, 0, 0, width, height);
    wl_surface_commit(surface);
    have_buffer = 1;
}

static void layer_closed(void *data, struct zwlr_layer_surface_v1 *ls) {
    (void)data;
    (void)ls;
    exit(0);
}
static const struct zwlr_layer_surface_v1_listener layer_listener = {
    .configure = layer_configure,
    .closed = layer_closed,
};

static void ptr_enter(void *d, struct wl_pointer *p, uint32_t serial,
                      struct wl_surface *s, wl_fixed_t x, wl_fixed_t y) {
    (void)d; (void)p; (void)serial; (void)s; (void)x; (void)y;
}
static void ptr_leave(void *d, struct wl_pointer *p, uint32_t serial,
                      struct wl_surface *s) {
    (void)d; (void)p; (void)serial; (void)s;
}
static void ptr_motion(void *d, struct wl_pointer *p, uint32_t time,
                       wl_fixed_t x, wl_fixed_t y) {
    (void)d; (void)p; (void)time; (void)x; (void)y;
}
static void ptr_button(void *d, struct wl_pointer *p, uint32_t serial,
                       uint32_t time, uint32_t button, uint32_t state) {
    (void)d; (void)p; (void)serial; (void)time; (void)button;
    if (state == WL_POINTER_BUTTON_STATE_PRESSED) {
        close_window();
    }
}
static void ptr_axis(void *d, struct wl_pointer *p, uint32_t time,
                     uint32_t axis, wl_fixed_t value) {
    (void)d; (void)p; (void)time; (void)axis; (void)value;
}
static void ptr_frame(void *d, struct wl_pointer *p) { (void)d; (void)p; }
static void ptr_axis_source(void *d, struct wl_pointer *p, uint32_t source) {
    (void)d; (void)p; (void)source;
}
static void ptr_axis_stop(void *d, struct wl_pointer *p, uint32_t time,
                          uint32_t axis) {
    (void)d; (void)p; (void)time; (void)axis;
}
static void ptr_axis_discrete(void *d, struct wl_pointer *p, uint32_t axis,
                              int32_t discrete) {
    (void)d; (void)p; (void)axis; (void)discrete;
}
static const struct wl_pointer_listener pointer_listener = {
    .enter = ptr_enter,
    .leave = ptr_leave,
    .motion = ptr_motion,
    .button = ptr_button,
    .axis = ptr_axis,
    .frame = ptr_frame,
    .axis_source = ptr_axis_source,
    .axis_stop = ptr_axis_stop,
    .axis_discrete = ptr_axis_discrete,
};

static void seat_capabilities(void *data, struct wl_seat *s, uint32_t caps) {
    (void)data;
    if ((caps & WL_SEAT_CAPABILITY_POINTER) && pointer == NULL) {
        pointer = wl_seat_get_pointer(s);
        wl_pointer_add_listener(pointer, &pointer_listener, NULL);
    }
}
static void seat_name(void *data, struct wl_seat *s, const char *name) {
    (void)data;
    (void)s;
    (void)name;
}
static const struct wl_seat_listener seat_listener = {
    .capabilities = seat_capabilities,
    .name = seat_name,
};

static void registry_global(void *data, struct wl_registry *registry,
                            uint32_t name, const char *interface,
                            uint32_t version) {
    (void)data;
    if (strcmp(interface, wl_compositor_interface.name) == 0) {
        compositor = wl_registry_bind(registry, name, &wl_compositor_interface,
                                      version < 4 ? version : 4);
    } else if (strcmp(interface, wl_shm_interface.name) == 0) {
        shm = wl_registry_bind(registry, name, &wl_shm_interface, 1);
        wl_shm_add_listener(shm, &shm_listener, NULL);
    } else if (strcmp(interface, zwlr_layer_shell_v1_interface.name) == 0) {
        layer_shell = wl_registry_bind(registry, name,
                                       &zwlr_layer_shell_v1_interface,
                                       version < 4 ? version : 4);
    } else if (strcmp(interface, wl_seat_interface.name) == 0) {
        seat = wl_registry_bind(registry, name, &wl_seat_interface,
                                version < 5 ? version : 5);
        wl_seat_add_listener(seat, &seat_listener, NULL);
    }
}
static void registry_global_remove(void *data, struct wl_registry *registry,
                                   uint32_t name) {
    (void)data; (void)registry; (void)name;
}
static const struct wl_registry_listener registry_listener = {
    .global = registry_global,
    .global_remove = registry_global_remove,
};

int main(int argc, char **argv) {
    if (argc < 7) {
        fprintf(stderr, "usage: %s NIRI_BIN WINDOW_ID X Y W H\n", argv[0]);
        return 1;
    }
    niri_path = argv[1];
    win_id = argv[2];
    rect_x = atoi(argv[3]);
    rect_y = atoi(argv[4]);
    rect_w = atoi(argv[5]);
    rect_h = atoi(argv[6]);

    display = wl_display_connect(NULL);
    if (display == NULL) {
        fprintf(stderr, "btop-pane-grab: cannot connect to wayland\n");
        return 1;
    }
    struct wl_registry *registry = wl_display_get_registry(display);
    wl_registry_add_listener(registry, &registry_listener, NULL);
    wl_display_roundtrip(display);
    if (compositor == NULL || shm == NULL || layer_shell == NULL ||
        seat == NULL) {
        fprintf(stderr, "btop-pane-grab: missing wayland globals\n");
        return 1;
    }

    surface = wl_compositor_create_surface(compositor);
    layer_surface = zwlr_layer_shell_v1_get_layer_surface(
        layer_shell, surface, NULL, ZWLR_LAYER_SHELL_V1_LAYER_OVERLAY,
        "btop-pane-grab");
    zwlr_layer_surface_v1_add_listener(layer_surface, &layer_listener, NULL);
    zwlr_layer_surface_v1_set_anchor(
        layer_surface,
        ZWLR_LAYER_SURFACE_V1_ANCHOR_TOP |
            ZWLR_LAYER_SURFACE_V1_ANCHOR_BOTTOM |
            ZWLR_LAYER_SURFACE_V1_ANCHOR_LEFT |
            ZWLR_LAYER_SURFACE_V1_ANCHOR_RIGHT);
    zwlr_layer_surface_v1_set_exclusive_zone(layer_surface, -1);
    zwlr_layer_surface_v1_set_keyboard_interactivity(
        layer_surface, ZWLR_LAYER_SURFACE_V1_KEYBOARD_INTERACTIVITY_NONE);
    wl_surface_commit(surface);

    while (wl_display_dispatch(display) != -1) {
    }
    return 0;
}
