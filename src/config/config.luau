-- Configs are plain JSON, one file per config, in the same shape as a share code:
--   {"Folder":"MyHub","Name":"farm","Version":1,"Config":"{\"AutoFarm\":{\"Value\":true,\"Type\":\"Toggle\"}}"}
-- Config holds the flags as their own JSON string, each one {"Value":...,"Type":...}.
-- Colours are {"Hex":"ff5a5a"}, keybinds are key names, an empty dropdown has no Value.

local CONFIG_VERSION = 1
local function configPath(self, name)
    return self.ConfigFolder .. "/" .. name .. ".json"
end

local function fileApiAvailable()
    return type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"
end

-- Makes every missing folder along the path, so FolderName can be "Hub/Game".
local function ensureFolder(folder)
    if type(isfolder) ~= "function" or type(makefolder) ~= "function" then
        return
    end
    local path = ""
    for segment in tostring(folder):gmatch("[^/\\]+") do
        path = path == "" and segment or path .. "/" .. segment
        -- A file sitting where a folder should be makes makefolder throw;
        -- the write after this is already pcall'd and reports the error.
        local ok, exists = pcall(isfolder, path)
        if not ok or not exists then
            pcall(makefolder, path)
        end
    end
end

local function colorToHex(color)
    return string.format("%02x%02x%02x",
        math.floor(color.R * 255 + 0.5),
        math.floor(color.G * 255 + 0.5),
        math.floor(color.B * 255 + 0.5))
end

local function colorFromValue(value)
    if type(value) == "table" then
        if type(value.Hex) == "string" then
            value = value.Hex
        elseif type(value[1]) == "number" then
            -- Older configs stored { r, g, b } in 0-1.
            return Color3.new(value[1], value[2] or 0, value[3] or 0)
        end
    end
    if type(value) == "string" then
        local r, g, b = value:match("^%s*#?(%x%x)(%x%x)(%x%x)%s*$")
        if r then
            return Color3.fromRGB(tonumber(r, 16), tonumber(g, 16), tonumber(b, 16))
        end
    end
    return nil
end

local function serializeFlag(element)
    local kind = element._type
    local value = element:Get()
    if type(element._saveValue) == "function" then
        value = element:_saveValue()
    end
    if kind == "Keybind" then
        return { Type = kind, Value = value and value.Name or nil }
    elseif kind == "ColorPicker" then
        return { Type = kind, Value = typeof(value) == "Color3" and { Hex = colorToHex(value) } or nil }
    end
    return { Type = kind, Value = value }
end

local function deserializeFlag(element, entry, silent)
    local kind = element._type
    local value = entry.Value
    if kind == "Keybind" then
        element:Set(Library._keyCode(value), silent)
    elseif kind == "ColorPicker" then
        local color = colorFromValue(value)
        if color then
            element:Set(color, silent)
        end
    elseif kind == "Dropdown" then
        -- A dropdown saved with nothing picked has no Value at all.
        element:Set(value, silent)
    elseif kind == "Toggle" then
        if type(value) == "boolean" then
            element:Set(value, silent)
        end
    elseif kind == "Slider" or kind == "Stepper" or kind == "Progress" then
        local number = tonumber(value)
        if number then
            element:Set(number, silent)
        end
    elseif value ~= nil then
        element:Set(value, silent)
    end
end

local function entryMatches(element, entry)
    return type(entry) == "table" and (entry.Type == nil or entry.Type == element._type)
end

-- Flags a config holds but no element has claimed yet are kept here. They are
-- applied when an element with that flag is created and written back on save,
-- so a config survives elements that only exist some of the time.
local function collectFlags(self)
    local data = {}
    if self and self._pendingFlags then
        for flag, pending in pairs(self._pendingFlags) do
            data[flag] = pending.Entry
        end
    end
    local ignore = self and self._ignoreFlags or {}
    for flag in pairs(ignore) do
        data[flag] = nil
    end
    for flag, element in pairs(Library.Flags) do
        if not ignore[flag] and element._type and type(element.Get) == "function" then
            local ok, entry = pcall(serializeFlag, element)
            -- One flag holding something JSON can't store (an Instance, a Color3 in
            -- a text box) is left out with a warning instead of failing the whole save.
            if ok and not pcall(HttpService.JSONEncode, HttpService, entry) then
                ok = false
                Library._warn(('Flag "%s" (%s) holds %s, which a config cannot store. It was left out of the save.'):format(
                    flag, tostring(element._type), Library._describe(entry.Value)))
            end
            if ok then
                data[flag] = entry
            end
        end
    end
    return data
end

-- Values first, switches last: a toggle's callback then starts with the
-- sliders and dropdowns it reads already in place. Override per window with
-- Window:SetLoadingOrder.
Library.LoadingOrder = { "Dropdown", "Slider", "Stepper", "Input", "ColorPicker", "Keybind", "Toggle" }

-- Flags a config never saves or loads, like Obsidian's SaveManager:SetIgnoreIndexes.
function Window:SetIgnoreFlags(flags)
    self._ignoreFlags = self._ignoreFlags or {}
    for _, flag in ipairs(flags or {}) do
        self._ignoreFlags[flag] = true
    end
end

function Window:SetLoadingOrder(order)
    self._loadingOrder = type(order) == "table" and order or nil
end

function Window:_applyFlags(data, silent)
    silent = silent == true
    self._pendingFlags = {}
    local ignore = self._ignoreFlags or {}
    local order = self._loadingOrder or Library.LoadingOrder
    local queue = {}
    for flag, entry in pairs(data) do
        if not ignore[flag] then
            local element = Library.Flags[flag]
            if element and type(element.Set) == "function" then
                if entryMatches(element, entry) then
                    -- A type missing from the order loads with the other
                    -- values, not before all of them: rank 0 put unlisted
                    -- types (Progress, Segmented, OrderList) ahead of the
                    -- dropdowns and sliders their callbacks may read.
                    local rank = table.find(order, element._type) or (#order + 1) / 2
                    table.insert(queue, { Element = element, Entry = entry, Rank = rank })
                end
            elseif type(entry) == "table" then
                self._pendingFlags[flag] = { Entry = entry, Silent = silent }
            end
        end
    end
    table.sort(queue, function(a, b)
        return a.Rank < b.Rank
    end)
    -- Like Obsidian: each flag is deferred onto its own thread, so a callback
    -- that loops while its toggle is on can't stall the others or the script
    -- that asked for the load.
    for _, item in ipairs(queue) do
        task.defer(function()
            if not item.Element._destroyed and not self._destroyed then
                pcall(deserializeFlag, item.Element, item.Entry, silent)
            end
        end)
    end
end

-- Every flagged element reports here: its starting value becomes its default,
-- and a value waiting from an earlier load is applied once the constructor returns.
function Window:_flagCreated(flag, element)
    local ok, entry = pcall(serializeFlag, element)
    if ok then
        element._defaultEntry = entry
    end
    local pending = self._pendingFlags and self._pendingFlags[flag]
    if not pending then
        return
    end
    task.defer(function()
        if self._pendingFlags[flag] ~= pending or Library.Flags[flag] ~= element or element._destroyed then
            return
        end
        self._pendingFlags[flag] = nil
        if entryMatches(element, pending.Entry) then
            pcall(deserializeFlag, element, pending.Entry, pending.Silent)
        end
    end)
end

-- Anything listening for config changes (the config manager's status line).
function Window:_configChanged()
    -- Clone: a one-shot handler disconnecting itself must not skip the next.
    for _, handler in ipairs(table.clone(self._configListeners)) do
        safeCall(handler)
    end
end

function Window:OnConfigChanged(handler)
    table.insert(self._configListeners, handler)
    return function()
        local index = table.find(self._configListeners, handler)
        if index then
            table.remove(self._configListeners, index)
        end
    end
end

local function validConfigName(name)
    return type(name) == "string" and name ~= "" and not name:find('[\\/:%*%?"<>|]')
end

local function encodeConfig(self, name, flags)
    return HttpService:JSONEncode({
        Folder = self.ConfigFolder,
        Name = name,
        Version = CONFIG_VERSION,
        Config = HttpService:JSONEncode(flags),
    })
end

-- Reads a config file or a pasted code: the JSON above (Config as a string or
-- a table) or a bare flag table. Returns flags, info.
local function decodeConfig(text)
    text = tostring(text or ""):match("^%s*(.-)%s*$")
    local ok, data = pcall(function()
        return HttpService:JSONDecode(text)
    end)
    if not ok or type(data) ~= "table" then
        return nil, "invalid config code"
    end
    local info = {}
    -- A bare flag table could have a flag named Config, but its entry carries a Type.
    if type(data.Config) == "string" or (type(data.Config) == "table" and data.Config.Type == nil) then
        info.Folder = type(data.Folder) == "string" and data.Folder or nil
        info.Name = type(data.Name) == "string" and data.Name or nil
        info.Version = tonumber(data.Version)
        local flags = data.Config
        if type(flags) == "string" then
            ok, flags = pcall(function()
                return HttpService:JSONDecode(data.Config)
            end)
            if not ok then
                return nil, "invalid config code"
            end
        end
        if type(flags) ~= "table" then
            return nil, "invalid config code"
        end
        data = flags
    end
    for flag, entry in pairs(data) do
        if type(flag) ~= "string" or type(entry) ~= "table" then
            return nil, "invalid config code"
        end
    end
    return data, info
end

local function writeConfig(self, name, data)
    if not validConfigName(name) then
        return false, "invalid config name"
    end
    if not fileApiAvailable() then
        return false, "file API unavailable"
    end
    local encoded, text = pcall(encodeConfig, self, name, data)
    if not encoded then
        return false, "could not encode config"
    end
    ensureFolder(self.ConfigFolder)
    return pcall(writefile, configPath(self, name), text)
end

local function readConfig(self, name)
    if not fileApiAvailable() then
        return nil, "file API unavailable"
    end
    if not validConfigName(name) then
        return nil, "invalid config name"
    end
    local path = configPath(self, name)
    if not isfile(path) then
        return nil, "no config named " .. tostring(name)
    end
    local ok, text = pcall(readfile, path)
    if not ok or type(text) ~= "string" then
        return nil, "could not read " .. name
    end
    local data, info = decodeConfig(text)
    if not data then
        return nil, "config is not valid JSON"
    end
    return data, info
end

function Window:ConfigExists(name)
    return validConfigName(name) and fileApiAvailable() and isfile(configPath(self, name)) or false
end

function Window:SaveConfig(name)
    name = name or self.ConfigName
    if not name then
        return false, "no config name"
    end
    local ok, err = writeConfig(self, name, collectFlags(self))
    if ok then
        self.ConfigName = name
        -- Like load, delete, rename and import: an open config manager
        -- refreshes its list instead of missing the new config.
        self:_configChanged()
    end
    return ok, err
end

function Window:LoadConfig(name, silent)
    name = name or self.ConfigName
    if not name then
        return false, "no config name"
    end
    local data, err = readConfig(self, name)
    if not data then
        return false, err
    end
    self:_applyFlags(data, silent)
    self.ConfigName = name
    self.LoadedConfig = name
    self:_configChanged()
    return true
end

function Window:DeleteConfig(name)
    if not fileApiAvailable() or type(delfile) ~= "function" then
        return false, "file API unavailable"
    end
    if not validConfigName(name) then
        return false, "invalid config name"
    end
    local path = configPath(self, name)
    if not isfile(path) then
        return false, "no config named " .. name
    end
    local ok, err = pcall(delfile, path)
    if not ok then
        return false, err
    end
    if self.LoadedConfig == name then
        self.LoadedConfig = nil
    end
    self:_retargetAutoload(name, nil)
    self:_configChanged()
    return true
end

-- Moves the file and anything pointing at it: the loaded name and both autoloads.
function Window:RenameConfig(name, newName)
    if not validConfigName(name) or not validConfigName(newName) then
        return false, "invalid config name"
    end
    if name == newName then
        return true
    end
    -- Without delfile the old file cannot be removed, so the rename would
    -- report success and leave both configs behind. DeleteConfig refuses
    -- the same situation; match it.
    if type(delfile) ~= "function" then
        return false, "file API unavailable"
    end
    -- On case-insensitive file systems (Windows) "farm" and "Farm" are one file;
    -- only then is an existing "Farm" the same config being renamed.
    local caseOnly = name:lower() == newName:lower()
    if caseOnly and self:ConfigExists(newName) and type(listfiles) == "function" then
        local names = self:ListConfigs()
        if table.find(names, name) and table.find(names, newName) then
            caseOnly = false
        end
    end
    if not caseOnly and self:ConfigExists(newName) then
        return false, newName .. " already exists"
    end
    local data, err = readConfig(self, name)
    if not data then
        return false, err
    end
    if caseOnly and type(delfile) == "function" then
        pcall(delfile, configPath(self, name))
    end
    local ok
    ok, err = writeConfig(self, newName, data)
    if not ok then
        if caseOnly then
            writeConfig(self, name, data)
        end
        return false, err
    end
    if not caseOnly and type(delfile) == "function" then
        local deleted, deleteErr = pcall(delfile, configPath(self, name))
        if not deleted then
            return false, "could not delete the old config: " .. tostring(deleteErr)
        end
    end
    if self.LoadedConfig == name then
        self.LoadedConfig = newName
    end
    if self.ConfigName == name then
        self.ConfigName = newName
    end
    self:_retargetAutoload(name, newName)
    self:_configChanged()
    return true
end

function Window:ListConfigs()
    local names = {}
    if type(listfiles) ~= "function" or type(isfolder) ~= "function" or not isfolder(self.ConfigFolder) then
        return names
    end
    local ok, paths = pcall(listfiles, self.ConfigFolder)
    if not ok or type(paths) ~= "table" then
        return names
    end
    for _, path in ipairs(paths) do
        local name = path:match("([^/\\]+)%.json$")
        if name then
            table.insert(names, name)
        end
    end
    table.sort(names, function(a, b)
        return a:lower() < b:lower()
    end)
    return names
end

-- Puts every flagged element back to the value it was created with.
function Window:ResetConfig(silent)
    -- Through the same ordered, deferred queue as a load: resetting a
    -- toggle before the slider it reads would run its callback against
    -- the not-yet-reset value, the hazard _applyFlags exists to prevent.
    local data = {}
    for flag, element in pairs(Library.Flags) do
        if element._defaultEntry then
            data[flag] = element._defaultEntry
        end
    end
    self:_applyFlags(data, silent == true)
    self:_configChanged()
    return true
end

-- Empties a folder and removes it, one file at a time when the executor has
-- no delfolder or it refuses a folder that still has files in it.
local function wipeFolder(path)
    if type(isfolder) ~= "function" or not isfolder(path) then
        return true
    end
    if type(delfolder) == "function" and pcall(delfolder, path) and not isfolder(path) then
        return true
    end
    if type(listfiles) == "function" then
        local ok, entries = pcall(listfiles, path)
        for _, entry in ipairs(ok and entries or {}) do
            if isfolder(entry) then
                wipeFolder(entry)
            elseif type(delfile) == "function" then
                pcall(delfile, entry)
            end
        end
    end
    if type(delfolder) == "function" then
        pcall(delfolder, path)
    end
    return not isfolder(path)
end

-- Deletes the script's whole workspace folder: configs, themes, the default
-- theme, autoload, settings and the execution count.
function Window:ClearWorkspace()
    local ok = wipeFolder(self.ConfigFolder)
    self.LoadedConfig = nil
    -- Pending values came from a config in the wiped folder, and a fresh
    -- autoload set after the wipe must be allowed to run.
    self._pendingFlags = {}
    self._autoloaded = false
    for _, handler in ipairs(self._workspaceListeners or {}) do
        safeCall(handler)
    end
    self:_configChanged()
    return ok
end

-- Share codes are the same JSON a config file holds.

function Window:ExportConfig(name)
    local data, err
    if name then
        data, err = readConfig(self, name)
        if not data then
            return nil, err
        end
    else
        data = collectFlags(self)
        name = self.LoadedConfig or self.ConfigName
    end
    local ok, code = pcall(encodeConfig, self, name, data)
    if not ok then
        return nil, "could not encode config"
    end
    return code
end

-- Reads a code without applying it. Returns flags and { Folder, Name, Version }.
function Window:DecodeConfig(code)
    return decodeConfig(code)
end

-- saveAs: a name to save under, true for the name inside the code, or nil to
-- only apply it. Codes made for another folder are refused unless force is set.
function Window:ImportConfig(code, saveAs, force)
    local data, info = decodeConfig(code)
    if not data then
        return false, info
    end
    if not force and info.Folder and info.Folder ~= self.ConfigFolder then
        return false, "config is for " .. info.Folder
    end
    if saveAs == true then
        saveAs = info.Name
        if not validConfigName(saveAs) then
            return false, "config has no usable name"
        end
    end
    if saveAs then
        local ok, err = writeConfig(self, saveAs, data)
        if not ok then
            return false, err
        end
    end
    self:_applyFlags(data)
    if saveAs then
        self.ConfigName = saveAs
        self.LoadedConfig = saveAs
    end
    self:_configChanged()
    return true, nil, saveAs
end

local function readText(path)
    if not fileApiAvailable() or not isfile(path) then
        return nil
    end
    local ok, text = pcall(readfile, path)
    if ok and type(text) == "string" and text ~= "" then
        return text
    end
    return nil
end

local function removeFile(path)
    if not fileApiAvailable() or not isfile(path) then
        return true
    end
    if type(delfile) ~= "function" then
        return false, "file API unavailable"
    end
    return pcall(delfile, path)
end

-- Manager settings (autoload mode) live beside the configs, apart
-- from the flags, so loading a config never changes them.

local function settingsPath(self)
    return self.ConfigFolder .. "/configsettings.txt"
end

function Window:_readConfigSettings()
    local text = readText(settingsPath(self))
    if text then
        local ok, data = pcall(function()
            return HttpService:JSONDecode(text)
        end)
        if ok and type(data) == "table" then
            return data
        end
    end
    return {}
end

function Window:_writeConfigSettings(changes)
    if not fileApiAvailable() then
        return false, "file API unavailable"
    end
    local data = self:_readConfigSettings()
    for key, value in pairs(changes) do
        data[key] = value
    end
    ensureFolder(self.ConfigFolder)
    return pcall(writefile, settingsPath(self), HttpService:JSONEncode(data))
end

-- Autoload: one config name kept next to the configs, either for every
-- account ("Global") or only the local player ("Account").

local function autoloadPath(self, scope)
    if scope == "Account" then
        return self.ConfigFolder .. "/autoload_" .. tostring(LocalPlayer and LocalPlayer.UserId or 0) .. ".txt"
    end
    return self.ConfigFolder .. "/autoload.txt"
end

function Window:GetAutoloadMode()
    return self:_readConfigSettings().AutoloadMode == "Account" and "Account" or "Global"
end

function Window:GetAutoload(scope)
    -- The current mode's file only: a leftover file from the other mode doesn't count.
    local name = readText(autoloadPath(self, scope or self:GetAutoloadMode()))
    if type(name) == "string" then
        -- A hand-edited file can carry stray whitespace or a trailing newline.
        name = name:match("^%s*(.-)%s*$")
        if name == "" then
            return nil
        end
    end
    return name
end

function Window:SetAutoload(name, scope)
    if not fileApiAvailable() then
        return false, "file API unavailable"
    end
    scope = scope or self:GetAutoloadMode()
    if type(name) == "string" then
        name = name:match("^%s*(.-)%s*$")
    end
    local ok, err = true, nil
    if name == nil or name == "" then
        ok, err = removeFile(autoloadPath(self, scope))
        if ok and scope == "Global" then
            ok, err = removeFile(autoloadPath(self, "Account"))
        end
    else
        ensureFolder(self.ConfigFolder)
        ok, err = pcall(writefile, autoloadPath(self, scope), tostring(name))
        if ok and scope == "Global" then
            ok, err = removeFile(autoloadPath(self, "Account"))
        end
    end
    self:_configChanged()
    return ok, err
end

-- Points every autoload naming `name` at `newName`, or clears it when newName is nil.
-- Each scope's file is written on its own, so the other scope's autoload is left alone.
function Window:_retargetAutoload(name, newName)
    if not fileApiAvailable() then
        return
    end
    for _, scope in ipairs({ "Global", "Account" }) do
        if self:GetAutoload(scope) == name then
            if newName then
                pcall(writefile, autoloadPath(self, scope), newName)
            else
                removeFile(autoloadPath(self, scope))
            end
        end
    end
end

-- Switching the mode moves the current autoload so only one stays active.
function Window:SetAutoloadMode(mode)
    mode = mode == "Account" and "Account" or "Global"
    if mode == self:GetAutoloadMode() then
        return true
    end
    local current = self:GetAutoload()
    local ok, err = self:_writeConfigSettings({ AutoloadMode = mode })
    if not ok then
        return false, err
    end
    removeFile(autoloadPath(self, mode == "Account" and "Global" or "Account"))
    if current then
        return self:SetAutoload(current, mode)
    end
    -- Nothing to move: a leftover file in the new mode must not wake up.
    removeFile(autoloadPath(self, mode))
    self:_configChanged()
    return true
end

-- Minimize UI on Start: kept with the config settings so it applies on the
-- next execution no matter which config loads.
function Window:GetMinimizeOnStart()
    return self:_readConfigSettings().MinimizeOnStart == true
end

function Window:SetMinimizeOnStart(enabled)
    return self:_writeConfigSettings({ MinimizeOnStart = enabled == true })
end

function Window:LoadAutoload(silent)
    if self._autoloaded then
        return false, "autoload already ran"
    end
    local name = self:GetAutoload()
    if not name then
        return false, "no autoload config"
    end
    local ok, err = self:LoadConfig(name, silent)
    -- Only a successful load spends the one shot: calling this before an
    -- autoload was set, or while its file was missing or broken, must not
    -- block autoload for the window's whole life.
    if ok then
        self._autoloaded = true
    end
    pcall(self.Notify, self, {
        Title = ok and "Autoload" or "Autoload failed",
        Content = ok and ("Loaded config %q"):format(name) or tostring(err),
        Type = ok and "Success" or "Error",
        Duration = 3,
    })
    return ok, err
end

