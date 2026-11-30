"""Rewrite the bulky Database/ files in the compact form the client loads fast.

The client parses every file in the .toc at each login, all five languages
included, and keeps what they build for the session. Written out one field per
line that was 38 MB of source and over 100 MB of live tables. This keeps the
same content in three cheaper shapes:

  * structural tables (units, objects, items, quests, refloot): one record per
    line, lists written positionally so they land in a table's array part
    instead of its far larger hash part. Item records with no relation at all
    are left out -- every reader treats a missing record and an empty one alike.
  * per-language text (quests, items, units, objects): one long string per
    file in UnrealQuestData.packed, "id<TAB>text" per line. Data/Database.lua
    decodes a table the first time that language is asked for, so a language
    nobody reads costs one string instead of thousands of objects.
  * patrol routes: one string per route, decoded when its creature is drawn.
    Coordinates are stored as integer hundredths, so decoding never depends on
    the C library's decimal separator.

The tool reads either form, so after editing or re-syncing a file in the plain
`UnrealQuestData["name"] = { ... }` form just run it again:

    python tools/pack_database.py
"""
import os

try:
    from lupa.lua51 import LuaRuntime
except ImportError:
    from lupa import LuaRuntime

HERE = os.path.dirname(os.path.abspath(__file__))
ADDON = os.path.dirname(HERE)
DATABASE = os.path.join(ADDON, "Database")

STRUCTURAL = ["units", "objects", "items", "quests", "refloot"]
TEXT = ["quests", "items", "units", "objects"]
LOCALES = ["enUS", "esES", "frFR", "ruRU", "zhCN"]
ROUTES = ["EasternKingdoms", "Kalimdor"]

LUA = r"""
local out = {}

function out.load(source, name)
    local chunk, err = (loadstring or load)(source, name)
    if not chunk then error(err) end
    chunk()
end

function out.keys(t)
    local keys = {}
    for key in pairs(t) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b)
        if type(a) == type(b) then return a < b end
        return type(a) == "number"
    end)
    return keys
end

-- Shortest text that reads back as exactly the same number.
function out.number(value)
    local text = string.format("%.14g", value)
    if tonumber(text) ~= value then text = string.format("%.17g", value) end
    return text
end

function out.value(v)
    local kind = type(v)
    if kind == "number" then return out.number(v) end
    if kind == "boolean" then return tostring(v) end
    if kind == "string" then
        if string.find(v, '["\\\r\n]') then error("unsupported string: " .. v) end
        return '"' .. v .. '"'
    end
    if kind ~= "table" then error("unsupported value: " .. kind) end
    local keys = out.keys(v)
    local parts = {}
    local list = true
    for index, key in ipairs(keys) do
        if key ~= index then list = false end
    end
    for index, key in ipairs(keys) do
        local text = out.value(v[key])
        if list then
            parts[index] = text
        elseif type(key) == "number" then
            parts[index] = "[" .. out.number(key) .. "]=" .. text
        else
            parts[index] = '["' .. key .. '"]=' .. text
        end
    end
    return "{" .. table.concat(parts, ",") .. "}"
end

function out.structural(name, dropEmpty)
    local lines = {}
    local t = UnrealQuestData[name]
    for _, id in ipairs(out.keys(t)) do
        if not (dropEmpty and type(t[id]) == "table" and next(t[id]) == nil) then
            lines[#lines + 1] = "[" .. out.number(id) .. "]=" .. out.value(t[id]) .. ","
        end
    end
    return table.concat(lines, "\n")
end

local function Escape(text)
    if text == nil then return "\\-" end
    text = string.gsub(text, "\\", "\\\\")
    if string.find(text, "[\001-\031]") or string.find(text, "]]", 1, true)
        or string.find(text, "[[", 1, true) then
        error("text cannot be packed: " .. text)
    end
    return text
end

function out.text(name, quest)
    local lines = {}
    local t = UnrealQuestData[name]
    for _, id in ipairs(out.keys(t)) do
        local row = t[id]
        if quest then
            row = Escape(row.T) .. "\t" .. Escape(row.O) .. "\t" .. Escape(row.D)
        else
            row = Escape(row)
        end
        lines[#lines + 1] = out.number(id) .. "\t" .. row
    end
    return table.concat(lines, "\n")
end

local function Hundredths(value)
    local scaled = math.floor(value * 100 + 0.5)
    if scaled / 100 ~= value then return nil end
    return string.format("%d", scaled)
end

function out.route(route)
    if type(route) == "string" then return route end
    local meta = {}
    for _, key in ipairs(out.keys(route)) do
        if key ~= "zones" and type(route[key]) ~= "table" then
            meta[#meta + 1] = key .. "=" .. tostring(route[key])
        end
    end
    local zones = {}
    for _, zoneId in ipairs(out.keys(route.zones or {})) do
        local points = {}
        for index, p in ipairs(route.zones[zoneId]) do
            local x, y = Hundredths(p[1]), Hundredths(p[2])
            if #p ~= 6 or not x or not y then error("unexpected route point") end
            -- delay, script and orientation (fields 3-5) are never read.
            points[index] = x .. "," .. y .. "," .. out.number(p[6])
        end
        zones[#zones + 1] = zoneId .. ":" .. table.concat(points, " ")
    end
    return table.concat(meta, " ") .. "|" .. table.concat(zones, ";")
end

function out.routes()
    local lines = {}
    local routes = UnrealQuestData.waypoint_routes
    for _, id in ipairs(out.keys(routes)) do
        local text = out.route(routes[id])
        if string.find(text, '["\\%c]') then error("bad route " .. id) end
        lines[#lines + 1] = "r[" .. id .. ']="' .. text .. '"'
    end
    return table.concat(lines, "\n")
end

return out
"""


def read(path):
    with open(path, encoding="utf-8-sig", newline="") as handle:
        return handle.read().replace("\r\n", "\n")


def header(source):
    lines = []
    for line in source.split("\n"):
        if line.strip() and not line.startswith("--"):
            break
        lines.append(line)
    return "\n".join(lines).rstrip() + "\n"


def main():
    lua = LuaRuntime(unpack_returned_tuples=True)
    tool = lua.execute(LUA)
    tool.load(read(os.path.join(DATABASE, "init.lua")), "init.lua")
    sizes = [0, 0]

    def emit(path, source, body):
        text = header(source) + body + "\n"
        if text != source:
            with open(path, "w", encoding="utf-8", newline="\n") as handle:
                handle.write(text)
        sizes[0] += len(source.encode("utf-8"))
        sizes[1] += len(text.encode("utf-8"))

    for name in STRUCTURAL:
        path = os.path.join(DATABASE, name + ".lua")
        source = read(path)
        tool.load(source, name)
        emit(path, source, 'UnrealQuestData["%s"] = {\n%s\n}' % (
            name, tool.structural(name, name == "items")))

    for locale in LOCALES:
        for name in TEXT:
            path = os.path.join(DATABASE, locale, name + ".lua")
            source = read(path)
            key = name + "_" + locale
            if '.packed["' + key + '"]' in source:
                continue
            tool.load(source, key)
            emit(path, source, 'UnrealQuestData.packed["%s"] = [[\n%s\n]]' % (
                key, tool.text(key, name == "quests")))

    for region in ROUTES:
        path = os.path.join(DATABASE, "Waypoints", region + ".lua")
        source = read(path)
        lua.execute("UnrealQuestData.waypoint_routes = nil")
        tool.load(source, region)
        emit(path, source,
             'UnrealQuestData["waypoint_routes"] = UnrealQuestData["waypoint_routes"] or {}\n'
             'local r = UnrealQuestData["waypoint_routes"]\n' + tool.routes())

    print("Database: %.1f MB -> %.1f MB" % (sizes[0] / 1e6, sizes[1] / 1e6))


if __name__ == "__main__":
    main()
