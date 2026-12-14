--[[
    A group of utility modules based around loading content.
]]
local Preload = {}

-- if there has not been any progress for this many seconds, warn
local WARNING_INTERVAL = 5

-- wait a certain number of seconds for an event to occur
-- returns nil if the event did not return in time
function Preload.waitForEvent(event: RBXScriptSignal, timeout: number): (boolean, any)
    local timeoutAt = os.clock() + timeout
    local returnValue: { any }? = nil

    local connection: RBXScriptConnection?
    connection = event:Once(function(...)
        if returnValue then
            return
        end

        returnValue = { ... }
        if connection then
            connection:Disconnect()
            connection = nil
        end
    end)

    while not returnValue and os.clock() < timeoutAt do
        task.wait()
    end

    if returnValue then
        return true, table.unpack(returnValue)
    elseif connection then
        connection:Disconnect()
    end

    return false
end

-- Waits for an instance to have a certain number of children, which can be specified as the second
-- argument but is by default pulled from the `n` attribute on the instance.
function Preload.ensureChildren(instance: Instance, n: number?): Instance
    local number = n or instance:GetAttribute("n")
    local ref = ("KDKit.Preload.ensureChildren(%s)"):format(instance:GetFullName())

    if type(number) ~= "number" then
        warn(("[KDKit.Preload] Attempted to %s without a numeric `n` attribute. Skipping preload."):format(ref))
        return instance
    end

    while #instance:GetChildren() ~= number do
        if not Preload.waitForEvent(instance.ChildAdded, WARNING_INTERVAL) then
            warn(
                ("[KDKit.Preload] %s is waiting for %d children, but it looks like there are actually %d children."):format(
                    ref,
                    number,
                    #instance:GetChildren()
                )
            )
        end
    end

    return instance
end

-- identical to Preload:ensureDescendants, except it counts the descendants and uses the `N` attribute (uppercase!)
function Preload.ensureDescendants(instance: Instance, N: number?): Instance
    local number = N or instance:GetAttribute("N")
    local ref = ("KDKit.Preload.ensureChildren(%s)"):format(instance:GetFullName())

    if type(number) ~= "number" then
        warn(("[KDKit.Preload] Attempted to %s without a numeric `N` attribute. Skipping preload."):format(ref))
        return instance
    end

    while #instance:GetDescendants() ~= number do
        if not Preload.waitForEvent(instance.DescendantAdded, WARNING_INTERVAL) then
            warn(
                ("[KDKit.Preload] %s is waiting for %d descendants, but it looks like there are actually %d descendants."):format(
                    ref,
                    number,
                    #instance:GetDescendants()
                )
            )
        end
    end

    return instance
end

local gameReady = false

-- Client only. Waits for `game.Loaded`, then for PlayerScripts to hold a copy of every ModuleScript in
-- StarterPlayerScripts (warning and returning after `copyTimeout` seconds), so that string requires
-- into ReplicatedStorage and between modules in PlayerScripts resolve.
function Preload.waitForGame(copyTimeout: number?)
    if gameReady then
        return
    end
    if not game:IsLoaded() then
        game.Loaded:Wait()
    end

    local timeout = copyTimeout or 10
    local source = game:GetService("StarterPlayer"):WaitForChild("StarterPlayerScripts")
    local copies = game:GetService("Players").LocalPlayer:WaitForChild("PlayerScripts")
    local deadline = os.clock() + timeout
    for _, module in source:GetDescendants() do
        if not module:IsA("ModuleScript") then
            continue
        end
        local names: { string } = {}
        local at: Instance = module
        while at ~= source do
            table.insert(names, 1, at.Name)
            at = at.Parent :: Instance
        end
        local copy: Instance = copies
        for _, name in names do
            local child = copy:FindFirstChild(name) or copy:WaitForChild(name, math.max(deadline - os.clock(), 0.1))
            if not child then
                warn(`[KDKit.Preload] PlayerScripts has no copy of {module:GetFullName()} after {timeout}s`)
                gameReady = true
                return
            end
            copy = child
        end
    end
    gameReady = true
end

-- TODO: utilities for preloading content assets

return Preload
