const std = @import("std");
const config_mod = @import("config.zig");
const Config = config_mod.Config;

// Pure Zig C-ABI bindings for Xlib + POSIX time/poll
const Display = opaque {};
extern "c" fn fopen([*:0]const u8, [*:0]const u8) ?*anyopaque;
extern "c" fn fgets([*]u8, c_int, *anyopaque) ?[*:0]u8;
extern "c" fn fclose(*anyopaque) c_int;
var prev_total: u64 = 0;
var prev_idle: u64 = 0;
var cpu_pct: u64 = 0;
fn readCpu() u64 {
    const f = fopen("/proc/stat", "r") orelse return cpu_pct;
    defer _ = fclose(f);
    var buf: [512]u8 = undefined;
    const line = fgets(&buf, buf.len, f) orelse return cpu_pct;
    var it = std.mem.tokenizeAny(u8, std.mem.span(line), " \t\n");
    _ = it.next();
    var total: u64 = 0;
    var idle: u64 = 0;
    var i: usize = 0;
    while (it.next()) |v| : (i += 1) {
        if (i >= 8) break;
        const n = std.fmt.parseInt(u64, v, 10) catch return cpu_pct;
        total += n;
        if (i == 3 or i == 4) idle += n;
    }
    if (prev_total != 0 and total > prev_total) {
        const dt = total - prev_total;
        const di = @min(dt, idle -| prev_idle);
        cpu_pct = (dt - di) * 100 / dt;
    }
    if (total > prev_total) {
        prev_total = total;
        prev_idle = idle;
    }
    return cpu_pct;
}
fn readRam() u64 {
    const f = fopen("/proc/meminfo", "r") orelse return 0;
    defer _ = fclose(f);
    var buf: [256]u8 = undefined;
    var total: u64 = 0;
    while (fgets(&buf, buf.len, f)) |line| {
        var it = std.mem.tokenizeAny(u8, std.mem.span(line), " \t\n");
        const k = it.next() orelse continue;
        const v = it.next() orelse continue;
        const n = std.fmt.parseInt(u64, v, 10) catch continue;
        if (std.mem.eql(u8, k, "MemTotal:")) total = n;
        if (std.mem.eql(u8, k, "MemAvailable:") and total > 0) return (total -| n) * 100 / total;
    }
    return 0;
}

const VisualInfo = extern struct {
    visual: ?*anyopaque,
    visualid: c_ulong,
    screen: c_int,
    depth: c_int,
    class: c_int,
    red_mask: c_ulong,
    green_mask: c_ulong,
    blue_mask: c_ulong,
    colormap_size: c_int,
    bits_per_rgb: c_int,
};
const WindowAttributes = extern struct {
    background_pixmap: c_ulong = 0,
    background_pixel: c_ulong = 0,
    border_pixmap: c_ulong = 0,
    border_pixel: c_ulong = 0,
    bit_gravity: c_int = 0,
    win_gravity: c_int = 0,
    backing_store: c_int = 0,
    backing_planes: c_ulong = 0,
    backing_pixel: c_ulong = 0,
    save_under: c_int = 0,
    event_mask: c_long = 0,
    do_not_propagate_mask: c_long = 0,
    override_redirect: c_int = 0,
    colormap: c_ulong = 0,
    cursor: c_ulong = 0,
};
extern "c" fn XMatchVisualInfo(*Display, c_int, c_int, c_int, *VisualInfo) c_int;
extern "c" fn XCreateColormap(*Display, Window, ?*anyopaque, c_int) c_ulong;
extern "c" fn XCreateWindow(*Display, Window, c_int, c_int, c_uint, c_uint, c_uint, c_int, c_uint, ?*anyopaque, c_ulong, *WindowAttributes) Window;
extern "c" fn XStoreName(*Display, Window, [*:0]const u8) c_int;
extern "c" fn cairo_set_operator(*Cairo, c_int) void;
extern "c" fn cairo_set_source_rgba(*Cairo, f64, f64, f64, f64) void;
extern "c" fn cairo_paint(*Cairo) void;
var glass_visual: ?*anyopaque = null;
fn createGlassBar(d: *Display, root: Window, screen: c_int, w: c_uint, h: c_uint, bg: c_ulong) Window {
    var vi: VisualInfo = undefined;
    if (XMatchVisualInfo(d, screen, 32, 4, &vi) != 0) {
        var attrs = WindowAttributes{ .colormap = XCreateColormap(d, root, vi.visual, 0) };
        glass_visual = vi.visual;
        return XCreateWindow(d, root, 0, 0, w, h, 0, 32, 1, vi.visual, (1 << 1) | (1 << 3) | (1 << 13), &attrs);
    }
    return XCreateSimpleWindow(d, root, 0, 0, w, h, 0, bg, bg);
}
const Cairo = opaque {};
const Surface = opaque {};
extern "c" fn XDefaultVisual(*Display, c_int) ?*anyopaque;
extern "c" fn cairo_xlib_surface_create(*Display, c_ulong, ?*anyopaque, c_int, c_int) ?*Surface;
extern "c" fn cairo_create(*Surface) ?*Cairo;
extern "c" fn cairo_destroy(*Cairo) void;
extern "c" fn cairo_surface_destroy(*Surface) void;
extern "c" fn cairo_set_source_rgb(*Cairo, f64, f64, f64) void;
extern "c" fn cairo_rectangle(*Cairo, f64, f64, f64, f64) void;
extern "c" fn cairo_fill(*Cairo) void;
extern "c" fn cairo_arc(*Cairo, f64, f64, f64, f64, f64) void;
extern "c" fn cairo_new_sub_path(*Cairo) void;
extern "c" fn cairo_close_path(*Cairo) void;
extern "c" fn cairo_select_font_face(*Cairo, [*:0]const u8, c_int, c_int) void;
extern "c" fn cairo_set_font_size(*Cairo, f64) void;
extern "c" fn cairo_move_to(*Cairo, f64, f64) void;
extern "c" fn cairo_show_text(*Cairo, [*:0]const u8) void;
fn rounded(cr: *Cairo, x: f64, y: f64, w: f64, h: f64, r: f64) void {
    const pi: f64 = std.math.pi;
    cairo_new_sub_path(cr);
    cairo_arc(cr, x + w - r, y + r, r, -pi / 2.0, 0);
    cairo_arc(cr, x + w - r, y + h - r, r, 0, pi / 2.0);
    cairo_arc(cr, x + r, y + h - r, r, pi / 2.0, pi);
    cairo_arc(cr, x + r, y + r, r, pi, 3 * pi / 2.0);
    cairo_close_path(cr);
    cairo_fill(cr);
}
fn rgb(cr: *Cairo, color: c_ulong) void {
    cairo_set_source_rgb(cr, @as(f64, @floatFromInt((color >> 16) & 255)) / 255, @as(f64, @floatFromInt((color >> 8) & 255)) / 255, @as(f64, @floatFromInt(color & 255)) / 255);
}

const Window = c_ulong;
const Drawable = c_ulong;
const GC = ?*opaque {};
const Time = c_ulong;
const KeySym = c_ulong;
const KeyCode = u8;
const Atom = c_ulong;

const KeyPressMask: c_long = 1 << 0;
const ExposureMask: c_long = 1 << 15;
const SubstructureNotifyMask: c_long = 1 << 19;
const SubstructureRedirectMask: c_long = 1 << 20;
const EnterWindowMask: c_long = 1 << 4;
const FocusChangeMask: c_long = 1 << 21;

const KeyPress: c_int = 2;
const ButtonPress: c_int = 4;
const EnterNotify: c_int = 7;
const ButtonPressMask: c_uint = 1 << 2;
const GrabModeSync: c_int = 0;
const ReplayPointer: c_int = 2;

const Expose: c_int = 12;
const DestroyNotify: c_int = 17;
const MapRequest: c_int = 20;
const ConfigureRequest: c_int = 23;
const ClientMessage: c_int = 33;

const Mod4Mask: c_uint = 1 << 6;
const LockMask: c_uint = 1 << 1;
const Mod2Mask: c_uint = 1 << 4;
const AnyModifier: c_uint = 1 << 15;
const GrabModeAsync: c_int = 1;
const BadAccess: u8 = 10;
const RevertToPointerRoot: c_int = 1;
const CurrentTime: Time = 0;
const False: c_int = 0;

const XErrorEvent = extern struct {
    type: c_int,
    display: ?*Display,
    resourceid: c_ulong,
    serial: c_ulong,
    error_code: u8,
    request_code: u8,
    minor_code: u8,
};

const XKeyEvent = extern struct {
    type: c_int,
    serial: c_ulong,
    send_event: c_int,
    display: ?*Display,
    window: Window,
    root: Window,
    subwindow: Window,
    time: Time,
    x: c_int,
    y: c_int,
    x_root: c_int,
    y_root: c_int,
    state: c_uint,
    keycode: c_uint,
    same_screen: c_int,
};

const XButtonEvent = extern struct {
    type: c_int,
    serial: c_ulong,
    send_event: c_int,
    display: ?*Display,
    window: Window,
    root: Window,
    subwindow: Window,
    time: Time,
    x: c_int,
    y: c_int,
    x_root: c_int,
    y_root: c_int,
    state: c_uint,
    button: c_uint,
    same_screen: c_int,
};

const XCrossingEvent = extern struct {
    type: c_int,
    serial: c_ulong,
    send_event: c_int,
    display: ?*Display,
    window: Window,
    root: Window,
    subwindow: Window,
    time: Time,
    x: c_int,
    y: c_int,
    x_root: c_int,
    y_root: c_int,
    mode: c_int,
    detail: c_int,
    same_screen: c_int,
    focus: c_int,
    state: c_uint,
};

const XMapRequestEvent = extern struct {
    type: c_int,
    serial: c_ulong,
    send_event: c_int,
    display: ?*Display,
    parent: Window,
    window: Window,
};

const XDestroyWindowEvent = extern struct {
    type: c_int,
    serial: c_ulong,
    send_event: c_int,
    display: ?*Display,
    event: Window,
    window: Window,
};

const XClientMessageData = extern union {
    b: [20]u8,
    s: [10]c_short,
    l: [5]c_long,
};

const XClientMessageEvent = extern struct {
    type: c_int,
    serial: c_ulong,
    send_event: c_int,
    display: ?*Display,
    window: Window,
    message_type: Atom,
    format: c_int,
    data: XClientMessageData,
};

const XConfigureRequestEvent = extern struct {
    type: c_int,
    serial: c_ulong,
    send_event: c_int,
    display: ?*Display,
    parent: Window,
    window: Window,
    x: c_int,
    y: c_int,
    width: c_int,
    height: c_int,
    border_width: c_int,
    above: Window,
    detail: c_int,
    value_mask: c_ulong,
};
const XWindowChanges = extern struct {
    x: c_int,
    y: c_int,
    width: c_int,
    height: c_int,
    border_width: c_int,
    sibling: Window,
    stack_mode: c_int,
};
extern "c" fn XConfigureWindow(*Display, Window, c_uint, *XWindowChanges) c_int;
const XEvent = extern union {
    xconfigurerequest: XConfigureRequestEvent,
    type: c_int,
    xkey: XKeyEvent,
    xbutton: XButtonEvent,
    xcrossing: XCrossingEvent,
    xmaprequest: XMapRequestEvent,
    xdestroywindow: XDestroyWindowEvent,
    xclient: XClientMessageEvent,
    pad: [24]c_long,
};

const PollFd = extern struct {
    fd: c_int,
    events: c_short,
    revents: c_short,
};

const Tm = extern struct {
    tm_sec: c_int,
    tm_min: c_int,
    tm_hour: c_int,
    tm_mday: c_int,
    tm_mon: c_int,
    tm_year: c_int,
    tm_wday: c_int,
    tm_yday: c_int,
    tm_isdst: c_int,
    tm_gmtoff: c_long,
    tm_zone: ?[*:0]const u8,
};

const XErrorHandler = ?*const fn (?*Display, [*c]XErrorEvent) callconv(.c) c_int;

extern "c" fn XGrabButton(
    display: *Display,
    button: c_uint,
    modifiers: c_uint,
    grab_window: Window,
    owner_events: c_int,
    event_mask: c_uint,
    pointer_mode: c_int,
    keyboard_mode: c_int,
    confine_to: Window,
    cursor: c_ulong,
) c_int;

extern "c" fn XAllowEvents(
    display: *Display,
    event_mode: c_int,
    time: Time,
) c_int;

extern "c" fn XOpenDisplay(display_name: ?[*:0]const u8) ?*Display;
extern "c" fn XCloseDisplay(display: *Display) c_int;
extern "c" fn XConnectionNumber(display: *Display) c_int;
extern "c" fn XPending(display: *Display) c_int;
extern "c" fn XFlush(display: *Display) c_int;
extern "c" fn XDefaultScreen(display: *Display) c_int;
extern "c" fn XRootWindow(display: *Display, screen_number: c_int) Window;
extern "c" fn XSetErrorHandler(handler: XErrorHandler) XErrorHandler;
extern "c" fn XSelectInput(display: *Display, w: Window, event_mask: c_long) c_int;
extern "c" fn XSync(display: *Display, discard: c_int) c_int;
extern "c" fn XSetWindowBackground(display: *Display, w: Window, background_pixel: c_ulong) c_int;
extern "c" fn XClearWindow(display: *Display, w: Window) c_int;
extern "c" fn XNextEvent(display: *Display, event_return: *XEvent) c_int;
extern "c" fn XSetWindowBorderWidth(display: *Display, w: Window, width: c_uint) c_int;
extern "c" fn XSetWindowBorder(display: *Display, w: Window, border_pixel: c_ulong) c_int;
extern "c" fn XMapWindow(display: *Display, w: Window) c_int;
extern "c" fn XUnmapWindow(display: *Display, w: Window) c_int;
extern "c" fn XSetInputFocus(display: *Display, focus: Window, revert_to: c_int, time: Time) c_int;
extern "c" fn XKeysymToKeycode(display: *Display, keysym: KeySym) KeyCode;
extern "c" fn XGrabKey(
    display: *Display,
    keycode: c_int,
    modifiers: c_uint,
    grab_window: Window,
    owner_events: c_int,
    pointer_mode: c_int,
    keyboard_mode: c_int,
) c_int;
extern "c" fn XUngrabKey(display: *Display, keycode: c_int, modifiers: c_uint, grab_window: Window) c_int;
extern "c" fn XInternAtom(display: *Display, atom_name: [*:0]const u8, only_if_exists: c_int) Atom;
extern "c" fn XSendEvent(display: *Display, w: Window, propagate: c_int, event_mask: c_long, event_send: *XEvent) c_int;
extern "c" fn XCreateSimpleWindow(
    display: *Display,
    parent: Window,
    x: c_int,
    y: c_int,
    width: c_uint,
    height: c_uint,
    border_width: c_uint,
    border: c_ulong,
    background: c_ulong,
) Window;
extern "c" fn XCreateGC(display: *Display, d: Drawable, valuemask: c_ulong, values: ?*anyopaque) GC;
extern "c" fn XFreeGC(display: *Display, gc: GC) c_int;
extern "c" fn XSetForeground(display: *Display, gc: GC, foreground: c_ulong) c_int;
extern "c" fn XFillRectangle(display: *Display, d: Drawable, gc: GC, x: c_int, y: c_int, width: c_uint, height: c_uint) c_int;
extern "c" fn XDrawString(display: *Display, d: Drawable, gc: GC, x: c_int, y: c_int, string: [*]const u8, length: c_int) c_int;
extern "c" fn XGetGeometry(
    display: *Display,
    d: Window,
    root_return: *Window,
    x_return: *c_int,
    y_return: *c_int,
    width_return: *c_uint,
    height_return: *c_uint,
    border_width_return: *c_uint,
    depth_return: *c_uint,
) c_int;
extern "c" fn XMoveResizeWindow(
    display: *Display,
    w: Window,
    x: c_int,
    y: c_int,
    width: c_uint,
    height: c_uint,
) c_int;

extern "c" fn poll(fds: [*]PollFd, nfds: c_ulong, timeout: c_int) c_int;
extern "c" fn time(tloc: ?*c_long) c_long;
extern "c" fn localtime(timer: *const c_long) ?*Tm;

const workspace_count: usize = 5;
const ShiftMask: c_uint = 1;

const Workspace = struct {
    windows: std.ArrayList(Window) = .empty,
    focused_idx: usize = 0,
    focus_mode: bool = false,
};

var workspaces = [workspace_count]Workspace{
    .{},
    .{},
    .{},
    .{},
    .{},
};

var active_workspace: usize = 0;
var status_bar: Window = 0;
var state_atom: Atom = 0;
var fullscreen_atom: Atom = 0;
extern "c" fn XRaiseWindow(*Display, Window) c_int;
extern "c" fn XChangeProperty(*Display, Window, Atom, Atom, c_int, c_int, [*]const u8, c_int) c_int;
extern "c" fn XGetWindowProperty(*Display, Window, Atom, c_long, c_long, c_int, Atom, *Atom, *c_int, *c_ulong, *c_ulong, *?[*]u8) c_int;
extern "c" fn XFree(?*anyopaque) c_int;
fn readStates(d: *Display, win: Window, out: *[256]Atom) usize {
    var actual: Atom = 0;
    var format: c_int = 0;
    var count: c_ulong = 0;
    var remaining: c_ulong = 0;
    var data: ?[*]u8 = null;
    const result = XGetWindowProperty(d, win, state_atom, 0, 256, 0, 4, &actual, &format, &count, &remaining, &data);
    defer if (data) |ptr| {
        _ = XFree(@ptrCast(ptr));
    };
    if (result != 0 or actual != 4 or format != 32 or remaining != 0) return 0;
    const ptr = data orelse return 0;
    const atoms: [*]const Atom = @ptrCast(@alignCast(ptr));
    const n = @min(count, out.len);
    @memcpy(out[0..n], atoms[0..n]);
    return n;
}
fn isFullscreen(d: *Display, win: Window) bool {
    var states: [256]Atom = undefined;
    const n = readStates(d, win, &states);
    return std.mem.indexOfScalar(Atom, states[0..n], fullscreen_atom) != null;
}
fn setFullscreen(d: *Display, win: Window, action: c_long) void {
    if (action < 0 or action > 2) return;
    var states: [256]Atom = undefined;
    var n = readStates(d, win, &states);
    const existing = std.mem.indexOfScalar(Atom, states[0..n], fullscreen_atom);
    const enable = action == 1 or (action == 2 and existing == null);
    if (enable) {
        if (existing == null and n < states.len) {
            states[n] = fullscreen_atom;
            n += 1;
        }
    } else if (existing) |i| {
        n -= 1;
        states[i] = states[n];
    }
    _ = XChangeProperty(d, win, state_atom, 4, 32, 0, @ptrCast(&states), @intCast(n));
}
fn fullscreenWindow(d: *Display, wins: []const Window) ?Window {
    for (wins) |win| {
        if (isFullscreen(d, win)) return win;
    }
    return null;
}

extern "c" fn XCreateFontCursor(
    display: *Display,
    shape: c_uint,
) c_ulong;

extern "c" fn XDefineCursor(
    display: *Display,
    window: Window,
    cursor: c_ulong,
) c_int;

extern "c" fn XFreeCursor(
    display: *Display,
    cursor: c_ulong,
) c_int;

var wm_detected = false;

fn onWmDetected(display: ?*Display, event: [*c]XErrorEvent) callconv(.c) c_int {
    _ = display;
    if (event.*.error_code == BadAccess) {
        wm_detected = true;
    }
    return 0;
}

fn onRuntimeXError(_: ?*Display, event: [*c]XErrorEvent) callconv(.c) c_int {
    std.debug.print("X11 error {d}, request {d}, resource {x}\n", .{ event.*.error_code, event.*.request_code, event.*.resourceid });
    return 0;
}

fn grabAllKeys(display: *Display, root: Window, cfg: *const Config) void {
    _ = XUngrabKey(display, 0, AnyModifier, root);
    grabWorkspaceKeys(display, root);
    const ignored_mods = [_]c_uint{ 0, LockMask, Mod2Mask, LockMask | Mod2Mask };
    for (cfg.binds.items) |kb| {
        const code = XKeysymToKeycode(display, kb.keysym);
        if (code == 0) continue;
        for (ignored_mods) |mod| {
            _ = XGrabKey(display, code, Mod4Mask | mod, root, False, GrabModeAsync, GrabModeAsync);
        }
    }
}

fn grabWorkspaceKeys(display: *Display, root: Window) void {
    const ignored = [_]c_uint{
        0, LockMask, Mod2Mask, LockMask | Mod2Mask,
    };

    for (0..workspace_count) |i| {
        const sym: KeySym = @as(KeySym, '1') + @as(KeySym, @intCast(i));
        const code = XKeysymToKeycode(display, sym);
        if (code == 0) continue;

        for (ignored) |mod| {
            _ = XGrabKey(
                display,
                code,
                Mod4Mask | mod,
                root,
                False,
                GrabModeAsync,
                GrabModeAsync,
            );
            _ = XGrabKey(
                display,
                code,
                Mod4Mask | ShiftMask | mod,
                root,
                False,
                GrabModeAsync,
                GrabModeAsync,
            );
        }
    }

    for ([_]KeySym{ 0xff51, 0xff53 }) |sym| {
        const code = XKeysymToKeycode(display, sym);
        if (code == 0) continue;
        for (ignored) |mod| {
            _ = XGrabKey(
                display,
                code,
                Mod4Mask | mod,
                root,
                False,
                GrabModeAsync,
                GrabModeAsync,
            );
        }
    }
}

fn workspaceForWindow(win: Window) ?usize {
    for (&workspaces, 0..) |*ws, i| {
        if (std.mem.indexOfScalar(
            Window,
            ws.windows.items,
            win,
        ) != null) return i;
    }
    return null;
}

fn removeWorkspaceWindow(ws: *Workspace, idx: usize) void {
    _ = ws.windows.orderedRemove(idx);

    if (ws.windows.items.len == 0) {
        ws.focused_idx = 0;
    } else if (idx < ws.focused_idx) {
        ws.focused_idx -= 1;
    } else if (ws.focused_idx >= ws.windows.items.len) {
        ws.focused_idx = ws.windows.items.len - 1;
    }
}

fn switchWorkspace(
    display: *Display,
    root: Window,
    target: usize,
    cfg: *const Config,
) void {
    if (target >= workspace_count or
        target == active_workspace) return;

    for (workspaces[active_workspace].windows.items) |win| {
        _ = XUnmapWindow(display, win);
    }

    active_workspace = target;
    const ws = &workspaces[target];

    applyLayout(
        display,
        root,
        ws.windows.items,
        ws.focused_idx,
        ws.focus_mode,
        cfg,
    );

    _ = XFlush(display);
}

fn moveWorkspaceWindow(
    allocator: std.mem.Allocator,
    display: *Display,
    root: Window,
    target: usize,
    cfg: *const Config,
) !void {
    if (target >= workspace_count or
        target == active_workspace) return;

    const old = &workspaces[active_workspace];

    if (old.windows.items.len == 0) return;

    const dest = &workspaces[target];
    const win = old.windows.items[old.focused_idx];

    try dest.windows.append(allocator, win);
    dest.focused_idx = dest.windows.items.len - 1;

    removeWorkspaceWindow(old, old.focused_idx);
    _ = XUnmapWindow(display, win);

    applyLayout(
        display,
        root,
        old.windows.items,
        old.focused_idx,
        old.focus_mode,
        cfg,
    );

    _ = XFlush(display);
}

fn spawnCommand(io: std.Io, argv: []const []const u8) void {
    const child = std.process.spawn(io, .{
        .argv = argv,
        .stdin = .ignore,
        .stdout = .ignore,
        .stderr = .ignore,
    }) catch return;
    _ = child;
}

fn closeWindow(display: *Display, win: Window) void {
    const wm_protocols = XInternAtom(display, "WM_PROTOCOLS", False);
    const wm_delete = XInternAtom(display, "WM_DELETE_WINDOW", False);

    var msg: XEvent = std.mem.zeroes(XEvent);
    msg.type = ClientMessage;
    msg.xclient.window = win;
    msg.xclient.message_type = wm_protocols;
    msg.xclient.format = 32;
    msg.xclient.data.l[0] = @intCast(wm_delete);
    msg.xclient.data.l[1] = CurrentTime;

    _ = XSendEvent(display, win, False, 0, &msg);
}

fn getScreenSize(display: *Display, root: Window) struct { w: c_uint, h: c_uint } {
    var root_return: Window = undefined;
    var x: c_int = undefined;
    var y: c_int = undefined;
    var w: c_uint = undefined;
    var h: c_uint = undefined;
    var border_w: c_uint = undefined;
    var depth: c_uint = undefined;
    _ = XGetGeometry(display, root, &root_return, &x, &y, &w, &h, &border_w, &depth);
    return .{ .w = w, .h = h };
}

extern "c" fn cairo_line_to(*Cairo, f64, f64) void;
extern "c" fn cairo_stroke(*Cairo) void;
extern "c" fn cairo_set_line_width(*Cairo, f64) void;
fn drawIcon(cr: *Cairo, x: f64, y: f64, kind: u8) void {
    const pi = std.math.pi;
    cairo_set_line_width(cr, 1.8);
    if (kind == 0) {
        for ([_]f64{ 10, 6, 2 }) |r| {
            cairo_new_sub_path(cr);
            cairo_arc(cr, x, y + 6, r, 1.25 * pi, 1.75 * pi);
            cairo_stroke(cr);
        }
    } else if (kind == 1) {
        cairo_move_to(cr, x - 8, y - 3);
        cairo_line_to(cr, x - 4, y - 3);
        cairo_line_to(cr, x + 1, y - 8);
        cairo_line_to(cr, x + 1, y + 8);
        cairo_line_to(cr, x - 4, y + 3);
        cairo_line_to(cr, x - 8, y + 3);
        cairo_close_path(cr);
        cairo_fill(cr);
        cairo_new_sub_path(cr);
        cairo_arc(cr, x, y, 8, -0.3 * pi, 0.3 * pi);
        cairo_stroke(cr);
    } else {
        cairo_new_sub_path(cr);
        cairo_arc(cr, x, y, 8, -0.3 * pi, 1.3 * pi);
        cairo_stroke(cr);
        cairo_move_to(cr, x, y - 10);
        cairo_line_to(cr, x, y);
        cairo_stroke(cr);
    }
}
fn drawBar(display: *Display, root: Window, bar_win: Window, gc: GC, win_count: usize, focused_idx: usize, focus_mode: bool, cfg: *const Config) void {
    _ = gc;
    _ = win_count;
    _ = focused_idx;
    if (cfg.bar_height < 20 or fullscreenWindow(display, workspaces[active_workspace].windows.items) != null) return;
    const screen = getScreenSize(display, root);
    if (screen.w < 360) return;
    const width = screen.w - 24;
    _ = XMoveResizeWindow(display, bar_win, 12, 8, width, cfg.bar_height);
    const surface = cairo_xlib_surface_create(display, bar_win, glass_visual orelse XDefaultVisual(display, XDefaultScreen(display)), @intCast(width), @intCast(cfg.bar_height)) orelse return;
    defer cairo_surface_destroy(surface);
    const cr = cairo_create(surface) orelse return;
    defer cairo_destroy(cr);
    const h: f64 = @floatFromInt(cfg.bar_height);
    const w: f64 = @floatFromInt(width);
    if (glass_visual != null) {
        cairo_set_operator(cr, 0);
        cairo_paint(cr);
        cairo_set_operator(cr, 2);
        cairo_set_source_rgba(cr, @as(f64, @floatFromInt((cfg.bar_bg_color >> 16) & 255)) / 255.0, @as(f64, @floatFromInt((cfg.bar_bg_color >> 8) & 255)) / 255.0, @as(f64, @floatFromInt(cfg.bar_bg_color & 255)) / 255.0, 0.35);
        rounded(cr, 0, 0, w, h, 10);
    } else {
        rgb(cr, cfg.bar_bg_color);
        cairo_rectangle(cr, 0, 0, w, h);
        cairo_fill(cr);
    }
    cairo_select_font_face(cr, "sans-serif", 0, 0);
    cairo_set_font_size(cr, 13);
    rgb(cr, cfg.bar_fg_color);
    cairo_move_to(cr, 12, h / 2 + 5);
    cairo_show_text(cr, "Search");
    for (&workspaces, 0..) |*ws, i| {
        const x: f64 = @floatFromInt(84 + i * 28);
        const selected = i == active_workspace;
        rgb(cr, if (selected) cfg.active_color else cfg.inactive_color);
        rounded(cr, x + 2, 5, 24, h - 10, 6);
        rgb(cr, if (selected) cfg.bar_bg_color else cfg.bar_fg_color);
        const digit = [2:0]u8{ @intCast('1' + i), 0 };
        cairo_move_to(cr, x + 10, h / 2 + 4);
        cairo_show_text(cr, &digit);
        if (ws.windows.items.len > 0) {
            cairo_rectangle(cr, x + 10, h - 9, 7, 2);
            cairo_fill(cr);
        }
    }
    rgb(cr, cfg.bar_fg_color);
    if (width > 430) {
        cairo_move_to(cr, 244, h / 2 + 5);
        cairo_show_text(cr, if (focus_mode) "Focus" else "Tiling");
    }
    const now = time(null);
    if (localtime(&now)) |tm| {
        var buf: [128]u8 = undefined;
        const clock_text = std.fmt.bufPrint(buf[0 .. buf.len - 1], "{d:0>2}/{d:0>2}  {d:0>2}:{d:0>2}", .{ @as(u32, @intCast(tm.tm_mon + 1)), @as(u32, @intCast(tm.tm_mday)), @as(u32, @intCast(tm.tm_hour)), @as(u32, @intCast(tm.tm_min)) }) catch return;
        buf[clock_text.len] = 0;
        const clock = buf[0..clock_text.len :0];
        cairo_move_to(cr, w - 112, h / 2 + 5);
        cairo_show_text(cr, clock.ptr);
    }
    if (width >= 760) {
        var stats: [80]u8 = undefined;
        const label = compatBufPrintZ(&stats, "CPU {d}%   RAM {d}%", .{ readCpu(), readRam() }) catch return;
        cairo_move_to(cr, w - 450, h / 2 + 5);
        cairo_show_text(cr, label.ptr);
        cairo_move_to(cr, w - 290, h / 2 + 5);
        drawIcon(cr, w - 280, h / 2, 0);
        cairo_move_to(cr, w - 235, h / 2 + 5);
        drawIcon(cr, w - 225, h / 2, 1);
        cairo_move_to(cr, w - 175, h / 2 + 5);
        drawIcon(cr, w - 165, h / 2, 2);
    }
}

pub fn main(init: std.process.Init) !void {
    const allocator = init.gpa;
    const io = init.io;

    var cfg = try Config.load(allocator, io);
    defer cfg.deinit(allocator);

    const display = XOpenDisplay(null) orelse return error.CannotOpenDisplay;
    defer _ = XCloseDisplay(display);

    const screen = XDefaultScreen(display);
    const root = XRootWindow(display, screen);

    _ = XSetErrorHandler(onWmDetected);
    _ = XSelectInput(display, root, SubstructureRedirectMask | SubstructureNotifyMask | KeyPressMask);
    _ = XSync(display, False);
    if (wm_detected) return error.AnotherWmRunning;

    const cursor = XCreateFontCursor(display, 68);
    if (cursor != 0) {
        _ = XDefineCursor(display, root, cursor);
        _ = XFreeCursor(display, cursor);
    }

    _ = XSetErrorHandler(onRuntimeXError);
    state_atom = XInternAtom(display, "_NET_WM_STATE", False);
    fullscreen_atom = XInternAtom(display, "_NET_WM_STATE_FULLSCREEN", False);
    const supported = XInternAtom(display, "_NET_SUPPORTED", False);
    const check = XInternAtom(display, "_NET_SUPPORTING_WM_CHECK", False);
    const name_atom = XInternAtom(display, "_NET_WM_NAME", False);
    const utf8 = XInternAtom(display, "UTF8_STRING", False);
    const support_win = XCreateSimpleWindow(display, root, -1, -1, 1, 1, 0, 0, 0);
    const check_value = [_]Window{support_win};
    _ = XChangeProperty(display, root, check, 33, 32, 0, @ptrCast(&check_value), 1);
    _ = XChangeProperty(display, support_win, check, 33, 32, 0, @ptrCast(&check_value), 1);
    _ = XChangeProperty(display, support_win, name_atom, utf8, 8, 0, "autism-wm", 9);
    const atoms = [_]Atom{ state_atom, fullscreen_atom, check, name_atom };
    _ = XChangeProperty(display, root, supported, 4, 32, 0, @ptrCast(&atoms), atoms.len);

    _ = XSetWindowBackground(display, root, cfg.bg_color);
    _ = XClearWindow(display, root);

    // Create top status bar window
    const scr_size = getScreenSize(display, root);
    const bar_win = createGlassBar(display, root, screen, scr_size.w, @max(1, cfg.bar_height), cfg.bar_bg_color);
    _ = XStoreName(display, bar_win, "autism-wm-glass-bar");
    _ = XSelectInput(
        display,
        bar_win,
        ExposureMask | @as(c_long, ButtonPressMask),
    );
    if (cfg.bar_height > 0) {
        _ = XMapWindow(display, bar_win);
    }

    status_bar = bar_win;
    const gc = XCreateGC(display, bar_win, 0, null);
    defer _ = XFreeGC(display, gc);

    grabAllKeys(display, root, &cfg);

    defer {
        for (&workspaces) |*ws| {
            ws.windows.deinit(allocator);
        }
    }
    var last_spawn_time: Time = 0;
    var running = true;

    drawBar(display, root, bar_win, gc, workspaces[active_workspace].windows.items.len, workspaces[active_workspace].focused_idx, workspaces[active_workspace].focus_mode, &cfg);
    _ = XFlush(display);

    const x_fd = XConnectionNumber(display);
    var pfds = [_]PollFd{.{ .fd = x_fd, .events = 0x0001, .revents = 0 }};

    while (running) {
        // Wait up to 5000ms for X11 events so the clock stays accurate without busy-looping
        if (XPending(display) == 0) {
            _ = poll(&pfds, 1, 2000);
            if (XPending(display) == 0) {
                drawBar(display, root, bar_win, gc, workspaces[active_workspace].windows.items.len, workspaces[active_workspace].focused_idx, workspaces[active_workspace].focus_mode, &cfg);
                _ = XFlush(display);
                continue;
            }
        }

        while (XPending(display) > 0) {
            var ev: XEvent = undefined;
            _ = XNextEvent(display, &ev);

            switch (ev.type) {
                Expose => {
                    drawBar(display, root, bar_win, gc, workspaces[active_workspace].windows.items.len, workspaces[active_workspace].focused_idx, workspaces[active_workspace].focus_mode, &cfg);
                },
                MapRequest => {
                    const win = ev.xmaprequest.window;
                    if (win == bar_win) continue;
                    if (workspaceForWindow(win)) |owner| {
                        if (owner == active_workspace) {
                            const ws = &workspaces[owner];
                            applyLayout(
                                display,
                                root,
                                ws.windows.items,
                                ws.focused_idx,
                                ws.focus_mode,
                                &cfg,
                            );
                        }
                        continue;
                    }

                    _ = XSetWindowBorderWidth(display, win, cfg.border_width);
                    _ = XSelectInput(display, win, EnterWindowMask | FocusChangeMask);
                    _ = XMapWindow(display, win);

                    _ = XGrabButton(
                        display,
                        1,
                        AnyModifier,
                        win,
                        False,
                        ButtonPressMask,
                        GrabModeSync,
                        GrabModeAsync,
                        0,
                        0,
                    );

                    try workspaces[active_workspace].windows.append(allocator, win);
                    workspaces[active_workspace].focused_idx = workspaces[active_workspace].windows.items.len - 1;
                    applyLayout(display, root, workspaces[active_workspace].windows.items, workspaces[active_workspace].focused_idx, workspaces[active_workspace].focus_mode, &cfg);
                    drawBar(display, root, bar_win, gc, workspaces[active_workspace].windows.items.len, workspaces[active_workspace].focused_idx, workspaces[active_workspace].focus_mode, &cfg);
                },

                DestroyNotify => {
                    const win = ev.xdestroywindow.window;
                    if (workspaceForWindow(win) == null) continue;

                    if (workspaceForWindow(win)) |owner| {
                        const ws = &workspaces[owner];

                        if (std.mem.indexOfScalar(
                            Window,
                            ws.windows.items,
                            win,
                        )) |idx| {
                            removeWorkspaceWindow(ws, idx);
                        }
                    }

                    const ws = &workspaces[active_workspace];

                    applyLayout(
                        display,
                        root,
                        ws.windows.items,
                        ws.focused_idx,
                        ws.focus_mode,
                        &cfg,
                    );

                    drawBar(
                        display,
                        root,
                        bar_win,
                        gc,
                        ws.windows.items.len,
                        ws.focused_idx,
                        ws.focus_mode,
                        &cfg,
                    );
                },
                ClientMessage => {
                    const msg = ev.xclient;
                    if (msg.message_type != state_atom or msg.format != 32) continue;
                    if (msg.data.l[1] != @as(c_long, @intCast(fullscreen_atom)) and msg.data.l[2] != @as(c_long, @intCast(fullscreen_atom))) continue;
                    const owner = workspaceForWindow(msg.window) orelse continue;
                    const ws = &workspaces[owner];
                    setFullscreen(display, msg.window, msg.data.l[0]);
                    std.debug.print("fullscreen request window={x} action={d} state={}\n", .{ msg.window, msg.data.l[0], isFullscreen(display, msg.window) });
                    if (owner == active_workspace) {
                        applyLayout(display, root, ws.windows.items, ws.focused_idx, ws.focus_mode, &cfg);
                        drawBar(display, root, bar_win, gc, ws.windows.items.len, ws.focused_idx, ws.focus_mode, &cfg);
                    }
                },
                ConfigureRequest => {
                    const req = ev.xconfigurerequest;
                    if (workspaceForWindow(req.window)) |owner| {
                        if (owner == active_workspace and isFullscreen(display, req.window)) {
                            const size = getScreenSize(display, root);
                            _ = XSetWindowBorderWidth(display, req.window, 0);
                            _ = XMoveResizeWindow(display, req.window, 0, 0, size.w, size.h);
                            _ = XRaiseWindow(display, req.window);
                        }
                    } else {
                        var changes = XWindowChanges{ .x = req.x, .y = req.y, .width = req.width, .height = req.height, .border_width = req.border_width, .sibling = req.above, .stack_mode = req.detail };
                        _ = XConfigureWindow(display, req.window, @intCast(req.value_mask), &changes);
                    }
                },
                ButtonPress => {
                    const button = ev.xbutton;
                    if (button.window == bar_win) {
                        const sw = getScreenSize(display, root).w;
                        const x = button.x;
                        const bw: c_int = @intCast(sw -| 24);
                        if (x >= 0 and x < 80) {
                            if (button.button == 3) {
                                spawnCommand(io, &.{ "kitty", "autism-ai" });
                                continue;
                            }
                            spawnCommand(io, &.{"autism-search"});
                            continue;
                        }
                        if (x >= bw - 112) {
                            spawnCommand(io, &.{ "autism-control", "calendar" });
                            continue;
                        }
                        if (bw >= 760) {
                            if (x >= bw - 450 and x < bw - 290) {
                                spawnCommand(io, &.{ "autism-control", "monitor" });
                                continue;
                            }
                            if (x >= bw - 290 and x < bw - 235) {
                                spawnCommand(io, &.{"nm-connection-editor"});
                                continue;
                            }
                            if (x >= bw - 235 and x < bw - 175) {
                                spawnCommand(io, &.{"pavucontrol"});
                                continue;
                            }
                            if (x >= bw - 175 and x < bw - 112) {
                                spawnCommand(io, &.{ "autism-control", "power" });
                                continue;
                            }
                        }
                    }

                    if (button.window == bar_win) {
                        if (button.button == 1 and
                            button.x >= 84 and button.x < 224)
                        {
                            const target: usize =
                                @intCast(@divTrunc(button.x - 84, 28));

                            switchWorkspace(display, root, target, &cfg);

                            const ws = &workspaces[active_workspace];

                            drawBar(
                                display,
                                root,
                                bar_win,
                                gc,
                                ws.windows.items.len,
                                ws.focused_idx,
                                ws.focus_mode,
                                &cfg,
                            );
                        }

                        _ = XFlush(display);
                        continue;
                    }

                    if (std.mem.indexOfScalar(
                        Window,
                        workspaces[active_workspace].windows.items,
                        button.window,
                    )) |idx| {
                        workspaces[active_workspace].focused_idx = idx;

                        for (workspaces[active_workspace].windows.items, 0..) |win, i| {
                            _ = XSetWindowBorder(
                                display,
                                win,
                                if (i == idx)
                                    cfg.active_color
                                else
                                    cfg.inactive_color,
                            );
                        }

                        _ = XSetInputFocus(
                            display,
                            workspaces[active_workspace].windows.items[idx],
                            RevertToPointerRoot,
                            button.time,
                        );

                        drawBar(
                            display,
                            root,
                            bar_win,
                            gc,
                            workspaces[active_workspace].windows.items.len,
                            workspaces[active_workspace].focused_idx,
                            workspaces[active_workspace].focus_mode,
                            &cfg,
                        );
                    }

                    _ = XAllowEvents(
                        display,
                        ReplayPointer,
                        button.time,
                    );
                    _ = XFlush(display);
                },

                EnterNotify => {
                    const crossing = ev.xcrossing;

                    if (cfg.focus_follows_mouse and fullscreenWindow(display, workspaces[active_workspace].windows.items) == null and
                        !workspaces[active_workspace].focus_mode and
                        crossing.mode == 0 and
                        crossing.detail != 2)
                    {
                        if (std.mem.indexOfScalar(
                            Window,
                            workspaces[active_workspace].windows.items,
                            crossing.window,
                        )) |idx| {
                            if (idx != workspaces[active_workspace].focused_idx) {
                                workspaces[active_workspace].focused_idx = idx;

                                for (workspaces[active_workspace].windows.items, 0..) |win, i| {
                                    _ = XSetWindowBorder(
                                        display,
                                        win,
                                        if (i == idx)
                                            cfg.active_color
                                        else
                                            cfg.inactive_color,
                                    );
                                }

                                _ = XSetInputFocus(
                                    display,
                                    workspaces[active_workspace].windows.items[idx],
                                    RevertToPointerRoot,
                                    crossing.time,
                                );

                                drawBar(
                                    display,
                                    root,
                                    bar_win,
                                    gc,
                                    workspaces[active_workspace].windows.items.len,
                                    workspaces[active_workspace].focused_idx,
                                    workspaces[active_workspace].focus_mode,
                                    &cfg,
                                );
                            }
                        }
                    }
                },

                KeyPress => {
                    const key = ev.xkey;
                    const mods = key.state & ~(LockMask | Mod2Mask);

                    var target_workspace: ?usize = null;

                    if (mods == Mod4Mask or
                        mods == (Mod4Mask | ShiftMask))
                    {
                        for (0..workspace_count) |i| {
                            const sym: KeySym =
                                @as(KeySym, '1') + @as(KeySym, @intCast(i));

                            if (key.keycode ==
                                XKeysymToKeycode(display, sym))
                            {
                                target_workspace = i;
                                break;
                            }
                        }
                    }

                    if (mods == Mod4Mask) {
                        if (key.keycode ==
                            XKeysymToKeycode(display, 0xff51))
                        {
                            target_workspace =
                                (active_workspace + workspace_count - 1) % workspace_count;
                        } else if (key.keycode ==
                            XKeysymToKeycode(display, 0xff53))
                        {
                            target_workspace =
                                (active_workspace + 1) % workspace_count;
                        }
                    }

                    if (target_workspace) |target| {
                        if (mods == (Mod4Mask | ShiftMask)) {
                            try moveWorkspaceWindow(
                                allocator,
                                display,
                                root,
                                target,
                                &cfg,
                            );
                        } else {
                            switchWorkspace(
                                display,
                                root,
                                target,
                                &cfg,
                            );
                        }

                        const ws = &workspaces[active_workspace];

                        drawBar(
                            display,
                            root,
                            bar_win,
                            gc,
                            ws.windows.items.len,
                            ws.focused_idx,
                            ws.focus_mode,
                            &cfg,
                        );

                        continue;
                    }

                    for (cfg.binds.items) |kb| {
                        if ((key.state & ~(LockMask | Mod2Mask)) == Mod4Mask and key.keycode == XKeysymToKeycode(display, kb.keysym)) {
                            switch (kb.action) {
                                .spawn => |argv| {
                                    if (key.time -% last_spawn_time >= cfg.debounce_ms) {
                                        last_spawn_time = key.time;
                                        spawnCommand(io, argv);
                                    }
                                },
                                .toggle_focus_mode => {
                                    workspaces[active_workspace].focus_mode = !workspaces[active_workspace].focus_mode;
                                    applyLayout(display, root, workspaces[active_workspace].windows.items, workspaces[active_workspace].focused_idx, workspaces[active_workspace].focus_mode, &cfg);
                                    drawBar(display, root, bar_win, gc, workspaces[active_workspace].windows.items.len, workspaces[active_workspace].focused_idx, workspaces[active_workspace].focus_mode, &cfg);
                                },
                                .close_active => {
                                    if (workspaces[active_workspace].windows.items.len > 0) {
                                        closeWindow(display, workspaces[active_workspace].windows.items[workspaces[active_workspace].focused_idx]);
                                    }
                                },
                                .cycle_focus => |dir| {
                                    if (workspaces[active_workspace].windows.items.len > 1) {
                                        const len: isize = @intCast(workspaces[active_workspace].windows.items.len);
                                        const cur: isize = @intCast(workspaces[active_workspace].focused_idx);
                                        workspaces[active_workspace].focused_idx = @intCast(@mod(cur + dir, len));
                                        applyLayout(display, root, workspaces[active_workspace].windows.items, workspaces[active_workspace].focused_idx, workspaces[active_workspace].focus_mode, &cfg);
                                        drawBar(display, root, bar_win, gc, workspaces[active_workspace].windows.items.len, workspaces[active_workspace].focused_idx, workspaces[active_workspace].focus_mode, &cfg);
                                    }
                                },
                                .reload_config => {
                                    const new_cfg = Config.load(allocator, io) catch break;
                                    cfg.deinit(allocator);
                                    cfg = new_cfg;
                                    _ = XSetWindowBackground(display, root, cfg.bg_color);
                                    _ = XClearWindow(display, root);
                                    if (cfg.bar_height > 0) {
                                        _ = XMapWindow(display, bar_win);
                                    } else {
                                        _ = XUnmapWindow(display, bar_win);
                                    }
                                    grabAllKeys(display, root, &cfg);
                                    applyLayout(display, root, workspaces[active_workspace].windows.items, workspaces[active_workspace].focused_idx, workspaces[active_workspace].focus_mode, &cfg);
                                    drawBar(display, root, bar_win, gc, workspaces[active_workspace].windows.items.len, workspaces[active_workspace].focused_idx, workspaces[active_workspace].focus_mode, &cfg);
                                },
                                .quit_wm => {
                                    running = false;
                                },
                            }
                            break;
                        }
                    }
                },
                else => {},
            }
        }
        _ = XFlush(display);
    }
}

fn applyLayout(
    display: *Display,
    root: Window,
    wins: []const Window,
    focused_idx: usize,
    focus_mode: bool,
    cfg: *const Config,
) void {
    if (fullscreenWindow(display, wins)) |full| {
        const size = getScreenSize(display, root);
        if (status_bar != 0) _ = XUnmapWindow(display, status_bar);
        if (std.mem.indexOfScalar(Window, wins, full)) |idx| workspaces[active_workspace].focused_idx = idx;
        _ = XSetWindowBorderWidth(display, full, 0);
        _ = XMoveResizeWindow(display, full, 0, 0, size.w, size.h);
        _ = XMapWindow(display, full);
        _ = XRaiseWindow(display, full);
        _ = XSetInputFocus(display, full, RevertToPointerRoot, CurrentTime);
        return;
    }
    if (status_bar != 0 and cfg.bar_height > 0) _ = XMapWindow(display, status_bar);
    for (wins) |win| _ = XSetWindowBorderWidth(display, win, cfg.border_width);
    if (wins.len == 0) {
        _ = XSetInputFocus(
            display,
            root,
            RevertToPointerRoot,
            CurrentTime,
        );
        return;
    }

    const scr = getScreenSize(display, root);
    const top_offset: c_uint = if (cfg.bar_height == 0) 0 else cfg.bar_height +| 16;
    if (scr.h <= top_offset) return;
    const usable_h = scr.h - top_offset;

    if (focus_mode) {
        for (wins, 0..) |win, i| {
            if (i == focused_idx) {
                _ = XMapWindow(display, win);
                _ = XSetWindowBorder(display, win, cfg.active_color);
                const inset: u64 = 2 * (@as(u64, cfg.focus_margin) + @as(u64, cfg.border_width));
                if (scr.w > inset and usable_h > inset) {
                    _ = XMoveResizeWindow(
                        display,
                        win,
                        @intCast(cfg.focus_margin),
                        @intCast(top_offset + cfg.focus_margin),
                        scr.w - (cfg.focus_margin * 2) - (cfg.border_width * 2),
                        usable_h - (cfg.focus_margin * 2) - (cfg.border_width * 2),
                    );
                }
                _ = XSetInputFocus(display, win, RevertToPointerRoot, CurrentTime);
            } else {
                _ = XUnmapWindow(display, win);
            }
        }
        return;
    }

    const count: c_uint = @intCast(wins.len);
    const total_gaps: u64 = @as(u64, cfg.gap) * (@as(u64, count) + 1);
    const borders: u64 = 2 * @as(u64, cfg.border_width);
    const vertical_inset: u64 = 2 * @as(u64, cfg.gap) + borders;
    if (scr.w <= total_gaps or usable_h <= vertical_inset) return;

    const tile_w: c_uint = @intCast((scr.w - total_gaps) / count);
    if (tile_w <= borders) return;
    const tile_h: c_uint = @intCast(usable_h - vertical_inset);

    for (wins, 0..) |win, i| {
        _ = XMapWindow(display, win);
        const is_focused = (i == focused_idx);
        _ = XSetWindowBorder(display, win, if (is_focused) cfg.active_color else cfg.inactive_color);

        const idx: c_uint = @intCast(i);
        const pos_x: c_int = @intCast(cfg.gap + idx * (tile_w + cfg.gap));
        const pos_y: c_int = @intCast(top_offset + cfg.gap);

        _ = XMoveResizeWindow(
            display,
            win,
            pos_x,
            pos_y,
            tile_w - (cfg.border_width * 2),
            tile_h,
        );
    }

    _ = XSetInputFocus(display, wins[@min(focused_idx, wins.len - 1)], RevertToPointerRoot, CurrentTime);
}

fn bufPrintZCompat(
    buffer: []u8,
    comptime fmt: []const u8,
    args: anytype,
) ![:0]u8 {
    if (buffer.len == 0) return error.NoSpaceLeft;

    const result = try std.fmt.bufPrint(
        buffer[0 .. buffer.len - 1],
        fmt,
        args,
    );

    buffer[result.len] = 0;
    return buffer[0..result.len :0];
}

// Null-terminated formatting compatibility helper.
fn compatBufPrintZ(
    buffer: []u8,
    comptime format: []const u8,
    args: anytype,
) ![:0]u8 {
    if (buffer.len == 0)
        return error.NoSpaceLeft;

    const result = try std.fmt.bufPrint(
        buffer[0 .. buffer.len - 1],
        format,
        args,
    );

    buffer[result.len] = 0;
    return buffer[0..result.len :0];
}
