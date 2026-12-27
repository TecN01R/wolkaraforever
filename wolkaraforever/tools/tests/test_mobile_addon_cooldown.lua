-- The Interface mobile add-on's cooldowns (addons/WolkaraRoue/Actions.lua), run outside the
-- game: a spell on cooldown shows the time left, the global cooldown keeps only its sweep, and the
-- text goes when the cooldown ends or is reset. The icon is never grey, like the game's own
-- buttons, also in combat, where the start and duration are secret. The state colours, the red
-- flash of the auto attack, the lit edge and the range dot are the game's (ActionButton.lua).
--
-- usage: luajit test_mobile_addon_cooldown.lua <path to Actions.lua>

local path = assert(arg[1], "usage: luajit test_mobile_addon_cooldown.lua <Actions.lua>")

local now, ticker = 100, nil
GetTime = function() return now end
local frames = {}
CreateFrame = function()
    local frame = {}
    frames[#frames + 1] = frame
    function frame:SetScript(name, fn) self[name] = fn end
    ticker = ticker or frame
    return frame
end
InCombatLockdown = function() return false end

local cooldown = { start = 0, duration = 0, enabled = true }
local ns = {}
ns.T = ns.T or function(text) return text end
function ns.SpellCooldown() return cooldown.start, cooldown.duration, cooldown.enabled, cooldown.onGCD, cooldown.active end
local events = {}
function ns.On(event, fn) events[event] = fn end
assert(loadfile(path))("WolkaraRoue", ns)

local button = {
    icon = { desaturated = false, SetDesaturated = function(self, on) self.desaturated = on end },
    timer = { text = "", SetText = function(self, text) self.text = text end },
    cooldown = { shown = false, SetCooldown = function(self, s, d) self.s, self.d = s, d end,
        Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end },
    GetEntry = function() return { kind = "spell", id = 42 } end,
}
local function Tick(seconds) now = now + seconds; ticker.OnUpdate(ticker, 0.2) end

-- The text: minutes, whole seconds, then tenths in the last three seconds.
assert(ns.CooldownText(75) == "2m" and ns.CooldownText(60) == "1m")
assert(ns.CooldownText(12.2) == "13" and ns.CooldownText(3) == "3")
assert(ns.CooldownText(2.44) == "2.4" and ns.CooldownText(0.05) == "0.1")

-- A ten-second cooldown, three seconds in: sweep and "7", never grey; then it counts down and clears.
cooldown.start, cooldown.duration = 97, 10
ns.UpdateCooldown(button)
assert(button.cooldown.shown and button.cooldown.s == 97 and button.cooldown.d == 10)
assert(button.timer.text == "7" and not button.icon.desaturated)
Tick(4.5)
assert(button.timer.text == "3.0" or button.timer.text == "2.5", button.timer.text)
Tick(3)
assert(button.timer.text == "" and button.icon.desaturated == false, "the cooldown did not clear")

-- The global cooldown keeps its sweep, without a number.
cooldown.start, cooldown.duration = now, 1.5
ns.UpdateCooldown(button)
assert(button.cooldown.shown and button.timer.text == "" and button.icon.desaturated == false)

-- A cooldown reset by the game clears at once.
cooldown.start, cooldown.duration = now, 30
ns.UpdateCooldown(button)
assert(button.timer.text == "30" and not button.icon.desaturated)
cooldown.start, cooldown.duration = 0, 0
ns.UpdateCooldown(button)
assert(not button.cooldown.shown and button.timer.text == "" and not button.icon.desaturated)
Tick(1)
assert(button.timer.text == "")

-- In combat the start and duration are secret: comparing them raises. isActive and isOnGCD never are.
local function Raise() error("attempt to compare a secret value") end
local secret = setmetatable({}, { __lt = Raise, __le = Raise, __sub = Raise, __add = Raise })
C_Spell = { GetSpellCooldownDuration = function() return "duration" end }
button.cooldown.SetCooldownFromDurationObject = function(self, object) self.object = object end
button.cooldown.SetHideCountdownNumbers = function(self, hide) self.hideNumbers = hide end
cooldown.start, cooldown.duration = secret, secret
cooldown.active, cooldown.onGCD = false, nil
button.cooldown.shown = true
ns.UpdateCooldown(button)
assert(not button.cooldown.shown and not button.icon.desaturated, "a ready spell looks disabled in combat")
cooldown.active, cooldown.onGCD = true, true
ns.UpdateCooldown(button)
assert(button.cooldown.shown and button.cooldown.object == "duration" and button.cooldown.hideNumbers and not button.icon.desaturated)
cooldown.onGCD = false
ns.UpdateCooldown(button)
assert(button.cooldown.shown and not button.cooldown.hideNumbers and not button.icon.desaturated)

-- The state: white, blue without enough rage, dark otherwise; the range is a dot of its own.
local function Shown() return { SetShown = function(self, on) self.shown = on end, Show = function(self) self.shown = true end,
    Hide = function(self) self.shown = false end, SetVertexColor = function(self, ...) self.color = { ... } end } end
button.checked, button.flash, button.range = Shown(), Shown(), Shown()
button.icon.SetVertexColor = function(self, r, g, b) self.tint = r .. " " .. g .. " " .. b end
local entry = { kind = "spell", id = 78 }
button.GetEntry = function() return entry end
local usable, noPower, inRange, current = true, false, nil, false
function ns.SpellUsable() return usable, noPower end
function ns.SpellInRange() return inRange end
C_Spell.IsCurrentSpell = function() return current end
C_Spell.IsAutoAttackSpell = function(id) return id == 6603 end
C_Spell.IsAutoRepeatSpell = function(id) return id == 75 and current end
ns.UpdateState(button)
assert(button.icon.tint == "1 1 1" and not button.range.shown and not button.checked.shown and not button.flash.shown)
usable, noPower, inRange = false, true, false
ns.UpdateState(button)
assert(button.icon.tint == "0.5 0.5 1" and button.range.shown and button.range.color[1] == 1, "the range hides the missing rage")
noPower, inRange = false, true
ns.UpdateState(button)
assert(button.icon.tint == "0.4 0.4 0.4" and button.range.shown and button.range.color[1] < 1)
-- A queued move is lit, without a flash; the auto attack is lit and flashes until it stops.
usable, current = true, true
ns.UpdateState(button)
assert(button.checked.shown and not button.flash.shown)
current, entry = false, { kind = "spell", id = 6603 }
ns.UpdateState(button)
assert(not button.checked.shown and not button.flash.shown)
events.PLAYER_ENTER_COMBAT()
ns.UpdateState(button)
assert(button.checked.shown and button.flash.shown)
local flasher = frames[2]
flasher.OnUpdate(flasher, 0.4); assert(not button.flash.shown)
ns.UpdateState(button); assert(not button.flash.shown, "a state update broke the flash")
flasher.OnUpdate(flasher, 0.4); assert(button.flash.shown)
events.PLAYER_LEAVE_COMBAT()
ns.UpdateState(button)
assert(not button.checked.shown and not button.flash.shown)
flasher.OnUpdate(flasher, 0.4); flasher.OnUpdate(flasher, 0.4); assert(not button.flash.shown)
-- A shot that repeats flashes too, and an emptied slot shows nothing.
entry, current = { kind = "spell", id = 75 }, true
ns.UpdateState(button); assert(button.flash.shown and button.checked.shown)
entry = nil
ns.UpdateState(button); assert(not button.flash.shown and not button.checked.shown and not button.range.shown)

print("mobile add-on cooldowns: time left on the spell, never grey, also with combat's secret values, global cooldown untouched, reset clears; blue without rage, red range dot, queued move lit, auto attack flashes: PASS")
