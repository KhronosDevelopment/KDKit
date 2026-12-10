local RunService = game:GetService("RunService")

local Assembly = require(script:WaitForChild("Assembly"))
local Cryptography = require(script:WaitForChild("Cryptography"))
local Humanize = require(script:WaitForChild("Humanize"))
local Maid = require(script:WaitForChild("Maid"))
local MemoryStoreMutex = require(script:WaitForChild("MemoryStoreMutex"))
local Mixpanel = require(script:WaitForChild("Mixpanel"))
local Mutex = require(script:WaitForChild("Mutex"))
local Preload = require(script:WaitForChild("Preload"))
local Random = require(script:WaitForChild("Random"))
local ReplicatedValue = require(script:WaitForChild("ReplicatedValue"))
local Signal = require(script:WaitForChild("Signal"))
local Time = require(script:WaitForChild("Time"))
local Utils = require(script:WaitForChild("Utils"))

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
    KDKit.Requests = require(script:WaitForChild("Requests"))
else
    KDKit.GUI = require(script:WaitForChild("GUI"))
    KDKit.Mouse = require(script:WaitForChild("Mouse"))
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
