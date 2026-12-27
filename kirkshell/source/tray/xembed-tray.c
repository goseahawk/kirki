/*
 * kirkshell-xembed-tray: tray icons of older apps, in Kirkshell's panel.
 *
 * Older X11 apps show a tray icon by handing a small window of their own to
 * the tray, which takes it in (the freedesktop "system tray" and "XEmbed"
 * specifications). The panel shows the icons apps publish on D-Bus instead
 * (StatusNotifierItem). This program is the tray those apps look for: it
 * keeps their icon windows in a window of its own that never shows, copies
 * each icon's picture to an item on D-Bus, and turns clicks on the panel's
 * icon into clicks on the app's window, placed so the app's menu opens just
 * above the panel.
 *
 * The same idea as Plasma's xembedsniproxy, made for Kirkshell on Hyprland.
 *
 *   kirkshell-xembed-tray [-v]     -v: say what it does, for finding problems
 */

#define _GNU_SOURCE
#include <errno.h>
#include <signal.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/epoll.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <sys/un.h>
#include <unistd.h>

#include <systemd/sd-bus.h>
#include <systemd/sd-event.h>
#include <xcb/composite.h>
#include <xcb/damage.h>
#include <xcb/randr.h>
#include <xcb/shape.h>
#include <xcb/xcb.h>
#include <xcb/xfixes.h>
#include <xcb/xtest.h>

#define ICON_MIN 16                  /* sizes of icon windows kept as they are */
#define ICON_MAX 32                  /* (the biggest as Plasma; others get this) */
#define PARK (-32000)                /* where the holding window waits: off every screen */
#define HELPER "kirkshell-xembed-tray" /* its name and class (the shell leaves it out) */
#define WATCHER "org.kde.StatusNotifierWatcher"
#define ITEM_PATH "/StatusNotifierItem"
#define ITEM_IFACE "org.kde.StatusNotifierItem"

#define XEMBED_EMBEDDED_NOTIFY 0
#define XEMBED_MAPPED (1 << 0)
#define TRAY_REQUEST_DOCK 0

#define MSEC 1000ULL
#define MAX_MENUS 16
#define MAX_MONITORS 16

/* ---------------------------------------------------------------- state */

struct icon {
    struct icon *next;
    xcb_window_t client;          /* the app's icon window */
    xcb_window_t inner;           /* ours around it, with the same depth */
    xcb_colormap_t colormap;      /* made for it, when its visual needs one */
    xcb_damage_damage_t damage;
    xcb_visualid_t visual;
    uint8_t depth;
    uint16_t width, height;
    bool sized;                   /* we picked its size: it keeps it */
    bool mapped;
    char *id, *title;
    uint8_t *pixels;              /* the picture, ARGB in network byte order */
    int pw, ph;
    int empty_tries;
    int scroll_v, scroll_h;       /* scrolling not yet sent */
    sd_event_source *capture_timer;
    sd_bus *bus;                  /* open while the icon is in the panel */
    sd_bus_slot *slot;
};

static bool verbose;
static xcb_connection_t *X;
static xcb_screen_t *screen;
static xcb_window_t root;
static sd_event *loop;
static sd_bus *main_bus;

static struct icon *icons;
static xcb_window_t manager;      /* owns the tray selection */
static xcb_window_t holder;       /* holds the icons; see-through, off-screen */
static bool holder_mapped;
static uint8_t holder_depth;
static xcb_visualid_t holder_visual;
static xcb_colormap_t holder_colormap;
static bool own_selection;
static xcb_timestamp_t selection_time;

static bool have_shape, have_xtest, have_randr, have_xfixes;
static uint8_t damage_event, xfixes_event;

/* After a click: the app's menus, so the holder stays put while they're open */
static sd_event_source *deactivate_timer, *park_timer;
static bool watching_root, park_pending;
static uint64_t menu_deadline;
static xcb_window_t menus[MAX_MENUS];
static int n_menus;

enum {
    A_TRAY, A_OPCODE, A_MANAGER, A_ORIENTATION, A_VISUAL, A_XEMBED, A_XEMBED_INFO,
    A_NET_WM_NAME, A_UTF8_STRING, A_WM_PROTOCOLS, A_WM_DELETE_WINDOW,
    A_WINDOW_TYPE, A_WINDOW_TYPE_UTILITY, A_NET_WM_PID, A_STAMP, A_COUNT
};
static const char *atom_names[A_COUNT] = {
    NULL, "_NET_SYSTEM_TRAY_OPCODE", "MANAGER", "_NET_SYSTEM_TRAY_ORIENTATION",
    "_NET_SYSTEM_TRAY_VISUAL", "_XEMBED", "_XEMBED_INFO", "_NET_WM_NAME", "UTF8_STRING",
    "WM_PROTOCOLS", "WM_DELETE_WINDOW", "_NET_WM_WINDOW_TYPE", "_NET_WM_WINDOW_TYPE_UTILITY",
    "_NET_WM_PID", "_KIRKSHELL_TRAY_TIME",
};
static xcb_atom_t atoms[A_COUNT];

static void say(const char *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    vfprintf(stderr, fmt, ap);
    va_end(ap);
    fputc('\n', stderr);
}
#define debug(...) do { if (verbose) say(__VA_ARGS__); } while (0)

static void *zalloc(size_t n) {
    void *p = calloc(1, n);
    if (!p) { say("out of memory"); exit(1); }
    return p;
}

static uint64_t now(void) {
    uint64_t t = 0;
    sd_event_now(loop, CLOCK_MONOTONIC, &t);
    return t;
}

static int iround(double v) { return v < 0 ? -(int)(-v + 0.5) : (int)(v + 0.5); }

/* Run fn once after usec (again if already waiting, from now) */
static void arm(sd_event_source **src, uint64_t usec, sd_event_time_handler_t fn, void *data) {
    if (!*src) {
        if (sd_event_add_time_relative(loop, src, CLOCK_MONOTONIC, usec, MSEC, fn, data) < 0) *src = NULL;
        return;
    }
    sd_event_source_set_time_relative(*src, usec);
    sd_event_source_set_enabled(*src, SD_EVENT_ONESHOT);
}

static bool armed(sd_event_source *src) {
    int enabled = SD_EVENT_OFF;
    return src && sd_event_source_get_enabled(src, &enabled) >= 0 && enabled != SD_EVENT_OFF;
}

/* ---------------------------------------------------------------- text */

/* Valid UTF-8 for D-Bus: bad bytes become "?"; Latin-1 text is converted */
static char *to_utf8(const char *s, int n, bool latin1) {
    char *out = zalloc((size_t)n * 3 + 1);
    int o = 0;
    for (int i = 0; i < n;) {
        unsigned char c = (unsigned char)s[i];
        if (!c) break;
        if (c < 0x80) { out[o++] = (char)c; i++; continue; }
        if (latin1) {
            out[o++] = (char)(0xc0 | (c >> 6));
            out[o++] = (char)(0x80 | (c & 0x3f));
            i++;
            continue;
        }
        int len = c >= 0xc2 && c <= 0xdf ? 2 : c >= 0xe0 && c <= 0xef ? 3 : c >= 0xf0 && c <= 0xf4 ? 4 : 0;
        bool ok = len && i + len <= n;
        for (int k = 1; ok && k < len; k++) ok = ((unsigned char)s[i + k] & 0xc0) == 0x80;
        if (ok) {
            unsigned char c1 = (unsigned char)s[i + 1];
            if ((c == 0xe0 && c1 < 0xa0) || (c == 0xed && c1 >= 0xa0) ||
                (c == 0xf0 && c1 < 0x90) || (c == 0xf4 && c1 >= 0x90)) ok = false;
        }
        if (!ok) { out[o++] = '?'; i++; continue; }
        memcpy(out + o, s + i, (size_t)len);
        o += len;
        i += len;
    }
    out[o] = 0;
    return out;
}

/* ---------------------------------------------------------------- JSON (Hyprland's replies) */

enum { J_NULL, J_BOOL, J_NUM, J_STR, J_ARR, J_OBJ };
struct json {
    int type, n;
    double num;
    char *str;
    struct json *items;
    char **keys;
};

static const char *jspace(const char *p) {
    while (*p == ' ' || *p == '\t' || *p == '\n' || *p == '\r') p++;
    return p;
}

static int jhex(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if ((c | 32) >= 'a' && (c | 32) <= 'f') return (c | 32) - 'a' + 10;
    return -1;
}

static char *jstring(const char **pp) {
    const char *p = *pp + 1;
    size_t cap = 32, len = 0;
    char *out = zalloc(cap);
    while (*p && *p != '"') {
        if (len + 4 >= cap) {
            char *bigger = realloc(out, cap *= 2);
            if (!bigger) { free(out); return NULL; }
            out = bigger;
        }
        if (*p != '\\') { out[len++] = *p++; continue; }
        unsigned v;
        switch (*++p) {
        case 'n': v = '\n'; break;
        case 't': v = '\t'; break;
        case 'r': v = '\r'; break;
        case 'b': v = '\b'; break;
        case 'f': v = '\f'; break;
        case 'u':
            v = 0;
            for (int i = 1; i <= 4; i++) {
                int h = jhex(p[i]);
                if (h < 0) { free(out); return NULL; }
                v = v * 16 + (unsigned)h;
            }
            p += 4;
            if (v >= 0xd800 && v < 0xe000) v = '?';
            break;
        case 0: free(out); return NULL;
        default: v = (unsigned char)*p;
        }
        p++;
        if (v < 0x80) {
            out[len++] = (char)v;
        } else if (v < 0x800) {
            out[len++] = (char)(0xc0 | (v >> 6));
            out[len++] = (char)(0x80 | (v & 0x3f));
        } else {
            out[len++] = (char)(0xe0 | (v >> 12));
            out[len++] = (char)(0x80 | ((v >> 6) & 0x3f));
            out[len++] = (char)(0x80 | (v & 0x3f));
        }
    }
    if (*p != '"') { free(out); return NULL; }
    out[len] = 0;
    *pp = p + 1;
    return out;
}

static void json_clear(struct json *j) {
    for (int i = 0; i < j->n; i++) {
        json_clear(&j->items[i]);
        if (j->keys) free(j->keys[i]);
    }
    free(j->items);
    free(j->keys);
    free(j->str);
    memset(j, 0, sizeof *j);
}

static bool jvalue(const char **pp, struct json *j, int depth) {
    const char *p = jspace(*pp);
    memset(j, 0, sizeof *j);
    if (depth > 64) return false;
    if (*p == '{' || *p == '[') {
        bool obj = *p == '{';
        char close = obj ? '}' : ']';
        int cap = 0;
        j->type = obj ? J_OBJ : J_ARR;
        p = jspace(p + 1);
        if (*p == close) { *pp = p + 1; return true; }
        for (;;) {
            if (j->n == cap) {
                cap = cap ? cap * 2 : 8;
                struct json *items = realloc(j->items, sizeof *items * (size_t)cap);
                if (!items) return false;
                j->items = items;
                if (obj) {
                    char **keys = realloc(j->keys, sizeof *keys * (size_t)cap);
                    if (!keys) return false;
                    j->keys = keys;
                }
            }
            char *key = NULL;
            if (obj) {
                p = jspace(p);
                if (*p != '"' || !(key = jstring(&p))) return false;
                p = jspace(p);
                if (*p != ':') { free(key); return false; }
                p++;
            }
            if (!jvalue(&p, &j->items[j->n], depth + 1)) {
                json_clear(&j->items[j->n]);
                free(key);
                return false;
            }
            if (obj) j->keys[j->n] = key;
            j->n++;
            p = jspace(p);
            if (*p == ',') { p++; continue; }
            if (*p == close) { *pp = p + 1; return true; }
            return false;
        }
    }
    if (*p == '"') {
        j->type = J_STR;
        if (!(j->str = jstring(&p))) return false;
        *pp = p;
        return true;
    }
    if (!strncmp(p, "true", 4)) { j->type = J_BOOL; j->num = 1; *pp = p + 4; return true; }
    if (!strncmp(p, "false", 5)) { j->type = J_BOOL; *pp = p + 5; return true; }
    if (!strncmp(p, "null", 4)) { j->type = J_NULL; *pp = p + 4; return true; }
    char *end;
    j->num = strtod(p, &end);
    if (end == p) return false;
    j->type = J_NUM;
    *pp = end;
    return true;
}

static struct json *json_parse(const char *s) {
    struct json *j = zalloc(sizeof *j);
    if (!jvalue(&s, j, 0)) {
        json_clear(j);
        free(j);
        return NULL;
    }
    return j;
}

static void json_free(struct json *j) {
    if (!j) return;
    json_clear(j);
    free(j);
}

static struct json *json_get(struct json *o, const char *key) {
    if (!o || o->type != J_OBJ) return NULL;
    for (int i = 0; i < o->n; i++)
        if (!strcmp(o->keys[i], key)) return &o->items[i];
    return NULL;
}

static double json_num(struct json *j, double fallback) { return j && j->type == J_NUM ? j->num : fallback; }
static const char *json_str(struct json *j) { return j && j->type == J_STR ? j->str : ""; }

/* ---------------------------------------------------------------- Hyprland */

static char *hypr_request(const char *cmd) {
    const char *sig = getenv("HYPRLAND_INSTANCE_SIGNATURE"), *run = getenv("XDG_RUNTIME_DIR");
    struct sockaddr_un addr = { .sun_family = AF_UNIX };
    if (!sig || !*sig || !run ||
        snprintf(addr.sun_path, sizeof addr.sun_path, "%s/hypr/%s/.socket.sock", run, sig) >= (int)sizeof addr.sun_path)
        return NULL;
    int fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (fd < 0) return NULL;
    struct timeval tv = { .tv_sec = 1 };
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv);
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof tv);
    size_t len = strlen(cmd), cap = 8192, got = 0;
    if (connect(fd, (struct sockaddr *)&addr, sizeof addr) < 0 || write(fd, cmd, len) != (ssize_t)len) {
        close(fd);
        return NULL;
    }
    char *buf = zalloc(cap);
    for (;;) {
        if (got + 1 >= cap) {
            char *bigger = cap < (16u << 20) ? realloc(buf, cap * 2) : NULL;
            if (!bigger) break;
            buf = bigger;
            cap *= 2;
        }
        ssize_t r = read(fd, buf + got, cap - got - 1);
        if (r < 0 && errno == EINTR) continue;
        if (r <= 0) break;
        got += (size_t)r;
    }
    close(fd);
    buf[got] = 0;
    return buf;
}

static struct json *hypr_json(const char *what) {
    char cmd[64];
    snprintf(cmd, sizeof cmd, "j/%s", what);
    char *reply = hypr_request(cmd);
    struct json *j = reply ? json_parse(reply) : NULL;
    free(reply);
    return j;
}

struct monitor { char name[64]; double x, y, w, h; };

/* Hyprland's monitors, in its layout (logical) coordinates */
static int hypr_monitors(struct monitor *out) {
    struct json *list = hypr_json("monitors");
    int n = 0;
    for (int i = 0; list && list->type == J_ARR && i < list->n && n < MAX_MONITORS; i++) {
        struct json *m = &list->items[i];
        double scale = json_num(json_get(m, "scale"), 1);
        double w = json_num(json_get(m, "width"), 0), h = json_num(json_get(m, "height"), 0);
        if (scale <= 0) scale = 1;
        if ((int)json_num(json_get(m, "transform"), 0) % 2) { double t = w; w = h; h = t; }
        snprintf(out[n].name, sizeof out[n].name, "%s", json_str(json_get(m, "name")));
        out[n].x = json_num(json_get(m, "x"), 0);
        out[n].y = json_num(json_get(m, "y"), 0);
        out[n].w = w / scale;
        out[n].h = h / scale;
        if (out[n].w > 0 && out[n].h > 0) n++;
    }
    json_free(list);
    return n;
}

/* The same monitors as old apps see them: X has its own coordinates */
static int x_monitors(struct monitor *out) {
    if (!have_randr) return 0;
    xcb_randr_get_monitors_reply_t *r = xcb_randr_get_monitors_reply(X, xcb_randr_get_monitors(X, root, 1), NULL);
    if (!r) return 0;
    int n = 0;
    for (xcb_randr_monitor_info_iterator_t it = xcb_randr_get_monitors_monitors_iterator(r);
         it.rem && n < MAX_MONITORS; xcb_randr_monitor_info_next(&it)) {
        xcb_get_atom_name_reply_t *a = xcb_get_atom_name_reply(X, xcb_get_atom_name(X, it.data->name), NULL);
        if (!a) continue;
        snprintf(out[n].name, sizeof out[n].name, "%.*s", xcb_get_atom_name_name_length(a), xcb_get_atom_name_name(a));
        free(a);
        out[n].x = it.data->x;
        out[n].y = it.data->y;
        out[n].w = it.data->width;
        out[n].h = it.data->height;
        if (out[n].w > 0 && out[n].h > 0) n++;
    }
    free(r);
    return n;
}

static int monitor_at(const struct monitor *m, int n, double x, double y) {
    int best = -1;
    double best_d = 0;
    for (int i = 0; i < n; i++) {
        double dx = x < m[i].x ? m[i].x - x : x > m[i].x + m[i].w ? x - m[i].x - m[i].w : 0;
        double dy = y < m[i].y ? m[i].y - y : y > m[i].y + m[i].h ? y - m[i].y - m[i].h : 0;
        if (best < 0 || dx * dx + dy * dy < best_d) { best = i; best_d = dx * dx + dy * dy; }
    }
    return best;
}

/* A point in Hyprland's layout, in X's coordinates (they differ with more
 * than one monitor or with scaling): through the monitor of the same name */
static void layout_to_x(double lx, double ly, const struct monitor *hm, int nh,
                        const struct monitor *xm, int nx, int *x, int *y) {
    *x = iround(lx);
    *y = iround(ly);
    int h = monitor_at(hm, nh, lx, ly);
    if (h < 0) return;
    for (int i = 0; i < nx; i++) {
        if (strcmp(xm[i].name, hm[h].name)) continue;
        *x = iround(xm[i].x + (lx - hm[h].x) * xm[i].w / hm[h].w);
        *y = iround(xm[i].y + (ly - hm[h].y) * xm[i].h / hm[h].h);
        return;
    }
}

/* The bar under the pointer (the panel, or a popup of it): its top and
 * bottom, and whether it sits in the lower half of its screen */
static bool bar_at(double x, double y, const struct monitor *hm, int nh,
                   double *top, double *bottom, bool *lower) {
    struct json *all = hypr_json("layers");
    bool found = false;
    for (int i = 0; all && all->type == J_OBJ && i < all->n && !found; i++) {
        struct json *levels = json_get(&all->items[i], "levels");
        static const char *const top_levels[] = { "3", "2" }; /* overlay, top */
        for (int v = 0; v < 2 && !found; v++) {
            struct json *list = json_get(levels, top_levels[v]);
            for (int k = 0; list && list->type == J_ARR && k < list->n; k++) {
                struct json *l = &list->items[k];
                double lx = json_num(json_get(l, "x"), 0), ly = json_num(json_get(l, "y"), 0);
                double lw = json_num(json_get(l, "w"), 0), lh = json_num(json_get(l, "h"), 0);
                if (x < lx || x >= lx + lw || y < ly || y >= ly + lh || lw < lh) continue;
                int m = monitor_at(hm, nh, lx + lw / 2, ly + lh / 2);
                *top = ly;
                *bottom = ly + lh;
                *lower = m < 0 || ly + lh / 2 > hm[m].y + hm[m].h / 2;
                found = true;
                break;
            }
        }
    }
    json_free(all);
    return found;
}

/* ---------------------------------------------------------------- X helpers */

static void set_text(xcb_window_t w, xcb_atom_t prop, xcb_atom_t type, const char *text, size_t len) {
    xcb_change_property(X, XCB_PROP_MODE_REPLACE, w, prop, type, 8, (uint32_t)len, text);
}

/* A property's bytes (8-bit), NUL-terminated; its type in *type */
static char *get_bytes(xcb_window_t w, xcb_atom_t prop, xcb_atom_t want, int *len, xcb_atom_t *type) {
    xcb_get_property_reply_t *r = xcb_get_property_reply(X, xcb_get_property(X, 0, w, prop, want, 0, 4096), NULL);
    if (!r || r->type == XCB_NONE || r->format != 8) { free(r); return NULL; }
    int n = xcb_get_property_value_length(r);
    char *s = zalloc((size_t)n + 1);
    memcpy(s, xcb_get_property_value(r), (size_t)n);
    *len = n;
    if (type) *type = r->type;
    free(r);
    return s;
}

static xcb_visualtype_t *find_visual(xcb_visualid_t id, uint8_t *depth_out) {
    for (xcb_depth_iterator_t d = xcb_screen_allowed_depths_iterator(screen); d.rem; xcb_depth_next(&d))
        for (xcb_visualtype_iterator_t v = xcb_depth_visuals_iterator(d.data); v.rem; xcb_visualtype_next(&v))
            if (v.data->visual_id == id) {
                if (depth_out) *depth_out = d.data->depth;
                return v.data;
            }
    return NULL;
}

static int bits_per_pixel(uint8_t depth) {
    for (xcb_format_iterator_t f = xcb_setup_pixmap_formats_iterator(xcb_get_setup(X)); f.rem; xcb_format_next(&f))
        if (f.data->depth == depth) return f.data->bits_per_pixel;
    return 0;
}

static unsigned channel(uint32_t pixel, uint32_t mask) {
    if (!mask) return 0;
    int shift = __builtin_ctz(mask), bits = __builtin_popcount(mask);
    uint32_t v = (pixel & mask) >> shift;
    return bits >= 8 ? v >> (bits - 8) : v * 255 / ((1u << bits) - 1);
}

static void holder_input(bool on) {
    if (!have_shape) return;
    if (on) xcb_shape_mask(X, XCB_SHAPE_SO_SET, XCB_SHAPE_SK_INPUT, holder, 0, 0, XCB_NONE);
    else xcb_shape_rectangles(X, XCB_SHAPE_SO_SET, XCB_SHAPE_SK_INPUT, XCB_CLIP_ORDERING_UNSORTED, holder, 0, 0, 0, NULL);
}

/* ---------------------------------------------------------------- icons */

static struct icon *by_client(xcb_window_t w) {
    for (struct icon *ic = icons; ic; ic = ic->next) if (ic->client == w) return ic;
    return NULL;
}

static struct icon *by_inner(xcb_window_t w) {
    for (struct icon *ic = icons; ic; ic = ic->next) if (ic->inner == w) return ic;
    return NULL;
}

static struct icon *by_damage(xcb_damage_damage_t d) {
    for (struct icon *ic = icons; ic; ic = ic->next) if (ic->damage == d) return ic;
    return NULL;
}

static void show(struct icon *ic);
static void hide(struct icon *ic);
static void schedule_capture(struct icon *ic, uint64_t usec);

static void read_names(struct icon *ic) {
    char *title = NULL, *klass = NULL, *s;
    int n = 0;
    xcb_atom_t type = XCB_NONE;
    if ((s = get_bytes(ic->client, atoms[A_NET_WM_NAME], atoms[A_UTF8_STRING], &n, NULL)) && n) title = to_utf8(s, n, false);
    free(s);
    if (!title) {
        if ((s = get_bytes(ic->client, XCB_ATOM_WM_NAME, XCB_GET_PROPERTY_TYPE_ANY, &n, &type)) && n)
            title = to_utf8(s, n, type != atoms[A_UTF8_STRING]);
        free(s);
    }
    /* WM_CLASS is "instance\0class\0"; the class names the app */
    if ((s = get_bytes(ic->client, XCB_ATOM_WM_CLASS, XCB_ATOM_STRING, &n, NULL))) {
        int first = (int)strnlen(s, (size_t)n);
        const char *k = first + 1 < n && s[first + 1] ? s + first + 1 : s;
        if (*k) klass = to_utf8(k, (int)strnlen(k, (size_t)(n - (k - s))), true);
        free(s);
    }

    char fallback[32];
    snprintf(fallback, sizeof fallback, "xembed-%x", ic->client);
    const char *id = klass ? klass : title ? title : fallback;
    const char *name = title ? title : klass ? klass : "";
    bool changed = !ic->title || strcmp(ic->title, name);
    if (!ic->id) ic->id = strdup(id); /* the panel remembers icons by it: keep it */
    free(ic->title);
    ic->title = strdup(name);
    free(title);
    free(klass);
    if (!ic->id || !ic->title) { say("out of memory"); exit(1); }
    if (changed && ic->bus) {
        sd_bus_emit_signal(ic->bus, ITEM_PATH, ITEM_IFACE, "NewTitle", "");
        sd_bus_emit_signal(ic->bus, ITEM_PATH, ITEM_IFACE, "NewToolTip", "");
    }
}

/* Map or unmap the app's window as its _XEMBED_INFO asks */
static void follow_xembed_info(struct icon *ic) {
    xcb_get_property_reply_t *r = xcb_get_property_reply(X,
        xcb_get_property(X, 0, ic->client, atoms[A_XEMBED_INFO], atoms[A_XEMBED_INFO], 0, 2), NULL);
    bool known = r && r->format == 32 && xcb_get_property_value_length(r) >= 8;
    uint32_t flags = known ? ((uint32_t *)xcb_get_property_value(r))[1] : XEMBED_MAPPED;
    free(r);
    if (flags & XEMBED_MAPPED) xcb_map_window(X, ic->client);
    else xcb_unmap_window(X, ic->client);
}

static void forget(struct icon *ic) {
    say("Tray icon removed: %s", ic->id ? ic->id : "?");
    hide(ic);
    for (struct icon **p = &icons; *p; p = &(*p)->next)
        if (*p == ic) { *p = ic->next; break; }
    if (ic->damage) xcb_damage_destroy(X, ic->damage);
    xcb_destroy_window(X, ic->inner); /* empty by now: the app's window has left it */
    if (ic->colormap) xcb_free_colormap(X, ic->colormap);
    sd_event_source_disable_unref(ic->capture_timer);
    free(ic->id);
    free(ic->title);
    free(ic->pixels);
    free(ic);
    if (!icons && holder_mapped) {
        xcb_unmap_window(X, holder);
        holder_mapped = false;
    }
}

/* Hand the app's window back (when this program stops) */
static void give_back(struct icon *ic) {
    hide(ic);
    xcb_unmap_window(X, ic->client);
    xcb_reparent_window(X, ic->client, root, 0, 0);
    if (have_xfixes) xcb_xfixes_change_save_set(X, XCB_XFIXES_SAVE_SET_MODE_DELETE, XCB_XFIXES_SAVE_SET_TARGET_ROOT,
                                                XCB_XFIXES_SAVE_SET_MAPPING_UNMAP, ic->client);
    else xcb_change_save_set(X, XCB_SET_MODE_DELETE, ic->client);
    forget(ic);
}

static void dock(xcb_window_t client) {
    if (by_client(client) || by_inner(client) || client == holder || client == manager) return;
    xcb_get_geometry_reply_t *g = xcb_get_geometry_reply(X, xcb_get_geometry(X, client), NULL);
    xcb_get_window_attributes_reply_t *a = xcb_get_window_attributes_reply(X, xcb_get_window_attributes(X, client), NULL);
    if (!g || !a || a->_class != XCB_WINDOW_CLASS_INPUT_OUTPUT) {
        debug("dock request for 0x%x, which is gone", client);
        free(g);
        free(a);
        return;
    }
    struct icon *ic = zalloc(sizeof *ic);
    ic->client = client;
    ic->depth = g->depth;
    ic->visual = a->visual;
    ic->width = g->width;
    ic->height = g->height;
    free(g);
    free(a);
    /* Clearly wrong sizes get a sensible one (Plasma: KeePass asks for 273
     * pixels; Chromium draws in the middle of whatever it gets), and so do
     * tiny ones (GTK starts at 1x1 and then draws the size it is given).
     * Others stay: Wine draws its icon in the middle at its own size */
    bool resize = ic->width < ICON_MIN || ic->height < ICON_MIN || ic->width > ICON_MAX || ic->height > ICON_MAX;
    if (resize) ic->width = ic->height = ICON_MAX;
    ic->sized = resize;

    /* Our window around it has its depth and visual: the app's background may
     * come from its parent, which then has to match */
    xcb_colormap_t cmap = screen->default_colormap;
    if (ic->visual == holder_visual) cmap = holder_colormap;
    else if (ic->visual != screen->root_visual) {
        cmap = ic->colormap = xcb_generate_id(X);
        xcb_create_colormap(X, XCB_COLORMAP_ALLOC_NONE, cmap, root, ic->visual);
    }
    ic->inner = xcb_generate_id(X);
    uint32_t values[] = { 0, 0, XCB_EVENT_MASK_SUBSTRUCTURE_REDIRECT | XCB_EVENT_MASK_SUBSTRUCTURE_NOTIFY, cmap };
    xcb_generic_error_t *err = xcb_request_check(X, xcb_create_window_checked(X, ic->depth, ic->inner, holder, 0, 0,
        ic->width, ic->height, 0, XCB_WINDOW_CLASS_INPUT_OUTPUT, ic->visual,
        XCB_CW_BACK_PIXEL | XCB_CW_BORDER_PIXEL | XCB_CW_EVENT_MASK | XCB_CW_COLORMAP, values));
    if (err) {
        say("Tray icon 0x%x: could not make a window for it (X error %d)", client, err->error_code);
        free(err);
        if (ic->colormap) xcb_free_colormap(X, ic->colormap);
        free(ic);
        return;
    }
    /* Drawn into a picture of its own, never onto the screen */
    xcb_composite_redirect_window(X, ic->inner, XCB_COMPOSITE_REDIRECT_MANUAL);
    uint32_t mask = XCB_EVENT_MASK_PROPERTY_CHANGE;
    xcb_change_window_attributes(X, client, XCB_CW_EVENT_MASK, &mask);
    /* If this program dies, the app gets its window back, hidden */
    if (have_xfixes) xcb_xfixes_change_save_set(X, XCB_XFIXES_SAVE_SET_MODE_INSERT, XCB_XFIXES_SAVE_SET_TARGET_ROOT,
                                                XCB_XFIXES_SAVE_SET_MAPPING_UNMAP, client);
    else xcb_change_save_set(X, XCB_SET_MODE_INSERT, client);
    err = xcb_request_check(X, xcb_reparent_window_checked(X, client, ic->inner, 0, 0));
    if (err) {
        debug("dock request for 0x%x, which went away", client);
        free(err);
        xcb_destroy_window(X, ic->inner);
        if (ic->colormap) xcb_free_colormap(X, ic->colormap);
        free(ic);
        return;
    }
    if (resize) {
        uint32_t size[] = { ic->width, ic->height };
        xcb_configure_window(X, client, XCB_CONFIG_WINDOW_WIDTH | XCB_CONFIG_WINDOW_HEIGHT, size);
    }
    xcb_map_window(X, ic->inner);
    if (!holder_mapped) {
        xcb_map_window(X, holder);
        holder_mapped = true;
    }
    ic->damage = xcb_generate_id(X);
    xcb_damage_create(X, ic->damage, ic->inner, XCB_DAMAGE_REPORT_LEVEL_NON_EMPTY);

    xcb_client_message_event_t ev = { .response_type = XCB_CLIENT_MESSAGE, .format = 32, .window = client, .type = atoms[A_XEMBED] };
    ev.data.data32[0] = XCB_CURRENT_TIME;
    ev.data.data32[1] = XEMBED_EMBEDDED_NOTIFY;
    ev.data.data32[3] = ic->inner;
    ev.data.data32[4] = 0; /* protocol version */
    xcb_send_event(X, 0, client, XCB_EVENT_MASK_NO_EVENT, (const char *)&ev);

    ic->next = icons;
    icons = ic;
    read_names(ic);
    follow_xembed_info(ic);
    say("Tray icon added: %s (%ux%u, depth %u)", ic->id, ic->width, ic->height, ic->depth);
    /* Some apps draw their first picture late, without saying so */
    schedule_capture(ic, 500 * MSEC);
}

/* Make holes where the background shows: the color in the corner, from the
 * edges inwards (as Plasma, for apps that can't draw see-through icons) */
static void clear_background(uint8_t *px, int w, int h) {
    int *todo = zalloc(sizeof(int) * (size_t)w * (size_t)h);
    int top = 0;
    uint32_t bg = (uint32_t)px[1] << 16 | (uint32_t)px[2] << 8 | px[3];
#define RGB(i) ((uint32_t)px[(i) * 4 + 1] << 16 | (uint32_t)px[(i) * 4 + 2] << 8 | px[(i) * 4 + 3])
#define TRY(i) do { int i_ = (i); if (px[i_ * 4] && RGB(i_) == bg) { px[i_ * 4] = 0; todo[top++] = i_; } } while (0)
    for (int x = 0; x < w; x++) { TRY(x); TRY((h - 1) * w + x); }
    for (int y = 0; y < h; y++) { TRY(y * w); TRY(y * w + w - 1); }
    while (top) {
        int i = todo[--top], x = i % w, y = i / w;
        if (x > 0) TRY(i - 1);
        if (x < w - 1) TRY(i + 1);
        if (y > 0) TRY(i - w);
        if (y < h - 1) TRY(i + w);
    }
#undef TRY
#undef RGB
    for (int i = 0; i < w * h; i++)
        if (!px[i * 4]) px[i * 4 + 1] = px[i * 4 + 2] = px[i * 4 + 3] = 0;
    free(todo);
}

static void capture(struct icon *ic) {
    if (!ic->mapped || !holder_mapped) return;
    int w = ic->width, h = ic->height;
    xcb_pixmap_t pm = xcb_generate_id(X);
    xcb_composite_name_window_pixmap(X, ic->inner, pm);
    xcb_get_image_reply_t *img = xcb_get_image_reply(X,
        xcb_get_image(X, XCB_IMAGE_FORMAT_Z_PIXMAP, pm, 0, 0, (uint16_t)w, (uint16_t)h, ~0u), NULL);
    xcb_free_pixmap(X, pm);
    if (!img) { debug("%s: no picture yet", ic->id); return; }
    xcb_visualtype_t *v = find_visual(ic->visual, NULL);
    size_t need = (size_t)w * (size_t)h * 4;
    if (!v || bits_per_pixel(img->depth) != 32 || (size_t)xcb_get_image_data_length(img) < need) {
        debug("%s: can't read pictures of depth %u", ic->id, img->depth);
        free(img);
        return;
    }
    const uint8_t *d = xcb_get_image_data(img);
    bool lsb = xcb_get_setup(X)->image_byte_order == XCB_IMAGE_ORDER_LSB_FIRST;
    uint32_t amask = img->depth == 32 ? ~(v->red_mask | v->green_mask | v->blue_mask) : 0;
    uint8_t *px = zalloc(need);
    for (int i = 0; i < w * h; i++, d += 4) {
        uint32_t p = lsb ? (uint32_t)d[0] | (uint32_t)d[1] << 8 | (uint32_t)d[2] << 16 | (uint32_t)d[3] << 24
                         : (uint32_t)d[0] << 24 | (uint32_t)d[1] << 16 | (uint32_t)d[2] << 8 | (uint32_t)d[3];
        unsigned r = channel(p, v->red_mask), g = channel(p, v->green_mask), b = channel(p, v->blue_mask);
        unsigned a = amask ? channel(p, amask) : 255;
        if (amask) { /* stored premultiplied; D-Bus wants it plain */
            if (!a) r = g = b = 0;
            else {
                r = r * 255 + a / 2 > a * 255 ? 255 : (r * 255 + a / 2) / a;
                g = g * 255 + a / 2 > a * 255 ? 255 : (g * 255 + a / 2) / a;
                b = b * 255 + a / 2 > a * 255 ? 255 : (b * 255 + a / 2) / a;
            }
        }
        px[i * 4] = (uint8_t)a;
        px[i * 4 + 1] = (uint8_t)r;
        px[i * 4 + 2] = (uint8_t)g;
        px[i * 4 + 3] = (uint8_t)b;
    }
    free(img);
    if (!amask) clear_background(px, w, h);

    bool seen = false;
    for (int i = 0; i < w * h && !seen; i++) seen = px[i * 4] != 0;
    if (!seen) { /* nothing drawn yet (or a passing blank frame): keep the last one */
        free(px);
        if (++ic->empty_tries < 10) schedule_capture(ic, 300 * MSEC);
        return;
    }
    ic->empty_tries = 0;
    if (ic->pixels && ic->pw == w && ic->ph == h && !memcmp(ic->pixels, px, need)) {
        free(px);
        show(ic);
        return;
    }
    free(ic->pixels);
    ic->pixels = px;
    ic->pw = w;
    ic->ph = h;
    debug("%s: new picture", ic->id);
    if (ic->bus) sd_bus_emit_signal(ic->bus, ITEM_PATH, ITEM_IFACE, "NewIcon", "");
    else show(ic);
}

static int on_capture(sd_event_source *s, uint64_t t, void *data) {
    (void)s; (void)t;
    capture(data);
    return 0;
}

/* Copy the picture after usec, unless that's already due sooner (so icons
 * that keep changing are copied at most every 100 ms) */
static void schedule_capture(struct icon *ic, uint64_t usec) {
    uint64_t due;
    if (armed(ic->capture_timer) && sd_event_source_get_time(ic->capture_timer, &due) >= 0 && due <= now() + usec) return;
    arm(&ic->capture_timer, usec, on_capture, ic);
}

/* ---------------------------------------------------------------- clicks */

static void stop_watching(void) {
    if (watching_root) {
        uint32_t none = 0;
        xcb_change_window_attributes(X, root, XCB_CW_EVENT_MASK, &none);
        watching_root = false;
    }
    n_menus = 0;
    park_pending = false;
}

static void park(void) {
    stop_watching();
    uint32_t values[] = { (uint32_t)PARK, (uint32_t)PARK, XCB_STACK_MODE_BELOW };
    xcb_configure_window(X, holder, XCB_CONFIG_WINDOW_X | XCB_CONFIG_WINDOW_Y | XCB_CONFIG_WINDOW_STACK_MODE, values);
    xcb_flush(X);
    debug("holder parked");
}

static int on_deactivate(sd_event_source *s, uint64_t t, void *data) {
    (void)s; (void)t; (void)data;
    holder_input(false);
    uint32_t below = XCB_STACK_MODE_BELOW;
    xcb_configure_window(X, holder, XCB_CONFIG_WINDOW_STACK_MODE, &below);
    xcb_flush(X);
    return 0;
}

/* Back off-screen, unless the app's menu is open: some apps place it again
 * from where their icon is */
static int on_park(sd_event_source *s, uint64_t t, void *data) {
    (void)s; (void)t; (void)data;
    if (n_menus) park_pending = true;
    else park();
    return 0;
}

/* Watch windows popping up (menus) for a while after a click */
static void watch_for_menus(void) {
    if (!watching_root) {
        uint32_t m = XCB_EVENT_MASK_SUBSTRUCTURE_NOTIFY;
        xcb_change_window_attributes(X, root, XCB_CW_EVENT_MASK, &m);
        watching_root = true;
    }
    n_menus = 0;
    park_pending = false;
    menu_deadline = now() + 2000 * MSEC;
}

static void menu_gone(xcb_window_t w) {
    for (int i = 0; i < n_menus; i++)
        if (menus[i] == w) { menus[i] = menus[--n_menus]; break; }
    if (park_pending && !n_menus) park();
}

/* The window inside the app's icon that takes plain button events, if any:
 * those get the click as events; apps that only listen another way (GTK 3)
 * get it through XTest, like a real click */
static xcb_window_t button_window(xcb_window_t w, int depth) {
    xcb_get_window_attributes_reply_t *a = xcb_get_window_attributes_reply(X, xcb_get_window_attributes(X, w), NULL);
    bool wants = a && (a->all_event_masks & XCB_EVENT_MASK_BUTTON_PRESS);
    free(a);
    if (wants) return w;
    if (depth >= 4) return XCB_NONE;
    xcb_query_tree_reply_t *t = xcb_query_tree_reply(X, xcb_query_tree(X, w), NULL);
    xcb_window_t found = XCB_NONE;
    if (t) {
        xcb_window_t *kids = xcb_query_tree_children(t);
        for (int i = 0; i < xcb_query_tree_children_length(t) && !found; i++) found = button_window(kids[i], depth + 1);
        free(t);
    }
    return found;
}

static void send_button(xcb_window_t target, int rx, int ry, int ex, int ey, int button, bool press) {
    xcb_button_press_event_t e;
    memset(&e, 0, sizeof e);
    e.response_type = press ? XCB_BUTTON_PRESS : XCB_BUTTON_RELEASE;
    e.detail = (xcb_button_t)button;
    e.time = XCB_CURRENT_TIME;
    e.root = root;
    e.event = target;
    e.root_x = (int16_t)rx;
    e.root_y = (int16_t)ry;
    e.event_x = (int16_t)ex;
    e.event_y = (int16_t)ey;
    e.state = !press && button <= 5 ? (uint16_t)(XCB_BUTTON_MASK_1 << (button - 1)) : 0;
    e.same_screen = 1;
    xcb_send_event(X, 0, target, press ? XCB_EVENT_MASK_BUTTON_PRESS : XCB_EVENT_MASK_BUTTON_RELEASE, (const char *)&e);
}

/* The point of a shaped icon (Wine's) nearest to where we'd click */
static void into_shape(xcb_window_t w, int *cx, int *cy) {
    if (!have_shape) return;
    xcb_shape_query_extents_reply_t *e = xcb_shape_query_extents_reply(X, xcb_shape_query_extents(X, w), NULL);
    bool shaped = e && e->bounding_shaped;
    free(e);
    if (!shaped) return;
    xcb_shape_get_rectangles_reply_t *r = xcb_shape_get_rectangles_reply(X,
        xcb_shape_get_rectangles(X, w, XCB_SHAPE_SK_BOUNDING), NULL);
    if (!r) return;
    xcb_rectangle_t *rect = xcb_shape_get_rectangles_rectangles(r);
    long best = -1;
    int bx = *cx, by = *cy;
    for (int i = 0; i < xcb_shape_get_rectangles_rectangles_length(r); i++) {
        if (!rect[i].width || !rect[i].height) continue;
        int px = *cx < rect[i].x ? rect[i].x : *cx >= rect[i].x + rect[i].width ? rect[i].x + rect[i].width - 1 : *cx;
        int py = *cy < rect[i].y ? rect[i].y : *cy >= rect[i].y + rect[i].height ? rect[i].y + rect[i].height - 1 : *cy;
        long dist = (long)(px - *cx) * (px - *cx) + (long)(py - *cy) * (py - *cy);
        if (best < 0 || dist < best) { best = dist; bx = px; by = py; }
    }
    free(r);
    *cx = bx;
    *cy = by;
}

/* Where to put the holder (*x, *y) and where in the icon to click (*cx, *cy),
 * all in X's coordinates. On the panel: the icon's top edge on the panel's,
 * so a menu that opens upwards (from the icon or from the pointer) sits just
 * above the panel instead of behind it. */
static void place(struct icon *ic, int passed_x, int passed_y, int *x, int *y, int *cx, int *cy) {
    int w = ic->width, h = ic->height, ax, ay;
    *cx = w / 2;
    *cy = h / 2;
    struct json *cur = hypr_json("cursorpos");
    bool have = cur && json_get(cur, "x") && json_get(cur, "y");
    double lx = json_num(json_get(cur, "x"), 0), ly = json_num(json_get(cur, "y"), 0);
    json_free(cur);
    if (have) {
        struct monitor hm[MAX_MONITORS], xm[MAX_MONITORS];
        int nh = hypr_monitors(hm), nx = x_monitors(xm);
        double top, bottom, aly = ly;
        bool lower;
        if (bar_at(lx, ly, hm, nh, &top, &bottom, &lower)) {
            *cx = 0;
            *cy = lower ? 0 : h - 1;
            aly = lower ? top : bottom;
        }
        layout_to_x(lx, aly, hm, nh, xm, nx, &ax, &ay);
    } else if (passed_x || passed_y) {
        ax = passed_x;
        ay = passed_y;
    } else {
        xcb_query_pointer_reply_t *p = xcb_query_pointer_reply(X, xcb_query_pointer(X, root), NULL);
        ax = p ? p->root_x : 0;
        ay = p ? p->root_y : 0;
        free(p);
    }
    into_shape(ic->client, cx, cy);
    *x = ax - *cx;
    *y = ay - *cy;
}

static void click(struct icon *ic, int button, int times, int passed_x, int passed_y) {
    if (!ic->mapped || !own_selection) return;
    int x, y, cx, cy;
    place(ic, passed_x, passed_y, &x, &y, &cx, &cy);

    /* This icon on top of the others, the holder at the click, taking input */
    uint32_t above = XCB_STACK_MODE_ABOVE;
    xcb_configure_window(X, ic->inner, XCB_CONFIG_WINDOW_STACK_MODE, &above);
    uint32_t values[] = { (uint32_t)x, (uint32_t)y, XCB_STACK_MODE_ABOVE };
    xcb_configure_window(X, holder, XCB_CONFIG_WINDOW_X | XCB_CONFIG_WINDOW_Y | XCB_CONFIG_WINDOW_STACK_MODE, values);
    holder_input(true);
    watch_for_menus();

    /* The pointer, as old apps see it, onto the icon (the real one is over
     * the panel, where X can't see it) */
    xcb_warp_pointer(X, XCB_NONE, ic->client, 0, 0, 0, 0, (int16_t)cx, (int16_t)cy);
    xcb_window_t target = button_window(ic->client, 0);
    debug("%s: button %d x%d at %d,%d (%s)", ic->id, button, times, x + cx, y + cy,
          target ? "as events" : have_xtest ? "through XTest" : "can't");
    if (target) {
        int ex = cx, ey = cy;
        if (target != ic->client) {
            xcb_translate_coordinates_reply_t *t = xcb_translate_coordinates_reply(X,
                xcb_translate_coordinates(X, ic->client, target, (int16_t)cx, (int16_t)cy), NULL);
            if (t) { ex = t->dst_x; ey = t->dst_y; }
            free(t);
        }
        for (int i = 0; i < times; i++) {
            send_button(target, x + cx, y + cy, ex, ey, button, true);
            send_button(target, x + cx, y + cy, ex, ey, button, false);
        }
    } else if (have_xtest) {
        /* XWayland loses the first fake event it gets (it first tries to pass
         * it on to the compositor): spend that on a move by nothing */
        static bool xtest_used;
        if (!xtest_used) xcb_test_fake_input(X, XCB_MOTION_NOTIFY, 1, XCB_CURRENT_TIME, XCB_NONE, 0, 0, 0);
        xtest_used = true;
        for (int i = 0; i < times; i++) {
            xcb_test_fake_input(X, XCB_BUTTON_PRESS, (uint8_t)button, XCB_CURRENT_TIME, XCB_NONE, 0, 0, 0);
            xcb_test_fake_input(X, XCB_BUTTON_RELEASE, (uint8_t)button, XCB_CURRENT_TIME, XCB_NONE, 0, 0, 0);
        }
    }
    xcb_flush(X);
    arm(&deactivate_timer, 300 * MSEC, on_deactivate, NULL);
    arm(&park_timer, 2000 * MSEC, on_park, NULL);
}

/* ---------------------------------------------------------------- D-Bus item */

static int append_no_pixmaps(sd_bus_message *reply) { return sd_bus_message_append(reply, "a(iiay)", 0); }

static int get_prop(sd_bus *bus, const char *path, const char *iface, const char *prop,
                    sd_bus_message *reply, void *data, sd_bus_error *error) {
    (void)bus; (void)path; (void)iface; (void)error;
    struct icon *ic = data;
    int r;
    if (!strcmp(prop, "Category")) return sd_bus_message_append(reply, "s", "ApplicationStatus");
    if (!strcmp(prop, "Id")) return sd_bus_message_append(reply, "s", ic->id);
    if (!strcmp(prop, "Title")) return sd_bus_message_append(reply, "s", ic->title);
    if (!strcmp(prop, "Status")) return sd_bus_message_append(reply, "s", "Active");
    if (!strcmp(prop, "ItemIsMenu")) return sd_bus_message_append(reply, "b", 0);
    if (!strcmp(prop, "Menu")) return sd_bus_message_append(reply, "o", "/NO_DBUSMENU");
    if (!strcmp(prop, "ToolTip")) return sd_bus_message_append(reply, "(sa(iiay)ss)", "", 0, ic->title, "");
    if (!strcmp(prop, "IconPixmap")) {
        if (!ic->pixels) return append_no_pixmaps(reply);
        if ((r = sd_bus_message_open_container(reply, 'a', "(iiay)")) < 0 ||
            (r = sd_bus_message_open_container(reply, 'r', "iiay")) < 0 ||
            (r = sd_bus_message_append(reply, "ii", ic->pw, ic->ph)) < 0 ||
            (r = sd_bus_message_append_array(reply, 'y', ic->pixels, (size_t)ic->pw * (size_t)ic->ph * 4)) < 0 ||
            (r = sd_bus_message_close_container(reply)) < 0)
            return r;
        return sd_bus_message_close_container(reply);
    }
    if (strstr(prop, "Pixmap")) return append_no_pixmaps(reply);
    return sd_bus_message_append(reply, "s", ""); /* the other names: none */
}

/* Activate is a left click. SecondaryActivate and ContextMenu are right
 * clicks: the panel sends right clicks on icons without a D-Bus menu as
 * SecondaryActivate, and these apps open their menu on the right button. */
static int on_click(sd_bus_message *m, void *data, sd_bus_error *error) {
    (void)error;
    int32_t x = 0, y = 0;
    int r = sd_bus_message_read(m, "ii", &x, &y);
    if (r < 0) return r;
    click(data, strcmp(sd_bus_message_get_member(m), "Activate") ? 3 : 1, 1, x, y);
    return sd_bus_reply_method_return(m, "");
}

/* Wheel steps of 120, as buttons 4 to 7; small steps (touchpads) add up */
static int on_scroll(sd_bus_message *m, void *data, sd_bus_error *error) {
    (void)error;
    struct icon *ic = data;
    int32_t delta = 0;
    const char *orientation = "";
    int r = sd_bus_message_read(m, "is", &delta, &orientation);
    if (r < 0) return r;
    bool horizontal = !strcasecmp(orientation, "horizontal");
    int *total = horizontal ? &ic->scroll_h : &ic->scroll_v;
    if ((*total > 0 && delta < 0) || (*total < 0 && delta > 0)) *total = 0;
    *total += delta;
    int steps = *total / 120;
    *total -= steps * 120;
    if (steps) {
        int button = horizontal ? (steps > 0 ? 6 : 7) : (steps > 0 ? 4 : 5);
        click(ic, button, abs(steps) > 10 ? 10 : abs(steps), 0, 0);
    }
    return sd_bus_reply_method_return(m, "");
}

static const sd_bus_vtable item_vtable[] = {
    SD_BUS_VTABLE_START(0),
    SD_BUS_PROPERTY("Category", "s", get_prop, 0, 0),
    SD_BUS_PROPERTY("Id", "s", get_prop, 0, 0),
    SD_BUS_PROPERTY("Title", "s", get_prop, 0, 0),
    SD_BUS_PROPERTY("Status", "s", get_prop, 0, 0),
    SD_BUS_PROPERTY("IconName", "s", get_prop, 0, 0),
    SD_BUS_PROPERTY("IconThemePath", "s", get_prop, 0, 0),
    SD_BUS_PROPERTY("IconPixmap", "a(iiay)", get_prop, 0, 0),
    SD_BUS_PROPERTY("OverlayIconName", "s", get_prop, 0, 0),
    SD_BUS_PROPERTY("OverlayIconPixmap", "a(iiay)", get_prop, 0, 0),
    SD_BUS_PROPERTY("AttentionIconName", "s", get_prop, 0, 0),
    SD_BUS_PROPERTY("AttentionIconPixmap", "a(iiay)", get_prop, 0, 0),
    SD_BUS_PROPERTY("AttentionMovieName", "s", get_prop, 0, 0),
    SD_BUS_PROPERTY("ToolTip", "(sa(iiay)ss)", get_prop, 0, 0),
    SD_BUS_PROPERTY("ItemIsMenu", "b", get_prop, 0, 0),
    SD_BUS_PROPERTY("Menu", "o", get_prop, 0, 0),
    SD_BUS_METHOD("Activate", "ii", "", on_click, 0),
    SD_BUS_METHOD("SecondaryActivate", "ii", "", on_click, 0),
    SD_BUS_METHOD("ContextMenu", "ii", "", on_click, 0),
    SD_BUS_METHOD("Scroll", "is", "", on_scroll, 0),
    SD_BUS_SIGNAL("NewTitle", "", 0),
    SD_BUS_SIGNAL("NewIcon", "", 0),
    SD_BUS_SIGNAL("NewAttentionIcon", "", 0),
    SD_BUS_SIGNAL("NewOverlayIcon", "", 0),
    SD_BUS_SIGNAL("NewToolTip", "", 0),
    SD_BUS_SIGNAL("NewStatus", "s", 0),
    SD_BUS_VTABLE_END
};

static int on_registered(sd_bus_message *m, void *data, sd_bus_error *error) {
    (void)error;
    struct icon *ic = data;
    if (sd_bus_message_is_method_error(m, NULL))
        debug("%s: the panel's tray isn't there yet (%s)", ic->id, sd_bus_message_get_error(m)->name);
    else
        debug("%s: in the panel", ic->id);
    return 0;
}

static void register_item(struct icon *ic) {
    const char *name = NULL;
    if (sd_bus_get_unique_name(ic->bus, &name) < 0) return;
    sd_bus_call_method_async(ic->bus, NULL, WATCHER, "/StatusNotifierWatcher", WATCHER,
                             "RegisterStatusNotifierItem", on_registered, ic, "s", name);
}

/* Each icon gets a D-Bus connection of its own: the panel notices an icon
 * going away when its connection does (as Plasma's proxy does) */
static void show(struct icon *ic) {
    if (ic->bus || !ic->mapped || !ic->pixels || !own_selection) return;
    sd_bus *bus = NULL;
    int r = sd_bus_open_user(&bus);
    if (r >= 0) r = sd_bus_add_object_vtable(bus, &ic->slot, ITEM_PATH, ITEM_IFACE, item_vtable, ic);
    if (r >= 0) r = sd_bus_attach_event(bus, loop, SD_EVENT_PRIORITY_NORMAL);
    if (r < 0) {
        say("%s: could not connect to D-Bus: %s", ic->id, strerror(-r));
        ic->slot = sd_bus_slot_unref(ic->slot);
        sd_bus_flush_close_unref(bus);
        return;
    }
    ic->bus = bus;
    register_item(ic);
}

static void hide(struct icon *ic) {
    if (!ic->bus) return;
    ic->slot = sd_bus_slot_unref(ic->slot);
    ic->bus = sd_bus_flush_close_unref(ic->bus);
}

/* The panel's tray (re)started: it needs telling about the icons again */
static int on_watcher(sd_bus_message *m, void *data, sd_bus_error *error) {
    (void)data; (void)error;
    const char *name, *old_owner, *new_owner;
    if (sd_bus_message_read(m, "sss", &name, &old_owner, &new_owner) < 0 || !*new_owner) return 0;
    for (struct icon *ic = icons; ic; ic = ic->next)
        if (ic->bus) register_item(ic);
    return 0;
}

/* ---------------------------------------------------------------- the tray selection */

/* The X server's time now (to own a selection properly, per ICCCM) */
static void handle_event(xcb_generic_event_t *ev);
static xcb_timestamp_t server_time(void) {
    xcb_change_property(X, XCB_PROP_MODE_APPEND, manager, atoms[A_STAMP], XCB_ATOM_STRING, 8, 0, "");
    xcb_flush(X);
    xcb_generic_event_t *ev;
    while ((ev = xcb_wait_for_event(X))) {
        xcb_property_notify_event_t *p = (void *)ev;
        if ((ev->response_type & 0x7f) == XCB_PROPERTY_NOTIFY && p->window == manager && p->atom == atoms[A_STAMP]) {
            xcb_timestamp_t t = p->time;
            free(ev);
            return t;
        }
        handle_event(ev);
        free(ev);
    }
    return XCB_CURRENT_TIME;
}

static xcb_window_t selection_owner(void) {
    xcb_get_selection_owner_reply_t *r = xcb_get_selection_owner_reply(X, xcb_get_selection_owner(X, atoms[A_TRAY]), NULL);
    xcb_window_t owner = r ? r->owner : XCB_NONE;
    free(r);
    return owner;
}

static void take_selection(void) {
    static bool busy;
    if (own_selection || busy) return;
    xcb_window_t owner = selection_owner();
    if (owner != XCB_NONE && owner != manager) {
        say("Another tray has older apps' icons (window 0x%x); waiting for it to stop", owner);
        return;
    }
    busy = true;
    selection_time = server_time();
    busy = false;
    xcb_set_selection_owner(X, manager, atoms[A_TRAY], selection_time);
    if (selection_owner() != manager) {
        say("Could not become the tray for older apps");
        return;
    }
    own_selection = true;
    /* Tell apps waiting for a tray */
    xcb_client_message_event_t ev = { .response_type = XCB_CLIENT_MESSAGE, .format = 32, .window = root, .type = atoms[A_MANAGER] };
    ev.data.data32[0] = selection_time;
    ev.data.data32[1] = atoms[A_TRAY];
    ev.data.data32[2] = manager;
    xcb_send_event(X, 0, root, XCB_EVENT_MASK_STRUCTURE_NOTIFY, (const char *)&ev);
    xcb_flush(X);
    say("Ready for older apps' tray icons");
    for (struct icon *ic = icons; ic; ic = ic->next) show(ic);
}

/* ---------------------------------------------------------------- X events */

/* The app asks to move or resize its window. It stays at the top left of
 * ours, and keeps the size we picked if we did (GTK takes the size it's
 * given, then asks for a smaller one); other sizes stay between the smallest
 * and biggest kept. Unchanged, it's told so, as a window manager does: some
 * apps (GTK) stop drawing until they hear back. */
static uint16_t clamp_size(uint16_t v) { return v < ICON_MIN ? ICON_MIN : v > ICON_MAX ? ICON_MAX : v; }

static void on_configure_request(xcb_configure_request_event_t *e) {
    struct icon *ic = by_inner(e->parent);
    if (!ic || ic->client != e->window) return;
    uint16_t w = ic->width, h = ic->height;
    if (!ic->sized && (e->value_mask & XCB_CONFIG_WINDOW_WIDTH)) w = clamp_size(e->width);
    if (!ic->sized && (e->value_mask & XCB_CONFIG_WINDOW_HEIGHT)) h = clamp_size(e->height);
    uint32_t values[] = { 0, 0, w, h, 0 };
    xcb_configure_window(X, ic->client, XCB_CONFIG_WINDOW_X | XCB_CONFIG_WINDOW_Y | XCB_CONFIG_WINDOW_WIDTH |
                         XCB_CONFIG_WINDOW_HEIGHT | XCB_CONFIG_WINDOW_BORDER_WIDTH, values);
    if (w != ic->width || h != ic->height) {
        uint32_t size[] = { w, h };
        xcb_configure_window(X, ic->inner, XCB_CONFIG_WINDOW_WIDTH | XCB_CONFIG_WINDOW_HEIGHT, size);
        ic->width = w;
        ic->height = h;
        schedule_capture(ic, 100 * MSEC);
        return;
    }
    xcb_translate_coordinates_reply_t *t = xcb_translate_coordinates_reply(X,
        xcb_translate_coordinates(X, ic->client, root, 0, 0), NULL);
    xcb_configure_notify_event_t ev = {
        .response_type = XCB_CONFIGURE_NOTIFY, .event = ic->client, .window = ic->client,
        .x = t ? t->dst_x : 0, .y = t ? t->dst_y : 0, .width = w, .height = h };
    free(t);
    xcb_send_event(X, 0, ic->client, XCB_EVENT_MASK_STRUCTURE_NOTIFY, (const char *)&ev);
}

static void handle_event(xcb_generic_event_t *ev) {
    uint8_t type = ev->response_type & 0x7f;
    struct icon *ic;
    switch (type) {
    case 0: {
        xcb_generic_error_t *e = (void *)ev;
        debug("X error %u (request %u.%u) on 0x%x", e->error_code, e->major_code, e->minor_code, e->resource_id);
        return;
    }
    case XCB_CLIENT_MESSAGE: {
        xcb_client_message_event_t *e = (void *)ev;
        if (e->window == manager && e->type == atoms[A_OPCODE] && e->format == 32 &&
            e->data.data32[1] == TRAY_REQUEST_DOCK && own_selection)
            dock(e->data.data32[2]);
        return; /* balloon messages, and asking the holder to close: ignored */
    }
    case XCB_SELECTION_CLEAR: {
        xcb_selection_clear_event_t *e = (void *)ev;
        if (e->selection != atoms[A_TRAY] || !own_selection) return;
        /* Another tray took over: the apps move their icons to it */
        say("Another tray took over older apps' icons");
        own_selection = false;
        for (ic = icons; ic; ic = ic->next) hide(ic);
        return;
    }
    case XCB_PROPERTY_NOTIFY: {
        xcb_property_notify_event_t *e = (void *)ev;
        if (!(ic = by_client(e->window))) return;
        if (e->atom == atoms[A_XEMBED_INFO]) follow_xembed_info(ic);
        else if (e->atom == XCB_ATOM_WM_NAME || e->atom == atoms[A_NET_WM_NAME] || e->atom == XCB_ATOM_WM_CLASS) read_names(ic);
        return;
    }
    case XCB_CONFIGURE_REQUEST:
        on_configure_request((void *)ev);
        return;
    case XCB_MAP_REQUEST: {
        xcb_map_request_event_t *e = (void *)ev;
        if ((ic = by_inner(e->parent)) && ic->client == e->window) xcb_map_window(X, e->window);
        return;
    }
    case XCB_MAP_NOTIFY: {
        xcb_map_notify_event_t *e = (void *)ev;
        if (e->event == root) {
            if (watching_root && e->override_redirect && e->window != holder && now() < menu_deadline && n_menus < MAX_MENUS)
                menus[n_menus++] = e->window;
        } else if ((ic = by_inner(e->event)) && ic->client == e->window) {
            ic->mapped = true;
            schedule_capture(ic, 50 * MSEC);
        }
        return;
    }
    case XCB_UNMAP_NOTIFY: {
        xcb_unmap_notify_event_t *e = (void *)ev;
        if (e->event == root) menu_gone(e->window);
        else if ((ic = by_inner(e->event)) && ic->client == e->window) {
            ic->mapped = false;
            hide(ic);
        }
        return;
    }
    case XCB_DESTROY_NOTIFY: {
        xcb_destroy_notify_event_t *e = (void *)ev;
        if (e->event == root) menu_gone(e->window);
        else if ((ic = by_inner(e->event)) && ic->client == e->window) forget(ic);
        return;
    }
    case XCB_REPARENT_NOTIFY: {
        xcb_reparent_notify_event_t *e = (void *)ev;
        if (e->event != root && (ic = by_inner(e->event)) && ic->client == e->window && e->parent != ic->inner) forget(ic);
        return;
    }
    }
    if (damage_event && type == damage_event + XCB_DAMAGE_NOTIFY) {
        xcb_damage_notify_event_t *e = (void *)ev;
        xcb_damage_subtract(X, e->damage, XCB_NONE, XCB_NONE);
        if ((ic = by_damage(e->damage))) schedule_capture(ic, 100 * MSEC);
    } else if (xfixes_event && type == xfixes_event + XCB_XFIXES_SELECTION_NOTIFY) {
        xcb_xfixes_selection_notify_event_t *e = (void *)ev;
        /* The other tray stopped: take over */
        if (e->selection == atoms[A_TRAY] && !own_selection &&
            (e->subtype != XCB_XFIXES_SELECTION_EVENT_SET_SELECTION_OWNER || e->owner == XCB_NONE))
            take_selection();
    }
}

static void drain(void) {
    xcb_generic_event_t *ev;
    while ((ev = xcb_poll_for_queued_event(X))) {
        handle_event(ev);
        free(ev);
    }
}

static int on_x_prepare(sd_event_source *s, void *data) {
    (void)s; (void)data;
    drain();
    xcb_flush(X);
    if (xcb_connection_has_error(X)) sd_event_exit(loop, 1);
    return 0;
}

static int on_x(sd_event_source *s, int fd, uint32_t revents, void *data) {
    (void)s; (void)fd; (void)revents; (void)data;
    xcb_generic_event_t *ev;
    while ((ev = xcb_poll_for_event(X))) {
        handle_event(ev);
        free(ev);
    }
    if (xcb_connection_has_error(X)) {
        say("Lost the connection to X");
        sd_event_exit(loop, 1);
    }
    return 0;
}

static int on_signal(sd_event_source *s, const struct signalfd_siginfo *si, void *data) {
    (void)s; (void)si; (void)data;
    sd_event_exit(loop, 0);
    return 0;
}

/* ---------------------------------------------------------------- start */

static bool extension(xcb_extension_t *ext, uint8_t *first_event) {
    const xcb_query_extension_reply_t *r = xcb_get_extension_data(X, ext);
    if (!r || !r->present) return false;
    if (first_event) *first_event = r->first_event;
    return true;
}

static bool setup_extensions(void) {
    uint8_t ignored;
    if (!extension(&xcb_composite_id, NULL) || !extension(&xcb_damage_id, &damage_event)) {
        say("The X server lacks the Composite or Damage extension");
        return false;
    }
    xcb_composite_query_version_reply_t *c = xcb_composite_query_version_reply(X, xcb_composite_query_version(X, 0, 4), NULL);
    bool composite_ok = c && (c->major_version > 0 || c->minor_version >= 2);
    free(c);
    free(xcb_damage_query_version_reply(X, xcb_damage_query_version(X, 1, 1), NULL));
    if (!composite_ok) {
        say("The X server's Composite extension is too old");
        return false;
    }
    if ((have_xfixes = extension(&xcb_xfixes_id, &xfixes_event)))
        free(xcb_xfixes_query_version_reply(X, xcb_xfixes_query_version(X, 5, 0), NULL));
    else xfixes_event = 0;
    if ((have_shape = extension(&xcb_shape_id, &ignored))) {
        xcb_shape_query_version_reply_t *s = xcb_shape_query_version_reply(X, xcb_shape_query_version(X), NULL);
        have_shape = s && (s->major_version > 1 || s->minor_version >= 1);
        free(s);
    }
    if ((have_xtest = extension(&xcb_test_id, NULL)))
        free(xcb_test_get_version_reply(X, xcb_test_get_version(X, 2, 2), NULL));
    if ((have_randr = extension(&xcb_randr_id, NULL))) {
        xcb_randr_query_version_reply_t *v = xcb_randr_query_version_reply(X, xcb_randr_query_version(X, 1, 5), NULL);
        have_randr = v && (v->major_version > 1 || v->minor_version >= 5);
        free(v);
    }
    return true;
}

static void make_windows(void) {
    /* A see-through visual: the holder never shows, and apps may draw
     * see-through icons */
    holder_depth = screen->root_depth;
    holder_visual = screen->root_visual;
    holder_colormap = screen->default_colormap;
    for (xcb_depth_iterator_t d = xcb_screen_allowed_depths_iterator(screen); d.rem; xcb_depth_next(&d)) {
        if (d.data->depth != 32) continue;
        for (xcb_visualtype_iterator_t v = xcb_depth_visuals_iterator(d.data); v.rem; xcb_visualtype_next(&v)) {
            if (v.data->_class != XCB_VISUAL_CLASS_TRUE_COLOR) continue;
            holder_depth = 32;
            holder_visual = v.data->visual_id;
            holder_colormap = xcb_generate_id(X);
            xcb_create_colormap(X, XCB_COLORMAP_ALLOC_NONE, holder_colormap, root, holder_visual);
            break;
        }
        if (holder_depth == 32) break;
    }

    holder = xcb_generate_id(X);
    uint32_t values[] = { 0, 0, 1, holder_colormap };
    xcb_create_window(X, holder_depth, holder, root, PARK, PARK, ICON_MAX, ICON_MAX, 0, XCB_WINDOW_CLASS_INPUT_OUTPUT,
                      holder_visual, XCB_CW_BACK_PIXEL | XCB_CW_BORDER_PIXEL | XCB_CW_OVERRIDE_REDIRECT | XCB_CW_COLORMAP, values);
    set_text(holder, XCB_ATOM_WM_NAME, XCB_ATOM_STRING, HELPER, strlen(HELPER));
    set_text(holder, atoms[A_NET_WM_NAME], atoms[A_UTF8_STRING], HELPER, strlen(HELPER));
    set_text(holder, XCB_ATOM_WM_CLASS, XCB_ATOM_STRING, HELPER "\0" HELPER, 2 * strlen(HELPER) + 2);
    /* Not a window to focus, and one to ask to close rather than kill */
    xcb_change_property(X, XCB_PROP_MODE_REPLACE, holder, atoms[A_WINDOW_TYPE], XCB_ATOM_ATOM, 32, 1, &atoms[A_WINDOW_TYPE_UTILITY]);
    xcb_change_property(X, XCB_PROP_MODE_REPLACE, holder, atoms[A_WM_PROTOCOLS], XCB_ATOM_ATOM, 32, 1, &atoms[A_WM_DELETE_WINDOW]);
    uint32_t pid = (uint32_t)getpid();
    xcb_change_property(X, XCB_PROP_MODE_REPLACE, holder, atoms[A_NET_WM_PID], XCB_ATOM_CARDINAL, 32, 1, &pid);
    holder_input(false);

    manager = xcb_generate_id(X);
    uint32_t mvalues[] = { 1, XCB_EVENT_MASK_PROPERTY_CHANGE };
    xcb_create_window(X, XCB_COPY_FROM_PARENT, manager, root, -1, -1, 1, 1, 0, XCB_WINDOW_CLASS_INPUT_ONLY,
                      XCB_COPY_FROM_PARENT, XCB_CW_OVERRIDE_REDIRECT | XCB_CW_EVENT_MASK, mvalues);
    set_text(manager, XCB_ATOM_WM_NAME, XCB_ATOM_STRING, HELPER, strlen(HELPER));
    uint32_t horizontal = 0;
    xcb_change_property(X, XCB_PROP_MODE_REPLACE, manager, atoms[A_ORIENTATION], XCB_ATOM_CARDINAL, 32, 1, &horizontal);
    xcb_change_property(X, XCB_PROP_MODE_REPLACE, manager, atoms[A_VISUAL], XCB_ATOM_VISUALID, 32, 1, &holder_visual);
    if (have_xfixes)
        xcb_xfixes_select_selection_input(X, manager, atoms[A_TRAY],
            XCB_XFIXES_SELECTION_EVENT_MASK_SET_SELECTION_OWNER | XCB_XFIXES_SELECTION_EVENT_MASK_SELECTION_WINDOW_DESTROY |
            XCB_XFIXES_SELECTION_EVENT_MASK_SELECTION_CLIENT_CLOSE);
}

int main(int argc, char **argv) {
    verbose = (argc > 1 && !strcmp(argv[1], "-v")) || getenv("KIRKSHELL_TRAY_DEBUG");
    signal(SIGPIPE, SIG_IGN);
    setvbuf(stderr, NULL, _IOLBF, 0);

    int screen_number = 0;
    X = xcb_connect(NULL, &screen_number);
    if (xcb_connection_has_error(X)) {
        say("Could not connect to X (DISPLAY=%s)", getenv("DISPLAY") ? getenv("DISPLAY") : "");
        return 1;
    }
    xcb_screen_iterator_t it = xcb_setup_roots_iterator(xcb_get_setup(X));
    for (int i = 0; i < screen_number && it.rem; i++) xcb_screen_next(&it);
    screen = it.data;
    root = screen->root;
    if (!setup_extensions()) return 1;

    char tray_name[32];
    snprintf(tray_name, sizeof tray_name, "_NET_SYSTEM_TRAY_S%d", screen_number);
    atom_names[A_TRAY] = tray_name;
    xcb_intern_atom_cookie_t cookies[A_COUNT];
    for (int i = 0; i < A_COUNT; i++)
        cookies[i] = xcb_intern_atom(X, 0, (uint16_t)strlen(atom_names[i]), atom_names[i]);
    for (int i = 0; i < A_COUNT; i++) {
        xcb_intern_atom_reply_t *r = xcb_intern_atom_reply(X, cookies[i], NULL);
        atoms[i] = r ? r->atom : XCB_NONE;
        free(r);
        if (!atoms[i]) { say("Could not set up X atoms"); return 1; }
    }
    make_windows();

    int r = sd_event_default(&loop);
    if (r >= 0) r = sd_bus_open_user(&main_bus);
    if (r >= 0) r = sd_bus_attach_event(main_bus, loop, SD_EVENT_PRIORITY_NORMAL);
    if (r >= 0) r = sd_bus_add_match(main_bus, NULL,
        "type='signal',sender='org.freedesktop.DBus',path='/org/freedesktop/DBus',"
        "interface='org.freedesktop.DBus',member='NameOwnerChanged',arg0='" WATCHER "'", on_watcher, NULL);
    if (r < 0) {
        say("Could not connect to D-Bus: %s", strerror(-r));
        return 1;
    }
    sigset_t signals;
    sigemptyset(&signals);
    sigaddset(&signals, SIGTERM);
    sigaddset(&signals, SIGINT);
    sigprocmask(SIG_BLOCK, &signals, NULL);
    sd_event_source *x_source = NULL;
    if (sd_event_add_signal(loop, NULL, SIGTERM, on_signal, NULL) < 0 ||
        sd_event_add_signal(loop, NULL, SIGINT, on_signal, NULL) < 0 ||
        sd_event_add_io(loop, &x_source, xcb_get_file_descriptor(X), EPOLLIN, on_x, NULL) < 0 ||
        sd_event_source_set_prepare(x_source, on_x_prepare) < 0) {
        say("Could not set up the event loop");
        return 1;
    }

    take_selection();
    r = sd_event_loop(loop);

    /* Give the apps their windows back, then stop being the tray */
    while (icons) give_back(icons);
    if (own_selection) xcb_set_selection_owner(X, XCB_NONE, atoms[A_TRAY], selection_time);
    xcb_destroy_window(X, manager);
    xcb_destroy_window(X, holder);
    /* Wait until X has done all that: it may drop what a client sent just
     * before hanging up */
    free(xcb_get_input_focus_reply(X, xcb_get_input_focus(X), NULL));
    xcb_disconnect(X);
    sd_bus_flush_close_unref(main_bus);
    return r < 0 ? 1 : r;
}
