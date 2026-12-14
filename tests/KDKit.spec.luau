local fs = require("@lune/fs")
local spec = require("@testing/spec")

local describe, it, expect = spec.describe, spec.it, spec.expect

local function modulesOnDisk(dir: string, prefix: string, out: { string })
    for _, name in fs.readDir(dir) do
        local path = `{dir}/{name}`
        if fs.isDir(path) then
            table.insert(out, prefix .. name)
            modulesOnDisk(path, `{prefix}{name}/`, out)
        else
            local module = name:match("^(.+)%.luau?$")
            if module and module ~= "init" then
                table.insert(out, prefix .. module)
            end
        end
    end
end

describe("KDKit root", function()
    it("waits for every module before the game has loaded", function()
        local source = fs.readFile("KDKit/init.lua")
        local block = assert(source:match("local MODULES = (%b{})"), "MODULES not found in KDKit/init.lua")
        local listed: { string } = {}
        for path in block:gmatch('"([^"]+)"') do
            table.insert(listed, path)
        end

        local onDisk: { string } = {}
        modulesOnDisk("KDKit", "", onDisk)
        table.sort(listed)
        table.sort(onDisk)
        expect(listed).toEqual(onDisk)
    end)
end)
