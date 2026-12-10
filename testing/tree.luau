local fs = require("@lune/fs")
local serde = require("@lune/serde")

local tree = {}

local CODE_SUFFIXES = { ".lua", ".luau" }

local function isCode(name: string): boolean
    for _, suffix in CODE_SUFFIXES do
        if name:sub(-#suffix) == suffix then
            return true
        end
    end
    return false
end

local function stripCode(name: string): string
    return (name:gsub("%.luau?$", ""))
end

local function removeModule(path: string)
    for _, candidate in { path, path .. ".lua", path .. ".luau" } do
        if fs.isDir(candidate) then
            fs.removeDir(candidate)
        elseif fs.isFile(candidate) then
            fs.removeFile(candidate)
        end
    end
end

local function copyCode(from: string, to: string)
    fs.writeDir(to)
    for _, name in fs.readDir(from) do
        local source = from .. "/" .. name
        if fs.isDir(source) then
            copyCode(source, to .. "/" .. name)
        elseif isCode(name) then
            fs.copy(source, to .. "/" .. name, true)
        end
    end
end

local function loadProject(file: string): { [string]: any }
    return serde.decode("json", fs.readFile(file))
end

local function buildNode(node: { [string]: any }, projectDir: string, out: string)
    local path = node["$path"]
    if type(path) == "string" then
        local source = projectDir .. "/" .. path
        if fs.isDir(source) and fs.isFile(source .. "/default.project.json") then
            buildNode(loadProject(source .. "/default.project.json").tree, source, out)
        elseif fs.isDir(source) then
            copyCode(source, out)
        elseif fs.isFile(source) and isCode(source) then
            local extension = source:match("%.luau?$") :: string
            fs.copy(source, out .. extension, true)
        else
            fs.writeDir(out)
        end
    end

    for key, child in node do
        if type(key) == "string" and key:sub(1, 1) ~= "$" and type(child) == "table" then
            buildNode(child, projectDir, out .. "/" .. key)
        end
    end
end

local function overlay(from: string, to: string)
    for _, name in fs.readDir(from) do
        local source = from .. "/" .. name
        local target = to .. "/" .. name
        if fs.isDir(source) then
            fs.writeDir(target)
            overlay(source, target)
        elseif isCode(name) then
            removeModule(to .. "/" .. stripCode(name))
            fs.copy(source, target, true)
        end
    end
end

function tree.build(project: string, out: string, stubs: string?)
    if fs.isDir(out) then
        fs.removeDir(out)
    end
    buildNode(loadProject(project).tree, project:match("^(.*)/[^/]*$") or ".", out)
    if stubs and fs.isDir(stubs) then
        overlay(stubs, out)
    end
end

return tree
