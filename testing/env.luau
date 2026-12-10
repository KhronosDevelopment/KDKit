--!nolint DeprecatedApi
local DateTime = require("@lune/datetime")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local task = require("@lune/task")

local datatypes = roblox :: any

local env = {}

env.runService = {
    isServer = true,
    isClient = false,
    isStudio = false,
    isRunning = true,
}

local function mul32(a: number, b: number): number
    local aHi, aLo = bit32.rshift(a, 16), bit32.band(a, 0xFFFF)
    return bit32.band(aLo * b + bit32.lshift(bit32.band(aHi * b, 0xFFFF), 16), 0xFFFFFFFF)
end

local function splitmix32(state: number): (number, number)
    state = bit32.band(state + 0x9E3779B9, 0xFFFFFFFF)
    local z = state
    z = bit32.bxor(z, bit32.rshift(z, 16))
    z = mul32(z, 0x85EBCA6B)
    z = bit32.bxor(z, bit32.rshift(z, 13))
    z = mul32(z, 0xC2B2AE35)
    z = bit32.bxor(z, bit32.rshift(z, 16))
    return state, z
end

type FakeRandom = { s: { number } }

local methods = {}

local function next32(self: FakeRandom): number
    local s = self.s
    local result = bit32.band(mul32(bit32.lrotate(mul32(s[2], 5), 7), 9), 0xFFFFFFFF)
    local t = bit32.lshift(s[2], 9)
    s[3] = bit32.bxor(s[3], s[1])
    s[4] = bit32.bxor(s[4], s[2])
    s[2] = bit32.bxor(s[2], s[3])
    s[1] = bit32.bxor(s[1], s[4])
    s[3] = bit32.bxor(s[3], t)
    s[4] = bit32.lrotate(s[4], 11)
    return result
end

local function unit(self: FakeRandom): number
    local hi = bit32.rshift(next32(self), 5)
    local lo = bit32.rshift(next32(self), 6)
    return (hi * 67108864 + lo) / 9007199254740992
end

local RandomMeta = { __index = methods, __type = "Random" }

local function wrap(words: { number }): FakeRandom
    return setmetatable({ s = words }, RandomMeta) :: any
end

local seedCounter = 0

local function newRandom(seed: number?): FakeRandom
    local value: number
    if seed then
        value = seed
    else
        seedCounter += 1
        value = DateTime.now().unixTimestampMillis + seedCounter * 7919
    end
    local s = bit32.band(math.floor(math.abs(value)) % 0x100000000, 0xFFFFFFFF)
    local words: { number } = {}
    for i = 1, 4 do
        local z
        s, z = splitmix32(s)
        words[i] = z
    end
    return wrap(words)
end

function methods.NextNumber(self: FakeRandom, min: number?, max: number?): number
    local a, b = min or 0, max or 1
    return a + (b - a) * unit(self)
end

function methods.NextInteger(self: FakeRandom, min: number, max: number): number
    assert(type(min) == "number" and type(max) == "number", "Random:NextInteger expects two numbers")
    if max < min then
        min, max = max, min
    end
    return min + math.floor(unit(self) * (max - min + 1))
end

function methods.NextUnitVector(self: FakeRandom): any
    while true do
        local x, y, z =
            methods.NextNumber(self, -1, 1), methods.NextNumber(self, -1, 1), methods.NextNumber(self, -1, 1)
        local m = x * x + y * y + z * z
        if m > 1e-6 and m <= 1 then
            return datatypes.Vector3.new(x, y, z).Unit
        end
    end
end

function methods.Shuffle(self: FakeRandom, t: { any })
    for i = #t, 2, -1 do
        local j = methods.NextInteger(self, 1, i)
        t[i], t[j] = t[j], t[i]
    end
end

function methods.Clone(self: FakeRandom): FakeRandom
    return wrap(table.clone(self.s))
end

local RandomClass = table.freeze({ new = newRandom })

local function makeGame()
    local game = roblox.Instance.new("DataModel")

    roblox.implementMethod("HttpService", "JSONEncode", function(_, value)
        return serde.encode("json", value)
    end)
    roblox.implementMethod("HttpService", "JSONDecode", function(_, text)
        return serde.decode("json", text)
    end)
    local guids = newRandom()
    roblox.implementMethod("HttpService", "GenerateGUID", function(_, wrap: boolean?)
        local hex: { string } = {}
        for i = 1, 32 do
            hex[i] = string.format("%X", methods.NextInteger(guids, 0, 15))
        end
        hex[13] = "4"
        local s = table.concat(hex)
        local guid = `{s:sub(1, 8)}-{s:sub(9, 12)}-{s:sub(13, 16)}-{s:sub(17, 20)}-{s:sub(21, 32)}`
        return if wrap == false then guid else "{" .. guid .. "}"
    end)

    local rs = env.runService
    roblox.implementMethod("RunService", "IsServer", function()
        return rs.isServer
    end)
    roblox.implementMethod("RunService", "IsClient", function()
        return rs.isClient
    end)
    roblox.implementMethod("RunService", "IsStudio", function()
        return rs.isStudio
    end)
    roblox.implementMethod("RunService", "IsRunning", function()
        return rs.isRunning
    end)
    roblox.implementMethod("RunService", "IsRunMode", function()
        return rs.isRunning and rs.isServer
    end)
    roblox.implementMethod("RunService", "IsEdit", function()
        return not rs.isRunning
    end)

    return game
end

local CFrameClass = setmetatable({
    new = function(...: any): any
        if select("#", ...) == 7 then
            local x, y, z, qx, qy, qz, qw = ...
            local m = math.sqrt(qx * qx + qy * qy + qz * qz + qw * qw)
            if m > 0 then
                return datatypes.CFrame.new(x, y, z, qx / m, qy / m, qz / m, qw / m)
            end
        end
        return datatypes.CFrame.new(...)
    end,
}, { __index = datatypes.CFrame })

local DATATYPES = {
    "Axes",
    "BrickColor",
    "CFrame",
    "Color3",
    "ColorSequence",
    "ColorSequenceKeypoint",
    "Content",
    "Enum",
    "Faces",
    "Font",
    "Instance",
    "NumberRange",
    "NumberSequence",
    "NumberSequenceKeypoint",
    "PhysicalProperties",
    "Ray",
    "Rect",
    "Region3",
    "Region3int16",
    "UDim",
    "UDim2",
    "Vector2",
    "Vector2int16",
    "Vector3",
    "Vector3int16",
}

function env.install()
    local globals = getfenv(0) :: any
    for _, name in DATATYPES do
        globals[name] = datatypes[name]
    end
    globals.CFrame = CFrameClass

    local started = os.clock()
    globals.task = task
    globals.Random = RandomClass
    globals.time = function()
        return os.clock() - started
    end
    globals.elapsedTime = globals.time
    globals.tick = function()
        return DateTime.now().unixTimestampMillis / 1000
    end

    local debugCopy = table.clone(debug) :: any
    debugCopy.profilebegin = function(_: string) end
    debugCopy.profileend = function() end
    globals.debug = debugCopy

    local game = makeGame()
    globals.game = game
    globals.workspace = game:GetService("Workspace")
    globals.shared = {}
end

return env
