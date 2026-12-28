-- Print a preset: lua tests/show_preset.lua CLASS spec level tier
-- e.g.  lua tests/show_preset.lua DRUID bear 16 value
package.path = "./tests/?.lua;" .. package.path
require("wow_stub")
local ns = {}
for _, file in ipairs({ "BuffSentinel.lua", "Presets.lua" }) do assert(loadfile(file))("BuffSentinel", ns) end
local BS = ns.BS

local class, spec, level, tier = arg[1] or "DRUID", arg[2] or "bear", tonumber(arg[3]) or 16, arg[4] or "value"
print(("%s %s, level %d, %s"):format(class, spec, level, BS.PRESET_TIER_LABEL[tier] or tier))
for _, r in ipairs(BS:BuildPreset(class, spec, level, tier)) do
    print(("  %-18s %-6s item %-7d (level %d)"):format(r.line, r.type, r.id, r.req))
end
