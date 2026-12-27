// Lets apps minimize and maximize themselves, maximized windows come back to
// their own size when you drag them away, and apps that draw their own title
// bar get no second one, as on Plasma.
//
// Minimize: Hyprland 0.57 ignores the request an app sends when you click the
// minimize button it draws itself (Firefox, Chrome, GNOME apps and others
// that have no Kirkshell title bar). This plugin passes that request on as
// Hyprland's "window.minimize" event, which Kirkshell's settings (hypr/
// kirkshell/session.lua) turn into a minimize, as for a click on the panel.
//
// Hyprland also tells apps what it can do for a window (xdg-shell's
// wm_capabilities), and minimizing isn't on its list. GNOME-style apps
// (GTK 4) dim their minimize button then, and Chrome versions after 159
// ignore a click on theirs. So this plugin sends a list with minimizing on
// it: as the app makes a window, before it draws it, and to the apps that
// are open as the plugin is loaded.
//
// Maximize: Kirkshell maximizes floating windows itself (hypr/kirkshell/
// windows.lua), so they stay normal windows that others can go above, and
// tells Hyprland to leave apps' own maximize requests alone. This plugin
// passes those requests on to kirkshell.app_maximize(), also the one an app
// makes before its window is open (Hyprland drops that). It gives Kirkshell
// hl.plugin.kirkshell.set_maximized(), which tells an app whether it is
// maximized, so its own button shows the right state.
//
// Hyprland on its own tells every Wayland app that it is maximized, always,
// and apps believe it: KDE's keep that as they close, in place of the size of
// their window, and open small or at their first size the next time. But some
// have to hear it. Hyprland 0.57 draws all of a window's picture from the
// window's corner, and leaves out where the app says its window is inside
// that picture (xdg-shell's window geometry). Chrome, Firefox and GTK apps
// leave room round a window that isn't maximized for a shadow (Chrome:
// 10 px), which then shows as a gap inside the border at the top and left,
// and the window is cut off at the right and bottom. An app draws its first
// picture before it hears anything, so that shows what it does: one that
// leaves room always hears it is maximized, and the others hear what is so.
// (GTK apps leave none yet if they ask to be maximized before their window is
// open, so one that asks then and draws its own title bar counts as leaving
// room too.)
//
// The maximize button of an app that leaves room always shows "restore", and
// asking to restore only means it was clicked: that is passed on as nil
// (maximize the window, or make it smaller again). Asking to be maximized is
// passed on as true. As it opens, though, it asks for that because it always
// was when it last closed: that is nil too, and Kirkshell gives the window
// the size it had. (hl.plugin.kirkshell.leaves_room() tells which these are.)
//
// After one click on that button Chrome's would do nothing any more: Chrome
// remembers it was maximized before it was restored, and asks for that,
// which it is, until it hears it isn't maximized. So after a click this
// plugin tells such an app it isn't maximized and, straight after that, it
// is: both go out together (see remindMaximized()), so the app takes both in
// before it draws again.
//
// Dragging: a window Kirkshell maximized has the tag "kirkshell-maximized",
// and its size from before in the tag "kirkshell-maximized:dx,dy,w,h,..."
// (see windows.lua). When a drag of it starts, it goes back to that size
// under the pointer and loses both tags; a drag of its edge (a resize) just
// makes it a normal window again.
//
// Size limits: hl.plugin.kirkshell.size_limits() gives the smallest and
// biggest size an app lets its window have, so Kirkshell doesn't stretch a
// window past what the app allows.
//
// Windows open before the rule: Hyprland only reads window rules as a window
// opens, so hl.plugin.kirkshell.take_maximize_requests() leaves the requests
// of windows already open to Kirkshell too (once the plugin is loaded, at
// login or after an update). hl.plugin.kirkshell.managed() tells Kirkshell
// whether Hyprland places and sizes a window, which X11 menus, tooltips and
// overlays do themselves.
//
// Updates: the file is named after its source, so after an update Hyprland
// unloads this one and loads the new one as it reloads its settings. Every
// listener goes in PLUGIN_EXIT.
//
// It works for Wayland and X11 (XWayland) apps alike: both kinds of window
// report their requests through their backend's stateRequest signal.
//
// Title bars: Hyprland tells every app that it draws the window's title bar,
// whatever the app asked for, and doesn't keep track of what it asked. Plasma
// and GNOME go by what the app asks for, and so does this plugin:
// - xdg-decoration (Chrome, Qt and KDE apps, most others): "client side"
//   means the app draws its own. It is told it may (Hyprland says no), as
//   newer Chrome versions go by the answer and would draw none.
// - KDE's server-decoration (GTK apps, Firefox): "client" means the app draws
//   its own. (GTK asks again if the answer differs; it is left to Hyprland.)
// - Neither (GTK 4 with its own title bar, Qt windows without a frame): the
//   app draws all of its window, as on GNOME.
// - X11 apps: no decorations in _MOTIF_WM_HINTS (read here, as Hyprland
//   doesn't), or a window Hyprland gives no border (splash screens, menus).
// A window that goes without Kirkshell's title bar gets the tag
// "kirkshell-no-title-bar" (a window rule in windows.lua hides the title
// bar). "kirkshell-own-title-bar" says the same before the exceptions made in
// Kirkshell Settings, which hl.plugin.kirkshell.title_bars() passes on, so
// the panel's menu knows what "Show Title Bar" changes. The tags are set as a
// window opens, before the title bar plugin draws it, and again when an app
// changes its mind. (Hyprland only reapplies the rules that match a property
// that changed, and of a plugin's rules the last one wins: rules on the
// class, the title and the tag for the same thing go wrong, so the plugin
// works out all of it and one rule reads the tag.)
//
// Built by bin/kirkshell-titlebars for the Hyprland installed, like the
// title bars.

#define WLR_USE_UNSTABLE

#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowBackend.hpp>
#include <hyprland/src/desktop/view/window/WindowFullscreenPolicy.hpp>
#include <hyprland/src/desktop/rule/windowRule/WindowRuleApplicator.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/config/shared/actions/ConfigActions.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/layout/supplementary/DragController.hpp>
#include <hyprland/src/layout/target/Target.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/protocols/ServerDecorationKDE.hpp>
#include <hyprland/src/protocols/XDGDecoration.hpp>
#include <hyprland/src/protocols/XDGShell.hpp>
#include <hyprland/src/protocols/core/Compositor.hpp>
#include <hyprland/src/desktop/rule/matchEngine/RegexMatchEngine.hpp>

#include <lua.hpp>
#include <xcb/xcb.h>

#include <algorithm>
#include <cctype>
#include <charconv>
#include <cmath>
#include <cstdint>
#include <cstdlib>
#include <format>
#include <memory>
#include <optional>
#include <stdexcept>
#include <string>
#include <string_view>
#include <unordered_map>
#include <vector>

static HANDLE PHANDLE = nullptr;

static const std::string MAXIMIZED_TAG = "kirkshell-maximized";
static const std::string RECORD_PREFIX = "kirkshell-maximized:";

static std::string addressOf(const PHLWINDOW& w) {
    return std::format("0x{:x}", reinterpret_cast<uintptr_t>(w.get()));
}

// Kirkshell's Lua (hypr/kirkshell/*.lua) does the rest, as for a click on its
// title bar buttons
static void askKirkshell(const PHLWINDOW& w, std::optional<bool> want, bool initial) {
    const std::string WANT = want.has_value() ? (*want ? "true" : "false") : "nil";
    HyprlandAPI::invokeHyprctlCommand("dispatch", std::format("kirkshell.app_maximize('{}', {}, {})", addressOf(w), WANT, initial ? "true" : "false"));
}

// Is Hyprland told to leave this window's maximize requests alone (Kirkshell's
// window rule)? Only then are they passed on.
static bool maximizeLeftToKirkshell(const PHLWINDOW& w) {
    return w->fullscreenPolicy().requestSuppression().maximize;
}

// A Wayland window's xdg-shell toplevel (nothing for an X11 window)
static SP<CXDGToplevelResource> xdgToplevel(const PHLWINDOW& w) {
    if (!w || w->backend().isX11())
        return nullptr;
    const auto SURFACE = w->backend().surface();
    if (!SURFACE || !SURFACE->m_role || SURFACE->m_role->role() != SURFACE_ROLE_XDG_SHELL)
        return nullptr;
    const auto XDG = reinterpretPointerCast<CXDGSurfaceRole>(SURFACE->m_role)->m_xdgSurface.lock();
    return XDG ? XDG->m_toplevel.lock() : nullptr;
}

// The windows listened to
struct SWatched {
    PHLWINDOWREF        window;
    CHyprSignalListener listener;
    bool                leavesRoom = false; // for a shadow, so it always hears it is maximized (see the top)
};
static std::vector<SWatched> g_watched;

static SWatched* watched(const PHLWINDOW& w) {
    for (auto& x : g_watched) {
        if (w && x.window.lock() == w)
            return &x;
    }
    return nullptr;
}

// Tell an app whether it is maximized
static void tellMaximized(const PHLWINDOW& w, bool on) {
    if (!w)
        return;
    if (w->backend().isX11())
        w->backend().setMaximized(on);
    else if (const auto TOPLEVEL = xdgToplevel(w); TOPLEVEL) {
        const auto* WATCHED = watched(w);
        TOPLEVEL->setMaximized(on || !WATCHED || WATCHED->leavesRoom);
    }
}

// Does the app leave room round its window for a shadow, in what it drew
// last? Its window then starts inside its picture.
static bool drawnWithRoom(const SP<CXDGToplevelResource>& toplevel) {
    const auto OWNER = toplevel->m_owner.lock();
    return OWNER && (OWNER->m_current.geometry.x > 0 || OWNER->m_current.geometry.y > 0);
}

static bool drawsOwnWayland(const PHLWINDOW& w, bool open);

// A Wayland window opens: its first picture tells what the app has to hear.
// (Hyprland has told it that it is maximized, but only sends that once it is
// done here.) "asked": to be maximized, before it was open.
static void tellAsItOpens(const PHLWINDOW& w, bool asked) {
    auto* const WATCHED  = watched(w);
    const auto  TOPLEVEL = xdgToplevel(w);
    if (!WATCHED || !TOPLEVEL)
        return;
    WATCHED->leavesRoom = WATCHED->leavesRoom || drawnWithRoom(TOPLEVEL) || (asked && drawsOwnWayland(w, true));
    tellMaximized(w, false);
}

// An open Wayland window was drawn again: with room round it now, after all?
static void lookForRoom(const PHLWINDOW& w) {
    auto* const WATCHED  = watched(w);
    const auto  TOPLEVEL = xdgToplevel(w);
    if (!WATCHED || WATCHED->leavesRoom || !TOPLEVEL || !drawnWithRoom(TOPLEVEL))
        return;
    WATCHED->leavesRoom = true;
    TOPLEVEL->setMaximized(true);
}

// Reminders still to go out (taken back if the plugin is unloaded first)
static std::vector<uint64_t> g_reminders;

// Tell an app that leaves room that it isn't maximized and then that it is, so
// Chrome forgets that it was maximized before (see the top). Hyprland sends what it
// has to tell an app once it is done with what it is doing, in turn: first
// "not maximized" (with the window's new size, once Kirkshell has changed
// it), then this plugin's turn comes, and "maximized" goes out right after.
// (Both at once would tell the app nothing: Hyprland only sends how things
// end up.)
static void remindMaximized(const PHLWINDOW& w) {
    const auto TOPLEVEL = xdgToplevel(w);
    if (!TOPLEVEL)
        return;
    TOPLEVEL->setMaximized(false);
    const WP<CXDGToplevelResource> REF = TOPLEVEL;
    const auto                     SEQ = std::make_shared<uint64_t>(0);
    *SEQ                               = g_pEventLoopManager->doLater([REF, SEQ] {
        std::erase(g_reminders, *SEQ);
        if (const auto LATER = REF.lock(); LATER)
            LATER->setMaximized(true);
    });
    g_reminders.push_back(*SEQ);
}

// Windows whose app asked for them to be maximized before they opened
static std::vector<PHLWINDOWREF> g_openMaximized;

// Windows being made, opening and going away
static CHyprSignalListener g_onNew, g_onOpen, g_onOpenLate, g_onDestroy;

static void watch(PHLWINDOW window) {
    if (!window)
        return;

    std::erase_if(g_watched, [](const auto& w) { return w.window.expired(); });
    if (std::ranges::any_of(g_watched, [&](const auto& w) { return w.window.lock() == window; }))
        return;

    PHLWINDOWREF ref = window;
    g_watched.push_back({ref, window->backend().m_events.stateRequest.listen([ref](const auto& request) {
                             const auto WINDOW = ref.lock();
                             if (!WINDOW)
                                 return;

                             if (request.minimized.has_value())
                                 Event::bus()->m_events.window.minimize.emit(WINDOW, request.minimized.value());

                             if (request.maximized.has_value() && validMapped(WINDOW) && maximizeLeftToKirkshell(WINDOW)) {
                                 if (WINDOW->backend().isX11()) {
                                     // an X11 app says what it wants
                                     askKirkshell(WINDOW, request.maximized.value(), false);
                                     return;
                                 }
                                 // For a Wayland app Hyprland passes on the opposite of its own
                                 // maximize, whatever the app asked, so that is read from the
                                 // app's request itself (still there while Hyprland passes it
                                 // on). From an app that leaves room, asking to restore is a
                                 // click (see the top).
                                 const auto  TOPLEVEL = xdgToplevel(WINDOW);
                                 const auto* WATCHED  = watched(WINDOW);
                                 const bool  WANT     = TOPLEVEL && TOPLEVEL->m_state.requestsMaximize == true;
                                 const bool  CLICK    = !WANT && (!WATCHED || WATCHED->leavesRoom);
                                 askKirkshell(WINDOW, CLICK ? std::nullopt : std::optional<bool>{WANT}, false);
                                 if (CLICK)
                                     remindMaximized(WINDOW);
                             }
                         })});
}

static PHLWINDOW windowByAddress(const char* address) {
    if (!address)
        return nullptr;
    for (const auto& w : Desktop::windowState()->windows()) {
        if (w && addressOf(w) == address)
            return w;
    }
    return nullptr;
}

// hl.plugin.kirkshell.set_maximized("0x...", true): tells the app whether it
// is maximized (one that leaves room for a shadow always hears that it is)
static int luaSetMaximized(lua_State* L) {
    const auto WINDOW = windowByAddress(lua_tostring(L, 1));
    if (WINDOW && validMapped(WINDOW))
        tellMaximized(WINDOW, lua_toboolean(L, 2));
    return 0;
}

// hl.plugin.kirkshell.leaves_room("0x...") -> whether the app always hears
// that it is maximized, as it leaves room round its window for a shadow. It
// can't tell how big its window is, then: Kirkshell keeps that for it.
static int luaLeavesRoom(lua_State* L) {
    const auto  WINDOW  = windowByAddress(lua_tostring(L, 1));
    const auto* WATCHED = watched(WINDOW);
    lua_pushboolean(L, WATCHED && WATCHED->leavesRoom);
    return 1;
}

// hl.plugin.kirkshell.take_maximize_requests("0x..."): Hyprland leaves the
// window's maximize requests to Kirkshell (this plugin passes them on), as
// Kirkshell's window rule does for windows that open after it
static int luaTakeMaximizeRequests(lua_State* L) {
    const auto WINDOW = windowByAddress(lua_tostring(L, 1));
    if (!WINDOW)
        return 0;
    auto suppression     = WINDOW->fullscreenPolicy().requestSuppression();
    suppression.maximize = true;
    WINDOW->fullscreenPolicy().setRequestSuppression(suppression);
    return 0;
}

// hl.plugin.kirkshell.managed("0x...") -> whether Hyprland places and sizes
// the window: not an X11 menu, tooltip or overlay
static int luaManaged(lua_State* L) {
    const auto WINDOW = windowByAddress(lua_tostring(L, 1));
    lua_pushboolean(L, WINDOW && validMapped(WINDOW) && !WINDOW->backend().traits().overrideRedirect);
    return 1;
}

// hl.plugin.kirkshell.size_limits("0x...") -> min width, min height, max
// width, max height (0 for no limit); nothing for a window that isn't there.
// The app's own limits, which Hyprland keeps a floating window inside.
static int luaSizeLimits(lua_State* L) {
    const auto WINDOW = windowByAddress(lua_tostring(L, 1));
    if (!WINDOW || !validMapped(WINDOW))
        return 0;

    const auto HINTS = WINDOW->backend().geometryHints(Desktop::View::eBackendState::BACKEND_STATE_CURRENT);
    const auto MIN   = HINTS.minSize.value_or(Vector2D{0, 0});
    const auto MAX   = HINTS.maxSize.value_or(Vector2D{0, 0});
    // (no limit is a huge number)
    const auto LIMIT = [](double v) { return std::isfinite(v) && v > 0 && v < 1e7 ? v : 0.0; };
    lua_pushnumber(L, LIMIT(MIN.x));
    lua_pushnumber(L, LIMIT(MIN.y));
    lua_pushnumber(L, LIMIT(MAX.x));
    lua_pushnumber(L, LIMIT(MAX.y));
    return 4;
}

// Dragging a maximized window --------------------------------------------------

static CFunctionHook* g_dragHook = nullptr;
using FnUpdateDragWindow         = bool (*)(Layout::Supplementary::CDragStateController*);

// "kirkshell-maximized:dx,dy,w,h,...": the size to come back to is w x h
static std::optional<Vector2D> restoreSize(const std::string& tag) {
    std::vector<double> nums;
    const char*         p   = tag.data() + RECORD_PREFIX.size();
    const char*         end = tag.data() + tag.size();
    while (p < end && nums.size() < 8) {
        double v      = 0;
        auto [ptr, e] = std::from_chars(p, end, v);
        if (e != std::errc())
            return std::nullopt;
        nums.push_back(v);
        p = ptr;
        if (p < end && *p == ',')
            p++;
    }
    if (nums.size() < 4 || nums[2] < 1 || nums[3] < 1)
        return std::nullopt;
    return Vector2D{nums[2], nums[3]};
}

static void unmaximizeForDrag(Layout::Supplementary::CDragStateController* drag) {
    const auto TARGET = drag->target();
    const auto WINDOW = TARGET ? TARGET->window() : nullptr;
    if (!WINDOW || !validMapped(WINDOW) || !TARGET->floating())
        return;

    const auto& TAGS = WINDOW->m_ruleApplicator->m_tagKeeper;
    if (!TAGS.isTagged(MAXIMIZED_TAG, true))
        return;

    std::string restoreTag;
    for (const auto& t : TAGS.getTags()) {
        if (t.starts_with(RECORD_PREFIX))
            restoreTag = t;
    }
    const auto SIZE = restoreTag.empty() ? std::nullopt : restoreSize(restoreTag);

    (void)Config::Actions::tag("-" + MAXIMIZED_TAG, WINDOW);
    if (!restoreTag.empty())
        (void)Config::Actions::tag("-" + restoreTag, WINDOW);
    tellMaximized(WINDOW, false);
    // (the panel's menu says "Maximize" again)
    (void)Config::Actions::event("kirkshell-maximized," + addressOf(WINDOW) + ",0");

    // A resize goes on from the maximized size
    if (drag->mode() != MBIND_MOVE || !SIZE)
        return;

    Vector2D size = *SIZE;
    if (const auto MON = WINDOW->m_monitor.lock(); MON) {
        const auto AREA = MON->logicalBoxMinusReserved();
        size            = size.clamp(Vector2D{1, 1}, Vector2D{std::max(1.0, AREA.w), std::max(1.0, AREA.h)});
    }

    // Under the pointer: the same way across the window, and as far down from
    // its top as before (on the title bar), unless that is past its new size.
    const CBox     BOX   = TARGET->position();
    const Vector2D MOUSE = g_pInputManager->getMouseCoordsInternal();
    const double   RELX  = BOX.w > 0 ? std::clamp((MOUSE.x - BOX.x) / BOX.w, 0.0, 1.0) : 0.5;
    double         down  = MOUSE.y - BOX.y;
    if (down >= size.y)
        down = size.y * (BOX.h > 0 ? std::clamp((MOUSE.y - BOX.y) / BOX.h, 0.0, 1.0) : 0.5);

    TARGET->setPositionGlobal(CBox{MOUSE.x - RELX * size.x, MOUSE.y - down, size.x, size.y});
    TARGET->warpPositionSize();
}

// Called as a drag starts, and again once the pointer has gone far enough to
// move the window (binds:drag_threshold); the drag goes from the window's
// size and place after it.
static bool hkUpdateDragWindow(Layout::Supplementary::CDragStateController* drag) {
    if (drag->dragThresholdReached())
        unmaximizeForDrag(drag);
    return ((FnUpdateDragWindow)g_dragHook->m_original)(drag);
}

static void hookDrags() {
    for (const auto& fn : HyprlandAPI::findFunctionsByName(PHANDLE, "updateDragWindow")) {
        if (!fn.demangled.contains("CDragStateController::updateDragWindow"))
            continue;
        g_dragHook = HyprlandAPI::createFunctionHook(PHANDLE, fn.address, (void*)&hkUpdateDragWindow);
        break;
    }
    if (!g_dragHook || !g_dragHook->hook()) {
        // Everything else still works; a maximized window is just dragged at its size.
        HyprlandAPI::addNotification(PHANDLE, "[kirkshell-minimize] could not follow window drags", CHyprColor{1.0, 0.6, 0.2, 1.0}, 5000);
        g_dragHook = nullptr;
    }
}

// Title bars (see the top) -----------------------------------------------------

static const std::string OWN_TAG  = "kirkshell-own-title-bar";
static const std::string NONE_TAG = "kirkshell-no-title-bar";

// Hyprland keeps what an app asked for, and how it answered, out of a
// plugin's reach (private members). An explicit instantiation may name them
// (access isn't checked there), which gives this plugin pointers to them.
template <typename Tag, typename Tag::type MEMBER>
struct SReach {
    friend typename Tag::type reach(Tag) {
        return MEMBER;
    }
};
struct SXdgDecorations {
    using type = std::unordered_map<wl_resource*, UP<CXDGDecoration>> CXDGDecorationProtocol::*;
    friend type reach(SXdgDecorations);
};
struct SXdgDecorationResource {
    using type = SP<CZxdgToplevelDecorationV1> CXDGDecoration::*;
    friend type reach(SXdgDecorationResource);
};
struct SKdeDecorations {
    using type = std::vector<UP<CServerDecorationKDE>> CServerDecorationKDEProtocol::*;
    friend type reach(SKdeDecorations);
};
struct SToplevelResource {
    using type = SP<CXdgToplevel> CXDGToplevelResource::*;
    friend type reach(SToplevelResource);
};
template struct SReach<SXdgDecorations, &CXDGDecorationProtocol::m_decorations>;
template struct SReach<SXdgDecorationResource, &CXDGDecoration::m_resource>;
template struct SReach<SKdeDecorations, &CServerDecorationKDEProtocol::m_decos>;
template struct SReach<SToplevelResource, &CXDGToplevelResource::m_resource>;

// What an app is told takes effect with the next configure. This sends one
// with the size and states the window has: GTK takes a configure without
// them to mean the window isn't focused or maximized any more.
static void configureAgain(const SP<CXDGToplevelResource>& toplevel) {
    if (toplevel->m_owner.lock())
        toplevel->setSize(toplevel->m_pendingApply.size);
}

// Tells a Wayland app that its window can be minimized too (see the top).
// Hyprland has sent its own list by now; the last one counts.
static void tellCanMinimize(const PHLWINDOW& w) {
    const auto TOPLEVEL = xdgToplevel(w);
    if (!TOPLEVEL)
        return;
    const auto& RESOURCE = TOPLEVEL.get()->*reach(SToplevelResource{});
    // (the list came with version 5 of the protocol; apps that use an older
    // one take it that everything works)
    if (!RESOURCE || !RESOURCE->resource() || RESOURCE->version() < 5)
        return;

    wl_array list;
    wl_array_init(&list);
    for (const uint32_t CAN : {XDG_TOPLEVEL_WM_CAPABILITIES_FULLSCREEN, XDG_TOPLEVEL_WM_CAPABILITIES_MAXIMIZE, XDG_TOPLEVEL_WM_CAPABILITIES_MINIMIZE}) {
        if (auto* const ENTRY = static_cast<uint32_t*>(wl_array_add(&list, sizeof(uint32_t))); ENTRY)
            *ENTRY = CAN;
    }
    RESOURCE->sendWmCapabilities(&list);
    wl_array_release(&list);

    // A new window's first configure is still to come
    if (const auto OWNER = TOPLEVEL->m_owner.lock(); OWNER && !OWNER->m_initialCommit)
        configureAgain(TOPLEVEL);
}

// Wayland windows that are being made. Hyprland drops a request to maximize a
// window that isn't open yet (it tells every app that it is maximized, and
// some send that back), so until then this plugin hears for itself what the
// app asks.
struct SComing {
    PHLWINDOWREF window;
    wl_resource* toplevel = nullptr; // (only compared)
    bool         maximize = false;   // what it asked last
};
static std::vector<SComing> g_coming;
static wl_protocol_logger*  g_hearing = nullptr; // only while there are any

static void hear(void*, wl_protocol_logger_type direction, const wl_protocol_logger_message* said) {
    if (direction != WL_PROTOCOL_LOGGER_REQUEST)
        return;
    for (auto& c : g_coming) {
        if (c.toplevel != said->resource)
            continue;
        const std::string_view REQUEST = said->message->name;
        if (REQUEST == "set_maximized")
            c.maximize = true;
        else if (REQUEST == "unset_maximized")
            c.maximize = false;
    }
}

static void hearOrNot() {
    if (!g_coming.empty() && !g_hearing)
        g_hearing = wl_display_add_protocol_logger(g_pCompositor->m_wlDisplay, hear, nullptr);
    else if (g_coming.empty() && g_hearing) {
        wl_protocol_logger_destroy(g_hearing);
        g_hearing = nullptr;
    }
}

static void isComing(const PHLWINDOW& w) {
    const auto TOPLEVEL = xdgToplevel(w);
    if (!TOPLEVEL)
        return;
    const auto& RESOURCE = TOPLEVEL.get()->*reach(SToplevelResource{});
    if (!RESOURCE || !RESOURCE->resource())
        return;
    g_coming.push_back({w, RESOURCE->resource()});
    hearOrNot();
}

// It is open (or gone, before it was): did the app ask for it to be maximized?
static bool cameMaximized(const PHLWINDOW& w) {
    bool asked = false;
    std::erase_if(g_coming, [&](const auto& c) {
        const auto WINDOW = c.window.lock();
        if (WINDOW && WINDOW == w)
            asked = c.maximize;
        return !WINDOW || WINDOW == w;
    });
    hearOrNot();
    return asked;
}

// What hl.plugin.kirkshell.title_bars() passed on; classes in small letters
struct STitleBarExceptions {
    std::vector<std::string>                                   helpers;         // none, Kirkshell's choice: small helper windows
    std::vector<std::string>                                   helperTitles;    // none, Kirkshell's choice: by title (picture in picture)
    std::vector<std::string>                                   without;         // none: the user's choice
    std::vector<std::string>                                   with;            // one after all: the user's choice
    std::vector<std::unique_ptr<Desktop::Rule::CRegexMatchEngine>> withoutMatching; // none: class patterns (kirkshell.no_title_bar())
};
static STitleBarExceptions g_exceptions;

// The windows looked after
struct STitleBarWatch {
    PHLWINDOWREF        window;
    CHyprSignalListener commit;           // Wayland: the app may change its mind
    std::optional<bool> drawsOwn;         // as last read
    bool                selected = false; // X11: its property changes are heard
};
static std::vector<std::unique_ptr<STitleBarWatch>> g_titleBars;

// Work to come (taken back if the plugin is unloaded first)
static std::vector<uint64_t>   g_titleBarLater;
static std::optional<uint64_t> g_allTitleBarsLater, g_xLater;

static CHyprSignalListener g_onCreate, g_onOpenEarly, g_onTitle, g_onClass;

static STitleBarWatch* titleBarWatch(const PHLWINDOW& w, bool add) {
    for (const auto& t : g_titleBars) {
        if (t->window.lock() == w)
            return t.get();
    }
    if (!add || !w)
        return nullptr;
    std::erase_if(g_titleBars, [](const auto& t) { return t->window.expired(); });
    g_titleBars.push_back(std::make_unique<STitleBarWatch>());
    g_titleBars.back()->window = w;
    return g_titleBars.back().get();
}

// Wayland apps --------------------------------------------------------------

// The app asked to draw its own title bar (xdg-decoration): tell it it may.
// The protocol wants the window configured after that; a window that hasn't
// opened yet gets its first configure anyway.
static void letDrawOwn(CXDGDecoration* deco, const SP<CXDGToplevelResource>& toplevel, bool open) {
    if (deco->mostRecentlySent == ZXDG_TOPLEVEL_DECORATION_V1_MODE_CLIENT_SIDE)
        return;
    const auto& RESOURCE = deco->*reach(SXdgDecorationResource{});
    if (!RESOURCE || !RESOURCE->resource())
        return;
    RESOURCE->sendConfigure(ZXDG_TOPLEVEL_DECORATION_V1_MODE_CLIENT_SIDE);
    deco->mostRecentlySent = ZXDG_TOPLEVEL_DECORATION_V1_MODE_CLIENT_SIDE;
    if (open)
        configureAgain(toplevel);
}

// Does the Wayland app draw its own title bar? (It is told it may, if it asked.)
static bool drawsOwnWayland(const PHLWINDOW& w, bool open) {
    const auto TOPLEVEL = xdgToplevel(w);
    if (!TOPLEVEL)
        return false;

    if (PROTO::xdgDecoration) {
        auto&       decorations = PROTO::xdgDecoration.get()->*reach(SXdgDecorations{});
        const auto& RESOURCE    = TOPLEVEL.get()->*reach(SToplevelResource{});
        // (looked up by this window's own resource: an entry may outlive its window's)
        const auto IT = RESOURCE ? decorations.find(RESOURCE->resource()) : decorations.end();
        if (IT != decorations.end() && IT->second) {
            const bool OWN = IT->second->mostRecentlyRequested == ZXDG_TOPLEVEL_DECORATION_V1_MODE_CLIENT_SIDE;
            if (OWN)
                letDrawOwn(IT->second.get(), TOPLEVEL, open);
            return OWN;
        }
    }

    if (PROTO::serverDecorationKDE) {
        const auto SURFACE = w->backend().surface();
        for (const auto& deco : PROTO::serverDecorationKDE.get()->*reach(SKdeDecorations{})) {
            if (deco && SURFACE && deco->m_surf == SURFACE)
                return deco->m_mostRecentlyRequested == ORG_KDE_KWIN_SERVER_DECORATION_MODE_CLIENT;
        }
    }

    // neither: the app draws all of its window
    return true;
}

// X11 apps -------------------------------------------------------------------
// They ask for no frame in _MOTIF_WM_HINTS, which Hyprland doesn't read. The
// plugin reads it over a connection of its own to XWayland, made once an X11
// window opens (XWayland is running by then), and hears when it changes.

struct SXConnection {
    xcb_connection_t* conn   = nullptr;
    wl_event_source*  source = nullptr;
    xcb_atom_t        motif  = XCB_ATOM_NONE;
};
static SXConnection g_x;

static void xDisconnect() {
    if (g_x.source)
        wl_event_source_remove(g_x.source);
    if (g_x.conn)
        xcb_disconnect(g_x.conn);
    g_x = {};
    for (const auto& t : g_titleBars) {
        t->selected = false;
    }
}

static void xHandleEvents();

static int onXReadable(int, uint32_t mask, void*) {
    if (mask & (WL_EVENT_HANGUP | WL_EVENT_ERROR))
        xDisconnect();
    else
        xHandleEvents();
    return 0;
}

// Events that came in while the plugin waited for a reply wait in xcb's
// queue, where the connection's file doesn't show them: handle them soon.
static void xHandleEventsSoon() {
    if (g_xLater)
        return;
    g_xLater = g_pEventLoopManager->doLater([] {
        g_xLater.reset();
        xHandleEvents();
    });
}

static bool xConnect() {
    if (g_x.conn && !xcb_connection_has_error(g_x.conn))
        return true;
    xDisconnect();

    const char* display = getenv("DISPLAY");
    if (!display || !*display)
        return false;
    g_x.conn = xcb_connect(display, nullptr);
    if (xcb_connection_has_error(g_x.conn)) {
        xDisconnect();
        return false;
    }

    static const std::string NAME   = "_MOTIF_WM_HINTS";
    const auto               COOKIE = xcb_intern_atom(g_x.conn, 0, NAME.size(), NAME.c_str());
    if (const auto REPLY = xcb_intern_atom_reply(g_x.conn, COOKIE, nullptr); REPLY) {
        g_x.motif = REPLY->atom;
        free(REPLY);
    }
    if (g_x.motif == XCB_ATOM_NONE) {
        xDisconnect();
        return false;
    }

    g_x.source = wl_event_loop_add_fd(g_pCompositor->m_wlEventLoop, xcb_get_file_descriptor(g_x.conn), WL_EVENT_READABLE, ::onXReadable, nullptr);
    xHandleEventsSoon();
    return true;
}

// Does the X11 window ask for no frame? As KWin reads it: _MOTIF_WM_HINTS
// with decorations set to none. From the first look on, its changes are heard.
static bool xNoFrame(xcb_window_t xid, STitleBarWatch* watch) {
    if (!xid || !xConnect())
        return false;

    if (watch && !watch->selected) {
        const uint32_t MASK = XCB_EVENT_MASK_PROPERTY_CHANGE;
        xcb_change_window_attributes(g_x.conn, xid, XCB_CW_EVENT_MASK, &MASK);
        watch->selected = true;
    }

    const auto COOKIE = xcb_get_property(g_x.conn, 0, xid, g_x.motif, XCB_GET_PROPERTY_TYPE_ANY, 0, 5);
    const auto REPLY  = xcb_get_property_reply(g_x.conn, COOKIE, nullptr);
    xHandleEventsSoon();
    if (!REPLY)
        return false;

    bool noFrame = false;
    if (REPLY->format == 32 && xcb_get_property_value_length(REPLY) >= 12) {
        const auto* HINTS = static_cast<const uint32_t*>(xcb_get_property_value(REPLY));
        // flags has MWM_HINTS_DECORATIONS, and decorations are none
        noFrame = (HINTS[0] & (1 << 1)) && HINTS[2] == 0;
    }
    free(REPLY);
    return noFrame;
}

// Does the X11 app draw its own frame, or want none (splash screens, menus)?
static bool drawsOwnX11(const PHLWINDOW& w, STitleBarWatch* watch) {
    if (w->backend().traits().suggestsNoBorder)
        return true;
    return xNoFrame(static_cast<xcb_window_t>(w->backend().clientID().id), watch);
}

// Both kinds -----------------------------------------------------------------

static std::string lowered(std::string s) {
    std::ranges::transform(s, s.begin(), [](unsigned char c) { return std::tolower(c); });
    return s;
}

static bool listed(const std::vector<std::string>& list, const std::string& s) {
    return std::ranges::find(list, s) != list.end();
}

// Sets or clears a tag; whether that changed it
static bool setTag(const PHLWINDOW& w, const std::string& tag, bool on) {
    if (w->m_ruleApplicator->m_tagKeeper.isTagged(tag, true) == on)
        return false;
    (void)Config::Actions::tag((on ? "+" : "-") + tag, w);
    return true;
}

// Tags the window for what it draws itself and the exceptions
static void applyTitleBar(const PHLWINDOW& w, bool drawsOwn) {
    const auto& CLASS = w->metadata().appID();
    const auto  LOWER = lowered(CLASS);
    // (picture in picture: none even for an app given its title bar back)
    const bool PIP      = listed(g_exceptions.helperTitles, w->metadata().title());
    const bool AUTOMATIC = drawsOwn || PIP || listed(g_exceptions.helpers, LOWER);
    bool       none      = AUTOMATIC;
    if (PIP)
        none = true;
    else if (listed(g_exceptions.with, LOWER))
        none = false;
    else if (listed(g_exceptions.without, LOWER) || std::ranges::any_of(g_exceptions.withoutMatching, [&](const auto& re) { return re->match(CLASS); }))
        none = true;

    const bool OWN_CHANGED  = setTag(w, OWN_TAG, AUTOMATIC);
    const bool NONE_CHANGED = setTag(w, NONE_TAG, none);
    // (the panel reads the tags again)
    if (OWN_CHANGED || NONE_CHANGED)
        (void)Config::Actions::event("kirkshell-title-bar," + addressOf(w));
}

// Looks at what the app asks for, and tags the window
static void updateTitleBar(const PHLWINDOW& w) {
    if (!w || !validMapped(w))
        return;
    auto*      watch = titleBarWatch(w, true);
    const bool OWN   = w->backend().isX11() ? drawsOwnX11(w, watch) : drawsOwnWayland(w, true);
    watch->drawsOwn  = OWN;
    applyTitleBar(w, OWN);
}

// The same with what was read last (a new title or class)
static void reapplyTitleBar(const PHLWINDOW& w) {
    if (!w || !validMapped(w))
        return;
    const auto* WATCH = titleBarWatch(w, false);
    if (!WATCH || !WATCH->drawsOwn.has_value())
        updateTitleBar(w);
    else
        applyTitleBar(w, *WATCH->drawsOwn);
}

static void updateTitleBarLater(const PHLWINDOW& w) {
    const PHLWINDOWREF REF = w;
    const auto         SEQ = std::make_shared<uint64_t>(0);
    *SEQ                   = g_pEventLoopManager->doLater([REF, SEQ] {
        std::erase(g_titleBarLater, *SEQ);
        if (const auto W = REF.lock(); W)
            updateTitleBar(W);
    });
    g_titleBarLater.push_back(*SEQ);
}

// Hears a Wayland app change its mind: what it asks for takes effect with
// its next commit (the request itself goes to Hyprland). The first commit
// comes before the window has opened, and before Hyprland's first configure,
// so an app that asks to draw its own title bar hears it may before it draws.
static void watchTitleBar(const PHLWINDOW& w) {
    if (!w)
        return;
    auto* watch = titleBarWatch(w, true);
    if (w->backend().isX11() || watch->commit)
        return;
    const auto SURFACE = w->backend().surface();
    if (!SURFACE)
        return;
    const PHLWINDOWREF REF = w;
    watch->commit          = SURFACE->m_events.commit.listen([REF] {
        const auto W = REF.lock();
        if (!W)
            return;
        const bool OPEN = validMapped(W);
        if (OPEN)
            lookForRoom(W);
        const bool OWN   = drawsOwnWayland(W, OPEN);
        auto*      WATCH = titleBarWatch(W, false);
        if (!OPEN || !WATCH || WATCH->drawsOwn == OWN)
            return;
        WATCH->drawsOwn = OWN;
        updateTitleBarLater(W);
    });
}

// Every window, once the settings that call this are all read
static void updateAllTitleBarsLater() {
    if (g_allTitleBarsLater)
        return;
    g_allTitleBarsLater = g_pEventLoopManager->doLater([] {
        g_allTitleBarsLater.reset();
        for (const auto& w : Desktop::windowState()->windows()) {
            if (!w || !validMapped(w))
                continue;
            watchTitleBar(w);
            updateTitleBar(w);
        }
    });
}

static void xHandleEvents() {
    // (looking at a window again can queue more events: a few rounds)
    for (int round = 0; round < 16 && g_x.conn; ++round) {
        std::vector<xcb_window_t> changed;
        while (const auto EV = xcb_poll_for_event(g_x.conn)) {
            if ((EV->response_type & ~0x80) == XCB_PROPERTY_NOTIFY) {
                const auto* NOTIFY = reinterpret_cast<const xcb_property_notify_event_t*>(EV);
                if (NOTIFY->atom == g_x.motif && !std::ranges::contains(changed, NOTIFY->window))
                    changed.push_back(NOTIFY->window);
            }
            free(EV);
        }
        if (xcb_connection_has_error(g_x.conn)) {
            xDisconnect();
            return;
        }
        if (changed.empty())
            return;
        for (const auto& w : Desktop::windowState()->windows()) {
            if (w && validMapped(w) && w->backend().isX11() && std::ranges::contains(changed, static_cast<xcb_window_t>(w->backend().clientID().id)))
                updateTitleBar(w);
        }
    }
}

// hl.plugin.kirkshell.title_bars({ helpers = {...}, helper_titles = {...},
// without = {...}, with = {...}, without_matching = {...} }): window classes
// (in any case) and titles that Kirkshell gives no title bar, classes the
// user took it away from and gave it back to, and class patterns (as in
// window rules) from kirkshell.no_title_bar(). Each call replaces the last.
static int luaTitleBars(lua_State* L) {
    if (!lua_istable(L, 1))
        return 0;
    const auto STRINGS = [L](const char* field, bool lower) {
        std::vector<std::string> out;
        lua_getfield(L, 1, field);
        if (lua_istable(L, -1)) {
            const auto N = lua_rawlen(L, -1);
            for (lua_Unsigned i = 1; i <= N; ++i) {
                lua_rawgeti(L, -1, static_cast<lua_Integer>(i));
                if (lua_type(L, -1) == LUA_TSTRING) {
                    std::string s = lua_tostring(L, -1);
                    if (!s.empty())
                        out.push_back(lower ? lowered(s) : s);
                }
                lua_pop(L, 1);
            }
        }
        lua_pop(L, 1);
        return out;
    };
    g_exceptions.helpers      = STRINGS("helpers", true);
    g_exceptions.helperTitles = STRINGS("helper_titles", false);
    g_exceptions.without      = STRINGS("without", true);
    g_exceptions.with         = STRINGS("with", true);
    g_exceptions.withoutMatching.clear();
    for (const auto& pattern : STRINGS("without_matching", false)) {
        g_exceptions.withoutMatching.push_back(std::make_unique<Desktop::Rule::CRegexMatchEngine>(pattern));
    }
    updateAllTitleBarsLater();
    return 0;
}

static void startTitleBars() {
    g_onCreate    = Event::bus()->m_events.window.create.listen([](PHLWINDOW w) { watchTitleBar(w); });
    g_onOpenEarly = Event::bus()->m_events.window.openEarly.listen([](PHLWINDOW w) {
        // (before the title bar plugin and Kirkshell's settings look at it)
        watchTitleBar(w);
        updateTitleBar(w);
    });
    g_onTitle = Event::bus()->m_events.window.title.listen([](PHLWINDOW w) { reapplyTitleBar(w); });
    g_onClass = Event::bus()->m_events.window.class_.listen([](PHLWINDOW w) { reapplyTitleBar(w); });
    // windows that were open before the plugin was loaded
    for (const auto& w : Desktop::windowState()->windows()) {
        if (w && validMapped(w))
            watchTitleBar(w);
    }
    updateAllTitleBarsLater();
}

static void forgetTitleBar(const PHLWINDOW& gone) {
    std::erase_if(g_titleBars, [&](const auto& t) { return t->window.expired() || (gone && t->window.lock() == gone); });
}

static void stopTitleBars() {
    g_onCreate.reset();
    g_onOpenEarly.reset();
    g_onTitle.reset();
    g_onClass.reset();
    g_titleBars.clear();
    for (const auto SEQ : g_titleBarLater) {
        g_pEventLoopManager->removeDoLater(SEQ);
    }
    g_titleBarLater.clear();
    for (auto* later : {&g_allTitleBarsLater, &g_xLater}) {
        if (*later)
            g_pEventLoopManager->removeDoLater(**later);
        later->reset();
    }
    xDisconnect();
    g_exceptions = {};
}

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    PHANDLE = handle;

    const std::string HASH        = __hyprland_api_get_hash();
    const std::string CLIENT_HASH = __hyprland_api_get_client_hash();
    if (HASH != CLIENT_HASH)
        throw std::runtime_error("[kirkshell-minimize] built for another version of Hyprland");

    g_onNew = Event::bus()->m_events.window.create.listen([](PHLWINDOW w) {
        tellCanMinimize(w);
        isComing(w);
    });
    g_onOpen = Event::bus()->m_events.window.open.listen([](PHLWINDOW w) {
        watch(w);
        // asked to be maximized before it opened: Hyprland drops that, so pass it on
        // once the window is open
        const bool ASKED = w->backend().isX11() ? w->fullscreenPolicy().pendingClientRequest().mode == Fullscreen::FSMODE_MAXIMIZED : cameMaximized(w);
        tellAsItOpens(w, ASKED);
        if (ASKED && maximizeLeftToKirkshell(w))
            g_openMaximized.emplace_back(w);
    });
    g_onOpenLate = Event::bus()->m_events.window.openLate.listen([](PHLWINDOW w) {
        const bool ASKED = std::ranges::any_of(g_openMaximized, [&](const auto& x) { return x.lock() == w; });
        std::erase_if(g_openMaximized, [&](const auto& x) { return x.expired() || x.lock() == w; });
        if (!ASKED || !validMapped(w))
            return;
        // (an app that leaves room only says that it was open before: see the top. Its
        // window gets the size it had, unless a window rule of the user's sets one)
        const auto* WATCHED = watched(w);
        const bool  BEFORE  = WATCHED && WATCHED->leavesRoom;
        if (!BEFORE || !w->m_ruleApplicator->static_.size)
            askKirkshell(w, BEFORE ? std::nullopt : std::optional<bool>{true}, true);
    });
    g_onDestroy = Event::bus()->m_events.window.destroy.listen([](PHLWINDOWREF w) {
        const auto GONE = w.lock();
        std::erase_if(g_watched, [&](const auto& x) { return x.window.expired() || (GONE && x.window.lock() == GONE); });
        std::erase_if(g_openMaximized, [&](const auto& x) { return x.expired() || (GONE && x.lock() == GONE); });
        (void)cameMaximized(GONE);
        forgetTitleBar(GONE);
    });

    // windows that were open before the plugin was loaded. They have all heard
    // that they are maximized, so whether an app leaves room for a shadow
    // doesn't show; only one that draws its own title bar may, so the others
    // hear what is so.
    for (const auto& w : Desktop::windowState()->windows()) {
        tellCanMinimize(w);
        if (!validMapped(w))
            continue;
        watch(w);
        if (w->backend().isX11())
            continue;
        watched(w)->leavesRoom = drawsOwnWayland(w, true);
        tellMaximized(w,
                      w->m_ruleApplicator->m_tagKeeper.isTagged(MAXIMIZED_TAG, true) ||
                          Fullscreen::controller()->getFullscreenModes(w).internal == Fullscreen::FSMODE_MAXIMIZED);
    }

    HyprlandAPI::addLuaFunction(PHANDLE, "kirkshell", "set_maximized", ::luaSetMaximized);
    HyprlandAPI::addLuaFunction(PHANDLE, "kirkshell", "leaves_room", ::luaLeavesRoom);
    HyprlandAPI::addLuaFunction(PHANDLE, "kirkshell", "size_limits", ::luaSizeLimits);
    HyprlandAPI::addLuaFunction(PHANDLE, "kirkshell", "take_maximize_requests", ::luaTakeMaximizeRequests);
    HyprlandAPI::addLuaFunction(PHANDLE, "kirkshell", "managed", ::luaManaged);
    HyprlandAPI::addLuaFunction(PHANDLE, "kirkshell", "title_bars", ::luaTitleBars);
    hookDrags();
    startTitleBars();

    return {"kirkshell-minimize", "Lets apps minimize and maximize themselves and draw their own title bars, and maximized windows come back to their size when dragged",
            "Kirkshell", "2.6"};
}

// Unloaded (after an update, the new one is loaded next): nothing of this
// plugin may be left for Hyprland to call
APICALL EXPORT void PLUGIN_EXIT() {
    if (g_dragHook)
        HyprlandAPI::removeFunctionHook(PHANDLE, g_dragHook);
    g_dragHook = nullptr;
    g_onNew.reset();
    g_onOpen.reset();
    g_onOpenLate.reset();
    g_onDestroy.reset();
    g_watched.clear();
    g_openMaximized.clear();
    g_coming.clear();
    hearOrNot();
    for (const auto SEQ : g_reminders)
        g_pEventLoopManager->removeDoLater(SEQ);
    g_reminders.clear();
    stopTitleBars();
}
