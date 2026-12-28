-- Boundary cases that previously escaped the interaction smoke tests.
local KaitUI = loadstring(game:HttpGet("https://raw.githubusercontent.com/wahyuadamhusaeni/kaitui/refs/heads/main/dist/KaitUI.luau"))()
local Window = KaitUI:CreateWindow({
    Name = "Regression tests",
    ConfigurationSaving = { Enabled = true, FolderName = "RegressionTests" },
})
local Tab = Window:CreateTab({ Name = "Regressions" })

local function check(name, test)
    local ok, err = pcall(test)
    if not ok then HARNESS.fail(name, err) end
end

check("numeric input rejects suffix overflow", function()
    local input = Tab:CreateInput({ Name = "Amount", Numeric = true, Default = "42" })
    input:Set("1e308k")
    assert(input:Get() == 42, "overflowing amount replaced the last valid value")
    input:Set("2.5k")
    assert(input:Get() == 2500, "valid suffix stopped working")
    input:Destroy()
end)

check("numeric input clear callback matches Get", function()
    local calls, received = 0, "unset"
    local input = Tab:CreateInput({ Name = "Clear amount", Numeric = true, Default = "42", Callback = function(value)
        calls += 1
        received = value
    end })
    input:Set("")
    assert(input:Get() == nil, "empty numeric input should have no value")
    assert(calls == 1 and received == nil, "clear callback received text instead of nil")
    input:Destroy()
end)

check("segmented keeps pending value across intermediate refreshes", function()
    local control = Tab:CreateSegmented({ Name = "Late options", Options = { "A" } })
    control:Set("C")
    control:SetOptions({ "A", "B" })
    control:SetOptions({ "A", "B", "C" })
    assert(control:Get() == "C", "intermediate options discarded the pending selection")
    control:Destroy()
end)

check("segmented reports removal of final option", function()
    local calls, received = 0, "unset"
    local control = Tab:CreateSegmented({ Name = "Empty options", Options = { "A" }, Callback = function(value)
        calls += 1
        received = value
    end })
    control:SetOptions({})
    assert(control:Get() == nil, "empty options should clear the selection")
    assert(calls == 1 and received == nil, "clearing options did not notify the script")
    control:SetOptions({ "B" }, true)
    assert(calls == 1 and control:Get() == "B", "silent refresh called the callback")
    control:Destroy()
end)

check("progress rejects NaN before rendering or callback", function()
    local received
    local control = Tab:CreateProgress({ Name = "Invalid progress", Default = 0.5, Callback = function(value)
        received = value
    end })
    control:Set(0 / 0)
    assert(control:Get() == 0, "NaN was stored as the progress fraction")
    assert(received == 0, "NaN reached the progress callback")
    control:Set(2)
    assert(control:Get() == 1, "finite progress no longer clamps to the maximum")
    control:Destroy()
end)

check("table row methods notify and own their rows", function()
    local calls = 0
    local control = Tab:CreateTable({
        Name = "Row API",
        Columns = {
            { Name = "Item", Type = "Text" },
            { Name = "Amount", Type = "Number" },
        },
        Rows = {},
        OnChanged = function()
            calls += 1
        end,
    })
    local row = { Item = "Egg", Amount = 3 }
    control:AddRow(row)
    assert(calls == 1, "AddRow did not fire OnChanged")
    row.Item = "Mutated"
    assert(control:GetRows()[1].Item == "Egg", "AddRow aliased the caller's row table")
    control:UpdateRow(1, { Item = "Egg", Amount = 4 })
    assert(calls == 2, "UpdateRow did not fire OnChanged")
    control:RemoveRow(1)
    assert(calls == 3, "RemoveRow did not fire OnChanged")
    control:Destroy()
end)

check("autoload can be retried after being set", function()
    local ok, err = Window:LoadAutoload()
    assert(ok == false and err == "no autoload config", "an early LoadAutoload spent the one shot")
    -- A failed load (the file is missing) does not spend it either.
    Window:SetAutoload("Auto")
    local ok2 = Window:LoadAutoload()
    assert(ok2 == false, "autoload of a missing config reported success")
    assert(Window:SaveConfig("Auto") == true, "test config could not be saved")
    local ok3 = Window:LoadAutoload()
    assert(ok3 == true, "autoload set after an early call never ran")
end)

check("preset switch resets tone colours", function()
    KaitUI:SetTheme({ Success = "#FF0000" })
    assert(KaitUI.Theme.Success == Color3.fromRGB(255, 0, 0), "custom tone was not applied")
    KaitUI:SetTheme("Midnight")
    assert(KaitUI.Theme.Success == Color3.fromRGB(150, 220, 170), "preset left a stale tone colour behind")
    KaitUI:SetTheme("KaitUI")
end)

check("theme file with no usable colours is refused", function()
    assert(Window:SaveTheme("Broken") == true, "test theme could not be saved")
    writefile(Window.ConfigFolder .. "/themes/Broken.json", "{}")
    local ok = Window:LoadTheme("Broken")
    assert(ok == false, "an empty theme file loaded as a success")
    Window:DeleteTheme("Broken")
end)

check("destroyed elements skip their delayed tweens", function()
    -- A Set schedules a cosmetic tween a moment later; destroying the
    -- element first must not error when that callback fires. The mock
    -- fails TweenService:Create on a destroyed instance, like the engine.
    local toggle = Tab:CreateToggle({ Name = "Delayed toggle", Default = false })
    toggle:Set(true)
    toggle:Destroy()
    local slider = Tab:CreateSlider({ Name = "Delayed slider", Min = 0, Max = 100, Default = 0 })
    slider:Set(75)
    slider:Destroy()
    local tableControl = Tab:CreateTable({
        Name = "Delayed table",
        Columns = {
            { Name = "Item", Type = "Text" },
            { Name = "Amount", Type = "Number" },
        },
        Rows = { { Item = "Egg", Amount = 3 } },
    })
    tableControl:UpdateRow(1, { Item = "Egg", Amount = 4 })
    tableControl:Destroy()
    -- Longest delayed tween above fires at 0.22 s; wait past all of them.
    task.wait(0.5)
end)

check("SetProgress on a dismissed toast does nothing", function()
    -- The demo's progress toast keeps calling SetProgress after the toast
    -- is gone; the handle must stay inert instead of tweening a
    -- destroyed progress bar.
    local toast = KaitUI:Notify({ Title = "Delayed progress", Content = "x", Progress = 0 })
    toast:Dismiss()
    -- Past the 0.22 s collapse and the 0.24 s destroy that follow dismiss.
    task.wait(0.5)
    toast:SetProgress(0.5)
    toast:SetContent("still fine")
    toast:SetTitle("still fine")
end)

check("dropdown Set with the same value does not call back", function()
    local calls = 0
    local control = Tab:CreateDropdown({
        Name = "Same value",
        Options = { "A", "B" },
        Default = "A",
        Callback = function()
            calls += 1
        end,
    })
    control:Set("A")
    assert(calls == 0, "setting the held value fired the callback")
    control:Set("B")
    control:Set("B")
    assert(calls == 1, "a real change should call back exactly once")
    control:Destroy()
    -- A destroyed dropdown has no popup to open; this must stay inert.
    control:SetOpen(true)
end)

check("segmented Set(nil) drops the pending value", function()
    local control = Tab:CreateSegmented({ Name = "Pending cleared", Options = { "A", "B" } })
    control:Set("C")
    control:Set(nil)
    control:SetOptions({ "A", "B", "C" })
    assert(control:Get() == "A", "a cleared pending value was picked anyway")
    control:Destroy()
end)

check("numeric input accepts kg per second", function()
    local input = Tab:CreateInput({ Name = "Rate", Numeric = true, Default = "1" })
    input:Set("10kg/s")
    assert(input:Get() == 10, "10kg/s was rejected")
    input:Destroy()
end)

check("SetSize survives a MaxSize below MinSize", function()
    Window.MaxSize = Vector2.new(400, 300)
    Window:SetSize(Vector2.new(600, 400), true)
    Window.MaxSize = nil
    Window:SetSize(Vector2.new(760, 520), true)
end)

check("negative MaxNotifications does not error", function()
    Window.MaxNotifications = -1
    Window:Notify({ Title = "Cap", Content = "x", Duration = 1 })
    Window.MaxNotifications = 4
end)

check("theme names cannot escape the themes folder", function()
    writefile(Window.ConfigFolder .. "/Outside.json", "{}")
    local ok = Window:DeleteTheme("../Outside")
    assert(ok == false, "DeleteTheme accepted a path")
    assert(isfile(Window.ConfigFolder .. "/Outside.json"), "DeleteTheme deleted outside the themes folder")
    delfile(Window.ConfigFolder .. "/Outside.json")
    assert(Window:LoadTheme("../Outside") == false, "LoadTheme accepted a path")
end)

check("theme manager Flag = false registers no flag", function()
    Tab:CreateThemeManager({ Flag = false })
    assert(KaitUI.Flags.__Theme == nil, "Flag = false still registered __Theme")
end)

check("progress NaN default starts at zero", function()
    local control = Tab:CreateProgress({ Name = "NaN progress", Default = 0 / 0 })
    assert(control:Get() == 0, "a NaN Default poisoned the progress value")
    control:Destroy()
end)

check("input Set reports text typed but not yet committed", function()
    local calls, received = 0, nil
    local input = Tab:CreateInput({ Name = "Typed", Default = "hi", Callback = function(value)
        calls += 1
        received = value
    end })
    for _, descendant in ipairs(input._frame:GetDescendants()) do
        if descendant.ClassName == "TextBox" then
            descendant.Text = "hello"
        end
    end
    input:Set("hello")
    assert(calls == 1 and received == "hello", "Set swallowed the uncommitted change")
    input:Destroy()
end)

check("section takes the shared element options", function()
    local section = Tab:CreateSection({ Name = "Shared", Tooltip = "tip", DependsOn = "NoSuchFlag" })
    assert(section:GetTooltip() == "tip", "section dropped its Tooltip")
    assert(section._frame.Visible == false, "section ignored its DependsOn rule")
    section:Destroy()
end)

check("renaming an element updates its search name", function()
    local log = Tab:CreateLog({ Name = "Old log" })
    log:SetTitle("Board")
    assert(log._searchKey == "board", "search still uses the old log title")
    log:Destroy()
end)

check("autoload names are trimmed and leftovers stay asleep", function()
    Window:SetAutoloadMode("Global")
    Window:SetAutoload(nil, "Global")
    Window:SetAutoload(" Leftover ", "Account")
    assert(Window:GetAutoload("Account") == "Leftover", "autoload name was not trimmed")
    Window:SetAutoloadMode("Account")
    assert(Window:GetAutoload() == nil, "a leftover account autoload woke up on mode switch")
    Window:SetAutoloadMode("Global")
end)

check("ClearWorkspace drops pending values and the autoload one shot", function()
    Window:ClearWorkspace()
    assert(Window:SaveConfig("Auto") == true, "config could not be saved after ClearWorkspace")
    Window:SetAutoload("Auto")
    local ok = Window:LoadAutoload()
    assert(ok == true, "autoload still refused to run after ClearWorkspace")
end)

check("button and button row renames update the search name", function()
    local button = Tab:CreateButton({ Name = "Start farm" })
    button:SetText("Stop farm")
    assert(button._searchKey == "stop farm", "search still uses the old button text")
    button:Destroy()
    local row = Tab:CreateButtonRow({ { Name = "Save" }, { Name = "Load" } })
    row:SetText(2, "Import")
    assert(row._searchKey == "save import", "search still uses the old button row text")
    row:Destroy()
end)

check("toast handle stays quiet after close and NaN cannot stick it", function()
    local toast = Window:Notify({ Title = "Done", Duration = 0 / 0, Progress = 0 / 0 })
    toast:SetProgress(0 / 0)
    toast:Close()
    toast:SetTitle("Late")
    toast:SetContent("Late")
    assert(toast:IsOpen() == false, "closed toast reports open")
end)

check("NaN scale and corner radius fall back instead of poisoning state", function()
    Window:SetUIScale(0 / 0)
    assert(Window:GetUIScale() == 1, "NaN UI scale was stored")
    assert(KaitUI:SetCornerRadius(0 / 0) == 10, "NaN corner radius was stored")
    assert(KaitUI:GetCornerRadius() == 10, "corner radius stayed NaN")
    Window:SetSize(Vector2.new(0 / 0, 400), true)
end)

check("one-shot config listener does not skip the next handler", function()
    local seen = {}
    local disconnect
    disconnect = Window:OnConfigChanged(function()
        table.insert(seen, "first")
        disconnect()
    end)
    Window:OnConfigChanged(function()
        table.insert(seen, "second")
    end)
    Window:_configChanged()
    assert(seen[1] == "first" and seen[2] == "second", "handler after a one-shot listener was skipped")
end)

check("empty prompt returns after the last groupbox is destroyed", function()
    local tab = Window:CreateTab({ Name = "Empty again" })
    local box = tab:AddLeftGroupbox({ Name = "Only box" })
    assert(tab._empty.Visible == false, "empty prompt shows over a groupbox")
    box:Destroy()
    assert(tab._empty.Visible == true, "empty prompt did not return")
end)

check("NaN numeric options use defaults", function()
    local dropdown = Tab:CreateDropdown({ Name = "NaN rows", Options = { "A", "B" }, MaxRows = 0 / 0 })
    dropdown:Set("A")
    assert(dropdown:Get() == "A", "dropdown with NaN MaxRows broke")
    dropdown:Destroy()
    local graph = Tab:CreateGraph({ Name = "NaN points", Points = 0 / 0, Decimals = 0 / 0 })
    graph:Push(1)
    graph:SetRange(0 / 0, 0 / 0)
    graph:Destroy()
end)
