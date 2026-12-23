-- What goes wrong is in the log: lune run tests/errors
local h = require("./harness")
local task = require("@lune/task")
local env, root, files = h.env, h.root, h.files
local is, click = h.is, h.click

h.test(function()
	local warned = {}
	env.warn = function(text) table.insert(warned, text) end

	-- from the start: a saved value that runs a Callback, and what opens the window
	files["DrawerUI/r.json"] = '{"open":true,"profiles":{"Default":{"t":true}}}'
	env.loadstring([[local DrawerUI = loadstring(game:HttpGet(""))()
		local function quick() error("oops", 0) end
		local W = DrawerUI:CreateWindow({ Title = "r", Store = DrawerUI.FileStore("r"), OnToggle = quick })
		local T = W:AddTab({ Name = "Main" })
		T:AddToggle({ Name = "toggle", Flag = "t", Callback = quick })
		T:AddSlider({ Name = "slider", Min = 0, Max = 9, Presets = { 1, 2 }, Format = quick })]])()
	task.wait(0.05)
	table.sort(warned)
	is(table.concat(warned, "; "), `DrawerUI: OnToggle failed: oops; DrawerUI: the Callback of "toggle" failed: oops; DrawerUI: the Format function of "slider" failed: oops`, "at the start, each once")
	h.genv.DrawerUIWindows.r:Destroy()
	table.clear(warned)

	files["DrawerUI/e.json"] = "{cut"
	local write, full = env.writefile, false
	env.writefile = function(...) if full then error("disk full", 0) end write(...) end
	local W = env.loadstring([[local DrawerUI = loadstring(game:HttpGet(""))()
		local function bad() task.wait() error("oops", 0) end
		local function quick() error("oops", 0) end
		local broken = false
		local W = DrawerUI:CreateWindow({ Title = "e", Store = DrawerUI.FileStore("e"), OnChange = function(flag) if flag == "o" then error("oops", 0) end end })
		local T = W:AddTab({ Name = "Main" })
		T:AddToggle({ Name = "toggle", Flag = "t", Callback = bad })
		T:AddToggle({ Name = "other", Flag = "o" })
		T:AddKeybind({ Name = "key", Default = "T", Pressed = bad, Released = bad })
		T:AddSlider({ Name = "slider", Flag = "s", Min = 0, Max = 9, Default = 1, Format = function(v) if v > 1 then quick() end return "fine" end })
		T:AddLabel(function() if broken then quick() end return "fine" end)
		T:AddBox({ Name = "box", Text = function() if broken then quick() end return "fine" end })
		W:AddOverlay({ Name = "over", Text = function() if broken then quick() end return "fine" end })
		T:AddToggle({ Name = "gate", Disabled = function() if broken then quick() end return false end })
		T:AddButton({ Name = "button", Callback = quick })
		W:AddLogsTab()
		getgenv().breakIt = function() broken = true end
		return W]])()
	local screen = root:find("DrawerUI_e")
	W:Open()
	-- what is new in the log, without the times
	local seen = 0
	local function new()
		task.wait(0.05)
		local list = {}
		for _, line in screen:find("Pages"):find("Logs"):find("Lines"):GetChildren() do
			if line.Name == "Line" then table.insert(list, (string.gsub(string.gsub(line.Text, "<[^>]+>", ""), "^%S+ ", ""))) end
		end
		local text = table.concat(list, "; ", seen + 1)
		seen = #list
		return text
	end
	is(new(), "ERROR DrawerUI/e.json is damaged. It was copied to DrawerUI/e.broken.json, and a new one was made.", "from before there was a log")

	W:Set("t", true)
	is(new(), "ERROR the Callback of &quot;toggle&quot; failed: oops", "a callback, also after it waited")
	task.wait(1)
	is(new(), "", "the first save doesn't find the damaged file again")
	W:Set("t", false)
	is(new(), "ERROR the Callback of &quot;toggle&quot; failed: oops", "every time")
	W:Set("o", true)
	is(new(), "ERROR OnChange failed: oops", "OnChange")
	local Enum = require("@lune/roblox").Enum
	local event = { UserInputType = Enum.UserInputType.Keyboard, KeyCode = Enum.KeyCode.T }
	h.input.InputBegan:Fire(event, false)
	h.input.InputEnded:Fire(event, false)
	is(new(), "ERROR Pressed of &quot;key&quot; failed: oops; ERROR Released of &quot;key&quot; failed: oops", "a shortcut")
	W:Set("s", 2)
	W:Set("s", 3)
	is(new(), "ERROR the Format function of &quot;slider&quot; failed: oops", "Format, once")

	h.genv.breakIt()
	W:Set("o", false)
	W:Set("s", 4)
	local text = new()
	for _, what in { "a label's text", "the text of &quot;box&quot;", "the text of &quot;over&quot;", "the Disabled function of &quot;gate&quot;" } do
		local _, times = string.gsub(text, string.gsub(what, "'", "&apos;") .. " failed: oops", "")
		is(times, 1, `{what}, once: {text}`)
	end

	click(screen:find("button"):find("Action"))
	is(new(), "ERROR button: oops", "a button, once")
	is(screen:find("Toasts"):find("Message").Text, "button: oops", "its toast says which")
	W:Toast("no", "Error")
	W:Toast("careful", "Warn", 0)
	W:Toast("hi")
	W:Toast("done", "Success")
	is(new(), "ERROR no; WARN careful", "toasts about problems, not the others")
	is(table.find(warned, "DrawerUI: OnChange failed: oops") ~= nil, true, "in the console too")
	for _, line in warned do is(string.sub(line, 1, 10), "DrawerUI: ", "with its name") end

	full = true
	W:Set("t", true)
	task.wait(1)
	text = new()
	is(string.find(text, "ERROR couldn&apos;t save settings: disk full", 1, true) ~= nil, true, `saving: {text}`)
end)
