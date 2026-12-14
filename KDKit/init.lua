local RunService = game:GetService("RunService")

local MODULES = {
    "Assembly",
    "Cryptography",
    "Cryptography/base64",
    "Cryptography/sha256",
    "GUI",
    "GUI/Animate",
    "GUI/App",
    "GUI/App/Page",
    "GUI/App/Transition",
    "GUI/App/types",
    "GUI/Button",
    "GUI/Button/Keybind",
    "GUI/Button/LoadingGroup",
    "GUI/Button/LoadingGroups",
    "GUI/Button/state",
    "GUI/Button/types",
    "Humanize",
    "Maid",
    "MemoryStoreMutex",
    "Mixpanel",
    "Mixpanel/Client",
    "Mixpanel/HttpClient",
    "Mouse",
    "Mutex",
    "Preload",
    "Random",
    "ReplicatedValue",
    "Requests",
    "Requests/Request",
    "Requests/Response",
    "Requests/Url",
    "Requests/types",
    "Signal",
    "Time",
    "Utils",
}

-- a client script in ReplicatedFirst can require this before the rest of KDKit has replicated
if RunService:IsClient() and not game:IsLoaded() then
    for _, path in MODULES do
        local instance: Instance = script
        for _, name in path:split("/") do
            instance = instance:WaitForChild(name)
        end
    end
end

local Assembly = require("@self/Assembly")
local Cryptography = require("@self/Cryptography")
local Humanize = require("@self/Humanize")
local Maid = require("@self/Maid")
local MemoryStoreMutex = require("@self/MemoryStoreMutex")
local Mixpanel = require("@self/Mixpanel")
local Mutex = require("@self/Mutex")
local Preload = require("@self/Preload")
local Random = require("@self/Random")
local ReplicatedValue = require("@self/ReplicatedValue")
local Signal = require("@self/Signal")
local Time = require("@self/Time")
local Utils = require("@self/Utils")

export type Assembly = Assembly.Assembly
export type Maid = Maid.Maid
export type MemoryStoreMutex = MemoryStoreMutex.MemoryStoreMutex
export type MixpanelClient = Mixpanel.Client
export type MixpanelProperties = Mixpanel.Properties
export type MixpanelProfileUpdate = Mixpanel.ProfileUpdate
export type MixpanelJson = Mixpanel.JsonValueL
export type Mutex = Mutex.Mutex
export type ReplicatedValue = ReplicatedValue.ReplicatedValue
export type SignalConnection<T...> = Signal.SignalConnection<T...>
export type Signal<T...> = Signal.Signal<T...>

local KDKit = {
    Assembly = Assembly,
    Cryptography = Cryptography,
    Humanize = Humanize,
    Maid = Maid,
    Mixpanel = Mixpanel,
    Mutex = Mutex,
    Preload = Preload,
    Random = Random,
    ReplicatedValue = ReplicatedValue,
    Signal = Signal,
    Time = Time,
    Utils = Utils,
}

if RunService:IsServer() then
    KDKit.MemoryStoreMutex = MemoryStoreMutex
    KDKit.Requests = require("@self/Requests")
else
    KDKit.GUI = require("@self/GUI")
    KDKit.Mouse = require("@self/Mouse")
end

local starting = false
local started = false
local waitingForStart: { thread } = {}

function KDKit.start()
    assert(not starting, "[KDKit] Already started.")
    starting = true

    if RunService:IsServer() then
        Assembly.start()
        ReplicatedValue.start()
        Time.start()
        MemoryStoreMutex.start()
    else
        ReplicatedValue.start()
        Time.start()
        KDKit.GUI.start()
        KDKit.Mouse.updateIcon()
    end

    started = true
    for _, thread in waitingForStart do
        task.defer(thread)
    end
    table.clear(waitingForStart)
end

function KDKit.isStarted(): boolean
    return started
end

function KDKit.waitForStart()
    if not started then
        table.insert(waitingForStart, coroutine.running())
        coroutine.yield()
    end
end

return KDKit
