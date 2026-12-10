--[[
    Heavily inspired by Nevermore's `Maid`, if that wasn't obvious.
    The API is pretty simple:
    ```lua
    local maid = Maid.new()
    maid:give(Instance.new("Part", workspace))
    maid:clean() -- destroys the part
    ```
    `maid:clean()` also cleans tasks given to the maid by cleanups while it runs, so the maid is empty afterwards.
--]]

local RunService = game:GetService("RunService")
local Utils = require("./Utils")

type MaidImpl = {
    __index: MaidImpl,
    new: () -> Maid,
    isTaskValid: (any) -> boolean,
    has: (Maid, any) -> boolean,
    give: <T>(Maid, T) -> T,
    remove: (Maid, any) -> (),
    removeAll: (Maid) -> (),
    clean: (Maid, any, boolean?) -> (),
    -- aliases of `clean`:
    destroy: (Maid, any, boolean?) -> (),
    disconnect: (Maid, any, boolean?) -> (),
    Destroy: (Maid, any, boolean?) -> (),
    Disconnect: (Maid, any, boolean?) -> (),
}
export type Maid = typeof(setmetatable(
    {} :: {
        tasks: { [any]: boolean },
        RBXScriptConnectionTasks: { [RBXScriptConnection]: boolean },
    },
    {} :: MaidImpl
))

local Maid = {} :: MaidImpl
Maid.__index = Maid

function Maid.isTaskValid(task): boolean
    if typeof(task) == "Instance" or typeof(task) == "RBXScriptConnection" or Utils.callable(task) then
        return true
    elseif Utils.callable(Utils.getattr(task, "clean")) or Utils.callable(Utils.getattr(task, "Clean")) then
        return true
    elseif Utils.callable(Utils.getattr(task, "destroy")) or Utils.callable(Utils.getattr(task, "Destroy")) then
        return true
    elseif Utils.callable(Utils.getattr(task, "disconnect")) or Utils.callable(Utils.getattr(task, "Disconnect")) then
        return true
    end

    return false
end

function Maid.new()
    local self = setmetatable({ tasks = {}, RBXScriptConnectionTasks = {} }, Maid) :: Maid
    return self
end

function Maid:has(task)
    return not not (self.tasks[task] or self.RBXScriptConnectionTasks[task])
end

function Maid:give<T>(task: T): T
    if typeof(task) == "RBXScriptConnection" then
        self.RBXScriptConnectionTasks[task] = true
    elseif Maid.isTaskValid(task) then
        self.tasks[task] = true
    else
        error(("[KDKit.Maid] Invalid task `%s`"):format(Utils.repr(task)))
    end

    return task
end

function Maid:remove(task)
    self.tasks[task] = nil
    self.RBXScriptConnectionTasks[task] = nil
end

function Maid:removeAll()
    table.clear(self.tasks)
    table.clear(self.RBXScriptConnectionTasks)
end

function Maid:clean(task, skipDebugProfile)
    if not skipDebugProfile then
        debug.profilebegin("Maid:clean()")
    end

    if task == nil then
        while true do
            task = next(self.RBXScriptConnectionTasks)
            if task then
                self:clean(task, true)
                continue
            end

            task = next(self.tasks)
            if task then
                self:clean(task, true)
                continue
            end

            break
        end
        if not skipDebugProfile then
            debug.profileend()
        end
        return
    end

    if not self:has(task) then
        if not skipDebugProfile then
            debug.profileend()
        end

        local msg = ("[KDKit.Maid] Never received or already cleaned the task `%s`. Doing nothing."):format(
            Utils.repr(task)
        )
        if RunService:IsStudio() then
            error(msg)
        else
            warn(msg)
        end

        return
    end
    self:remove(task)

    local kind = typeof(task)
    local s, r = Utils.try(function()
        if kind == "RBXScriptConnection" then
            (task :: RBXScriptConnection):Disconnect()
            return
        elseif kind == "Instance" then
            (task :: Instance):Destroy()
            return
        end

        coroutine.wrap(function()
            local t: any = task
            if Utils.callable(Utils.getattr(t, "destroy")) then
                t:destroy()
            elseif Utils.callable(Utils.getattr(t, "clean")) then
                t:clean()
            elseif Utils.callable(Utils.getattr(t, "Disconnect")) then
                t:Disconnect()
            elseif Utils.callable(Utils.getattr(t, "disconnect")) then
                t:disconnect()
            elseif Utils.callable(Utils.getattr(t, "Destroy")) then
                t:Destroy()
            elseif Utils.callable(Utils.getattr(t, "Clean")) then
                t:Clean()
            elseif Utils.callable(t) then
                t()
            else
                error("[KDKit.Maid] Failed to resolve task cleaning method.")
            end
        end)()
    end):result()

    if not s then
        warn(("[KDKit.Maid] Failed to clean task `%s` due to callback error:\n%s"):format(Utils.repr(task), r))
    end

    if not skipDebugProfile then
        debug.profileend()
    end
end
Maid.destroy = Maid.clean
Maid.disconnect = Maid.clean
Maid.Destroy = Maid.clean
Maid.Disconnect = Maid.clean

return Maid
