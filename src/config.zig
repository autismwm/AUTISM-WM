const std = @import("std");

pub const Action = union(enum) {
    spawn: []const []const u8,
    toggle_focus_mode,
    close_active,
    cycle_focus: isize,
    reload_config,
    quit_wm,
};

pub const Keybind = struct {
    keysym: c_ulong,
    action: Action,
};

pub const Config = struct {
    border_width: c_uint = 3,
    active_color: c_ulong = 0x7AA2F7,
    inactive_color: c_ulong = 0x24283B,
    bg_color: c_ulong = 0x1A1B26,
    bar_height: c_uint = 28,
    bar_bg_color: c_ulong = 0x16161E,
    bar_fg_color: c_ulong = 0xA9B1D6,
    gap: c_uint = 12,
    focus_margin: c_uint = 48,
    debounce_ms: c_ulong = 250,
    focus_follows_mouse: bool = false,
    binds: std.ArrayList(Keybind) = .empty,

    pub fn load(allocator: std.mem.Allocator, io: std.Io) !Config {
        var cfg = Config{};

        const content = std.Io.Dir.cwd().readFileAlloc(io, "autism.conf", allocator, .limited(64 * 1024)) catch blk: {
            const home = std.c.getenv("HOME") orelse break :blk null;
            const home_slice = std.mem.span(home);
            const path = try std.fs.path.join(allocator, &.{ home_slice, ".config", "autism-wm", "autism.conf" });
            defer allocator.free(path);
            break :blk std.Io.Dir.cwd().readFileAlloc(io, path, allocator, .limited(64 * 1024)) catch null;
        };

        if (content) |text| {
            defer allocator.free(text);
            try cfg.parseDsl(allocator, text);
        }

        if (cfg.binds.items.len == 0) {
            try cfg.loadDefaults(allocator);
        }

        return cfg;
    }

    pub fn deinit(self: *Config, allocator: std.mem.Allocator) void {
        for (self.binds.items) |b| {
            switch (b.action) {
                .spawn => |argv| {
                    for (argv) |arg| allocator.free(arg);
                    allocator.free(argv);
                },
                else => {},
            }
        }
        self.binds.deinit(allocator);
    }

    fn parseDsl(self: *Config, allocator: std.mem.Allocator, text: []const u8) !void {
        var lines = std.mem.splitScalar(u8, text, '\n');
        while (lines.next()) |raw_line| {
            const line = std.mem.trim(u8, raw_line, " \t\r");
            if (line.len == 0 or line[0] == '#') continue;

            const eq_idx = std.mem.indexOfScalar(u8, line, '=') orelse continue;
            const key = std.mem.trim(u8, line[0..eq_idx], " \t");
            const val = std.mem.trim(u8, line[eq_idx + 1 ..], " \t");

            if (std.mem.eql(u8, key, "border_width")) {
                self.border_width = std.fmt.parseInt(c_uint, val, 10) catch self.border_width;
            } else if (std.mem.eql(u8, key, "bar_height")) {
                self.bar_height = std.fmt.parseInt(c_uint, val, 10) catch self.bar_height;
            } else if (std.mem.eql(u8, key, "gap")) {
                self.gap = std.fmt.parseInt(c_uint, val, 10) catch self.gap;
            } else if (std.mem.eql(u8, key, "focus_margin")) {
                self.focus_margin = std.fmt.parseInt(c_uint, val, 10) catch self.focus_margin;
            } else if (std.mem.eql(u8, key, "debounce_ms")) {
                self.debounce_ms = std.fmt.parseInt(c_ulong, val, 10) catch self.debounce_ms;
            } else if (std.mem.eql(u8, key, "focus_follows_mouse")) {
                if (std.ascii.eqlIgnoreCase(val, "true") or std.mem.eql(u8, val, "1")) {
                    self.focus_follows_mouse = true;
                } else if (std.ascii.eqlIgnoreCase(val, "false") or std.mem.eql(u8, val, "0")) {
                    self.focus_follows_mouse = false;
                }
            } else if (std.mem.eql(u8, key, "active_color")) {
                self.active_color = parseHexColor(val) orelse self.active_color;
            } else if (std.mem.eql(u8, key, "inactive_color")) {
                self.inactive_color = parseHexColor(val) orelse self.inactive_color;
            } else if (std.mem.eql(u8, key, "background_color")) {
                self.bg_color = parseHexColor(val) orelse self.bg_color;
            } else if (std.mem.eql(u8, key, "bar_bg_color")) {
                self.bar_bg_color = parseHexColor(val) orelse self.bar_bg_color;
            } else if (std.mem.eql(u8, key, "bar_fg_color")) {
                self.bar_fg_color = parseHexColor(val) orelse self.bar_fg_color;
            } else if (std.mem.eql(u8, key, "bind")) {
                try self.parseBind(allocator, val);
            }
        }
    }

    fn parseBind(self: *Config, allocator: std.mem.Allocator, expr: []const u8) !void {
        const arrow_idx = std.mem.indexOf(u8, expr, "->") orelse return;
        const key_str = std.mem.trim(u8, expr[0..arrow_idx], " \t");
        const act_str = std.mem.trim(u8, expr[arrow_idx + 2 ..], " \t");

        const keysym = parseKeySym(key_str) orelse return;

        if (std.mem.eql(u8, act_str, "focus_mode")) {
            try self.binds.append(allocator, .{ .keysym = keysym, .action = .toggle_focus_mode });
        } else if (std.mem.eql(u8, act_str, "close_window")) {
            try self.binds.append(allocator, .{ .keysym = keysym, .action = .close_active });
        } else if (std.mem.eql(u8, act_str, "focus_next")) {
            try self.binds.append(allocator, .{ .keysym = keysym, .action = .{ .cycle_focus = 1 } });
        } else if (std.mem.eql(u8, act_str, "focus_prev")) {
            try self.binds.append(allocator, .{ .keysym = keysym, .action = .{ .cycle_focus = -1 } });
        } else if (std.mem.eql(u8, act_str, "reload")) {
            try self.binds.append(allocator, .{ .keysym = keysym, .action = .reload_config });
        } else if (std.mem.eql(u8, act_str, "quit_wm")) {
            try self.binds.append(allocator, .{ .keysym = keysym, .action = .quit_wm });
        } else if (std.mem.startsWith(u8, act_str, "spawn ")) {
            const cmd_part = std.mem.trim(u8, act_str["spawn ".len..], " \t");
            var args: std.ArrayList([]const u8) = .empty;
            var it = std.mem.tokenizeAny(u8, cmd_part, " \t");
            while (it.next()) |tok| {
                try args.append(allocator, try allocator.dupe(u8, tok));
            }
            if (args.items.len > 0) {
                try self.binds.append(allocator, .{
                    .keysym = keysym,
                    .action = .{ .spawn = try args.toOwnedSlice(allocator) },
                });
            }
        }
    }

    fn loadDefaults(self: *Config, allocator: std.mem.Allocator) !void {
        const default_dsl =
            \\bind = t -> spawn kitty
            \\bind = b -> spawn firefox
            \\bind = l -> spawn dmenu_run
            \\bind = f -> focus_mode
            \\bind = q -> close_window
            \\bind = j -> focus_next
            \\bind = k -> focus_prev
            \\bind = r -> reload
            \\bind = escape -> quit_wm
        ;
        try self.parseDsl(allocator, default_dsl);
    }
};

fn parseHexColor(str: []const u8) ?c_ulong {
    const clean = if (str.len > 0 and str[0] == '#') str[1..] else str;
    return std.fmt.parseInt(c_ulong, clean, 16) catch null;
}

fn parseKeySym(key: []const u8) ?c_ulong {
    if (key.len == 1) {
        const ch = std.ascii.toLower(key[0]);
        if (ch >= 'a' and ch <= 'z') return @as(c_ulong, ch);
        if (ch >= '0' and ch <= '9') return @as(c_ulong, ch);
    }
    if (std.ascii.eqlIgnoreCase(key, "return") or std.ascii.eqlIgnoreCase(key, "enter")) return 0xff0d;
    if (std.ascii.eqlIgnoreCase(key, "space")) return 0x0020;
    if (std.ascii.eqlIgnoreCase(key, "escape") or std.ascii.eqlIgnoreCase(key, "esc")) return 0xff1b;
    return null;
}
