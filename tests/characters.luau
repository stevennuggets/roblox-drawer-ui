-- Roblox shows its logo for a character that its fonts don't have: lune run tests/characters
local fs = require("@lune/fs")
local process = require("@lune/process")

-- Looked up in the fonts of a Roblox install: the first line is in BuilderSans, the second in TwemojiMozilla.
-- Before adding one here, check that it is in one of these too.
local KNOWN = "·×–…°▲▼▷▽◀▶◊■"
	.. "⚠✅❌👤📊📌📜🔊🛠🧩🎛🎨📝🔔🔲🏠⭐⌨😀😁😂🤣😅😊😍😘😎🤔😐🙄😏😴😢😭😡😱🤯🥳🤩😇🤗🤫😬🥺💀👻🤖👽💩👍👎👌👏🙏💪👋👀🔥✨🎉💯❤💔🎮🕒🐻🍕🚗🎈💡🏁"

local known = {}
for _, code in utf8.codes(KNOWN) do known[code] = true end
local files = { "playground.lua", "example.lua" }
for _, name in fs.readDir("src") do
	if name ~= "Emoji.luau" then table.insert(files, `src/{name}`) end -- made from that font
end
local bad = 0
for _, file in files do
	for _, code in utf8.codes(fs.readFile(file)) do
		if code > 126 and not known[code] then
			bad += 1
			print(string.format("FAIL %s: U+%04X %s may not be in Roblox's fonts", file, code, utf8.char(code)))
		end
	end
end
print(if bad == 0 then "ok" else "")
process.exit(if bad == 0 then 0 else 1)
