const std = @import("std");
extern "c" fn puts([*:0]const u8) c_int;
extern "c" fn printf([*:0]const u8, ...) c_int;
extern "c" fn fgets([*]u8, c_int, *anyopaque) ?[*:0]u8;
extern "c" var stdin: *anyopaque;
extern "c" fn fflush(?*anyopaque) c_int;
extern "c" fn time(?*c_long) c_long;
extern "c" fn localtime(*const c_long) ?*anyopaque;
extern "c" fn strftime([*]u8, usize, [*:0]const u8, *anyopaque) usize;
extern "c" fn getenv([*:0]const u8) ?[*:0]const u8;
extern "c" fn opendir([*:0]const u8) ?*anyopaque;
extern "c" fn closedir(*anyopaque) c_int;
const Dirent = extern struct { ino: u64, off: i64, reclen: u16, kind: u8, name: [256]u8 };
extern "c" fn readdir(*anyopaque) ?*Dirent;
fn contains(s: []const u8, q: []const u8) bool {
    if (q.len > s.len) return false;
    for (0..s.len - q.len + 1) |i| if (std.ascii.eqlIgnoreCase(s[i..][0..q.len], q)) return true;
    return false;
}
fn find(path: [:0]const u8, q: []const u8, depth: usize, budget: *usize, hits: *usize) void {
    if (depth > 12 or budget.* == 0 or hits.* >= 30) return;
    const d = opendir(path.ptr) orelse return;
    defer _ = closedir(d);
    while (readdir(d)) |e| {
        if (budget.* == 0 or hits.* >= 30) return;
        budget.* -= 1;
        const name = std.mem.sliceTo(&e.name, 0);
        if (name.len == 0 or name[0] == '.') continue;
        var buf: [4096]u8 = undefined;
        const full = std.fmt.bufPrint(&buf, "{s}/{s}", .{ path, name }) catch continue;
        if (full.len == buf.len) continue;
        buf[full.len] = 0;
        const z = buf[0..full.len :0];
        if (contains(name, q)) {
            _ = printf("%s\n", z.ptr);
            hits.* += 1;
        }
        if (e.kind == 4) find(z, q, depth + 1, budget, hits);
    }
}
const Intent = enum { time, date, find, repeat, hello, help, quit, unknown };
fn parse(q: []const u8) Intent {
    var tokens = std.mem.tokenizeAny(u8, q, " \t?!.,");
    const first = tokens.next() orelse return .unknown;
    if (std.ascii.eqlIgnoreCase(first, "find")) return .find;
    if (std.ascii.eqlIgnoreCase(q, "again")) return .repeat;
    if (std.ascii.eqlIgnoreCase(q, "quit")) return .quit;
    if (contains(q, "time")) return .time;
    if (contains(q, "date") or contains(q, "day")) return .date;
    if (std.ascii.eqlIgnoreCase(first, "hello") or std.ascii.eqlIgnoreCase(first, "hi")) return .hello;
    if (contains(q, "help")) return .help;
    return .unknown;
}
pub fn main() void {
    _ = puts("Autism Intelligence | Local assistant | Type help or quit.");
    var buf: [4096]u8 = undefined;
    var last: [4096]u8 = undefined;
    var last_len: usize = 0;
    while (true) {
        _ = printf("> ");
        _ = fflush(null);
        const line = fgets(&buf, buf.len, stdin) orelse break;
        const q = std.mem.trim(u8, std.mem.span(line), " \r\n\t");
        var intent = parse(q);
        var arg = q;
        if (intent == .repeat and last_len > 0) {
            arg = last[0..last_len];
            intent = parse(arg);
        } else if (intent != .repeat and q.len > 0) {
            @memcpy(last[0..q.len], q);
            last_len = q.len;
        }
        switch (intent) {
            .quit => break,
            .time, .date => {
                const now = time(null);
                if (localtime(&now)) |tm| {
                    var out: [128]u8 = undefined;
                    if (strftime(&out, out.len, if (intent == .time) "%I:%M %p" else "%A, %B %d, %Y", tm) > 0) _ = puts(@ptrCast(&out));
                }
            },
            .find => {
                const term = std.mem.trim(u8, arg[4..], " ");
                if (term.len == 0) {
                    _ = puts("Type find followed by a filename or part of one.");
                    continue;
                }
                if (getenv("HOME")) |home| {
                    var budget: usize = 50000;
                    var hits: usize = 0;
                    find(std.mem.span(home), term, 0, &budget, &hits);
                    _ = printf("%zu matches (limited search).\n", hits);
                }
            },
            .hello => {
                _ = puts("Hello! How can I help with your desktop?");
            },
            .help => {
                _ = puts("Ask for time, date, find NAME, again, or quit.");
            },
            else => {
                _ = puts("I don't understand that yet. Type help for supported requests.");
            },
        }
    }
}
