const std = @import("std");
const P = *anyopaque;
extern "c" fn gtk_css_provider_new() P;
extern "c" fn gtk_css_provider_load_from_data(P, [*:0]const u8, isize, ?P) c_int;
extern "c" fn gdk_screen_get_default() P;
extern "c" fn gtk_style_context_add_provider_for_screen(P, P, c_uint) void;
extern "c" fn gtk_widget_set_name(P, [*:0]const u8) void;
extern "c" fn gtk_widget_set_no_show_all(P, c_int) void;
extern "c" fn gtk_widget_show(P) void;
extern "c" fn gtk_window_set_resizable(P, c_int) void;
extern "c" fn gtk_button_set_alignment(P, f32, f32) void;
extern "c" fn gtk_window_resize(P, c_int, c_int) void;
var popup: P = undefined;
const css = "window#autism-search { background-color: #172131; color: #edf3ff; border: 1px solid #536780; border-radius: 18px; } entry { background-image: none; background-color: #26364b; color: #edf3ff; border: 1px solid #526780; border-radius: 12px; padding: 12px; font-size: 19px; box-shadow: none; } button { background-image: none; background-color: #202d40; color: #edf3ff; border: 0; border-radius: 9px; padding: 10px 14px; font-size: 15px; box-shadow: none; text-shadow: none; } button:hover, button:focus { background-color: #354c68; }";

extern "c" fn gtk_init(?*c_int, ?*?[*:null]?[*:0]u8) void;
extern "c" fn gtk_window_new(c_int) P;
extern "c" fn gtk_window_set_position(P, c_int) void;
extern "c" fn gtk_window_set_default_size(P, c_int, c_int) void;
extern "c" fn gtk_window_set_decorated(P, c_int) void;
extern "c" fn gtk_window_set_keep_above(P, c_int) void;
extern "c" fn gtk_box_new(c_int, c_int) P;
extern "c" fn gtk_container_add(P, P) void;
extern "c" fn gtk_container_set_border_width(P, c_uint) void;
extern "c" fn gtk_box_pack_start(P, P, c_int, c_int, c_uint) void;
extern "c" fn gtk_entry_new() P;
extern "c" fn gtk_entry_set_placeholder_text(P, [*:0]const u8) void;
extern "c" fn gtk_entry_get_text(P) [*:0]const u8;
extern "c" fn gtk_button_new_with_label([*:0]const u8) P;
extern "c" fn gtk_widget_show_all(P) void;
extern "c" fn gtk_widget_hide(P) void;
extern "c" fn gtk_widget_grab_focus(P) void;
extern "c" fn gtk_main() void;
extern "c" fn gtk_main_quit() void;
extern "c" fn gtk_widget_get_window(P) P;
extern "c" fn gdk_window_get_display(P) P;
extern "c" fn gdk_display_get_default_seat(P) P;
extern "c" fn gdk_seat_grab(P, P, c_uint, c_int, ?P, ?P, ?P, ?P) c_int;
extern "c" fn gdk_seat_ungrab(P) void;
extern "c" fn g_signal_connect_data(P, [*:0]const u8, *const anyopaque, ?P, ?P, c_int) c_ulong;
extern "c" fn gdk_event_get_keyval(P, *c_uint) c_int;
extern "c" fn g_app_info_get_all() ?*List;
extern "c" fn g_app_info_get_display_name(P) [*:0]const u8;
extern "c" fn g_app_info_should_show(P) c_int;
extern "c" fn g_app_info_launch(P, ?P, ?P, ?P) c_int;
extern "c" fn g_list_free_full(?*List, *const anyopaque) void;
extern "c" fn g_object_unref(P) void;
extern "c" fn g_spawn_command_line_async([*:0]const u8, ?P) c_int;
const List = extern struct { data: P, next: ?*List, prev: ?*List };
const Action = struct { name: [*:0]const u8, command: [*:0]const u8 };
const actions = [_]Action{
    .{ .name = "Wi-Fi / Network settings", .command = "nm-connection-editor" },
    .{ .name = "Bluetooth settings", .command = "blueman-manager" },
    .{ .name = "Volume / Audio settings", .command = "pavucontrol" },
    .{ .name = "CPU / RAM / System monitor", .command = "kitty -e htop" },
    .{ .name = "Date / Calendar", .command = "autism-control calendar" },
    .{ .name = "Brightness settings", .command = "autism-control brightness" },
    .{ .name = "Power menu", .command = "autism-control power" },
    .{ .name = "Find files", .command = "autism-control files" },
};
const Item = struct { name: [*:0]const u8, app: ?P = null, command: ?[*:0]const u8 = null, button: P };
var items: [2048]Item = undefined;
var count: usize = 0;
var entry: P = undefined;
var first: ?usize = null;
fn connect(w: P, s: [*:0]const u8, cb: *const anyopaque, data: ?P) void {
    _ = g_signal_connect_data(w, s, cb, data, null, 0);
}
fn quit(_: P, _: ?P) callconv(.c) void {
    gtk_main_quit();
}
fn key(_: P, event: P, _: ?P) callconv(.c) c_int {
    var k: c_uint = 0;
    _ = gdk_event_get_keyval(event, &k);
    if (k == 0xff1b) {
        gtk_main_quit();
        return 1;
    }
    return 0;
}
fn launch(i: usize) void {
    if (items[i].app) |app| {
        _ = g_app_info_launch(app, null, null, null);
    } else if (items[i].command) |cmd| {
        _ = g_spawn_command_line_async(cmd, null);
    }
    gtk_main_quit();
}
fn clicked(_: P, data: ?P) callconv(.c) void {
    launch(@intFromPtr(data.?) - 1);
}
fn activate(_: P, _: ?P) callconv(.c) void {
    if (first) |i| launch(i);
}
fn matches(name: []const u8, q: []const u8) bool {
    if (q.len > name.len) return false;
    for (0..name.len - q.len + 1) |i| {
        if (std.ascii.eqlIgnoreCase(name[i..][0..q.len], q)) return true;
    }
    return false;
}
fn changed(_: P, _: ?P) callconv(.c) void {
    var q = std.mem.trim(u8, std.mem.span(gtk_entry_get_text(entry)), " ");
    if (q.len >= 5 and std.ascii.eqlIgnoreCase(q[0..5], "open ")) q = q[5..];
    first = null;
    var shown: usize = 0;
    for (items[0..count], 0..) |it, i| {
        if (shown < 7 and (if (q.len == 0) (it.command != null or matches(std.mem.span(it.name), "Firefox") or matches(std.mem.span(it.name), "Kitty") or matches(std.mem.span(it.name), "Visual Studio Code")) else matches(std.mem.span(it.name), q))) {
            gtk_widget_show(it.button);
            if (first == null) first = i;
            shown += 1;
        } else gtk_widget_hide(it.button);
    }
    gtk_window_resize(popup, 640, 1);
}
fn add(box: P, name: [*:0]const u8, app: ?P, cmd: ?[*:0]const u8) void {
    if (count == items.len) return;
    const b = gtk_button_new_with_label(name);
    gtk_button_set_alignment(b, 0, 0.5);
    gtk_widget_set_no_show_all(b, 1);
    items[count] = .{ .name = name, .app = app, .command = cmd, .button = b };
    connect(b, "clicked", @ptrCast(&clicked), @ptrFromInt(count + 1));
    gtk_box_pack_start(box, b, 0, 0, 0);
    count += 1;
}
pub fn main() void {
    gtk_init(null, null);
    const provider = gtk_css_provider_new();
    _ = gtk_css_provider_load_from_data(provider, css, -1, null);
    gtk_style_context_add_provider_for_screen(gdk_screen_get_default(), provider, 800);
    g_object_unref(provider);
    const w = gtk_window_new(1);
    popup = w;
    gtk_widget_set_name(w, "autism-search");
    gtk_window_set_resizable(w, 0);
    gtk_window_set_position(w, 1);
    gtk_window_set_default_size(w, 640, 1);
    gtk_window_set_decorated(w, 0);
    gtk_window_set_keep_above(w, 1);
    const box = gtk_box_new(1, 8);
    gtk_container_set_border_width(box, 20);
    gtk_container_add(w, box);
    entry = gtk_entry_new();
    gtk_entry_set_placeholder_text(entry, "Search apps or system actions...");
    gtk_box_pack_start(box, entry, 0, 0, 0);
    const list = g_app_info_get_all();
    var node = list;
    while (node) |n| : (node = n.next) {
        if (g_app_info_should_show(n.data) != 0) add(box, g_app_info_get_display_name(n.data), n.data, null);
    }
    for (actions) |a| add(box, a.name, null, a.command);
    connect(entry, "changed", @ptrCast(&changed), null);
    connect(entry, "activate", @ptrCast(&activate), null);
    connect(w, "destroy", @ptrCast(&quit), null);
    connect(w, "key-press-event", @ptrCast(&key), null);
    changed(entry, null);
    gtk_widget_show_all(w);
    gtk_widget_grab_focus(entry);
    const gw = gtk_widget_get_window(w);
    const seat = gdk_display_get_default_seat(gdk_window_get_display(gw));
    if (gdk_seat_grab(seat, gw, 8, 1, null, null, null, null) != 0) {
        g_list_free_full(list, @ptrCast(&g_object_unref));
        return;
    }
    gtk_main();
    gdk_seat_ungrab(seat);
    g_list_free_full(list, @ptrCast(&g_object_unref));
}
