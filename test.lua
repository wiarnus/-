-- Console для aslanOS
-- Все shell-команды проксируются через shell.run с захватом вывода.
-- Свои команды: neofetch, clear, exit, cd

local function join(dir, name)
    if dir == "/" then return "/" .. name end
    return dir .. "/" .. name
end

local function normalizePath(p)
    local parts = {}
    for seg in p:gmatch("[^/]+") do
        if seg == ".." then table.remove(parts)
        elseif seg ~= "." then parts[#parts+1] = seg end
    end
    return "/" .. table.concat(parts, "/")
end

-- Виртуальный терминал. Все методы term.native прописаны явно —
-- term.redirect проверяет их наличие через type(target[name]) == "function".
local function makeCatcher(w, h)
    local grid = {}
    for y = 1, h do
        grid[y] = {}
        for x = 1, w do grid[y][x] = " " end
    end
    local cx, cy = 1, 1
    local c = {}

    -- функциональные
    function c.write(t)
        t = tostring(t)
        for i = 1, #t do
            local ch = t:sub(i, i)
            if ch == "\n" then
                cx = 1; cy = cy + 1
            else
                if cy >= 1 and cy <= h and cx >= 1 and cx <= w then
                    grid[cy][cx] = ch
                end
                cx = cx + 1
                if cx > w then cx = 1; cy = cy + 1 end
            end
        end
    end
    function c.setCursorPos(x, y) cx = x; cy = y end
    function c.getCursorPos() return cx, cy end
    function c.getSize() return w, h end
    function c.clear()
        for y = 1, h do for x = 1, w do grid[y][x] = " " end end
        cx, cy = 1, 1
    end
    function c.clearLine()
        if cy >= 1 and cy <= h then
            for x = 1, w do grid[cy][x] = " " end
        end
    end
    function c.scroll(n)
        n = n or 1
        if n > 0 then
            for _ = 1, n do
                table.remove(grid, 1)
                local row = {}
                for x = 1, w do row[x] = " " end
                grid[h] = row
            end
        elseif n < 0 then
            for _ = 1, -n do
                table.remove(grid, h)
                local row = {}
                for x = 1, w do row[x] = " " end
                table.insert(grid, 1, row)
            end
        end
    end

    -- no-op заглушки — явно, каждая
    function c.blit() end
    function c.setCursorBlink() end
    function c.getCursorBlink() return false end
    function c.isColor() return true end
    function c.setColor() end
    function c.getColor() return 0 end
    function c.setPaletteColor() end
    function c.setPaletteColour() end
    function c.getPaletteColor() return 0 end
    function c.getPaletteColour() return 0 end
    function c.nativePaletteColor() return 0 end
    function c.nativePaletteColour() return 0 end
    function c.setTextColor() end
    function c.setTextColour() end
    function c.getTextColor() return colors.white end
    function c.getTextColour() return colors.white end
    function c.setBackgroundColor() end
    function c.setBackgroundColour() end
    function c.getBackgroundColor() return colors.black end
    function c.getBackgroundColour() return colors.black end
    function c.setRawMode() end
    function c.getRawMode() return false end

    -- метатаблица: любые будущие методы — no-op
    setmetatable(c, { __index = function() return function() end end })

    function c.getLines()
        local out = {}
        for y = 1, h do
            local row = table.concat(grid[y])
            row = row:gsub("%s+$", "")
            out[y] = row
        end
        while #out > 0 and out[#out] == "" do table.remove(out) end
        return out
    end

    return c
end

local function runShell(cmd, w, h)
    local args = {}
    for word in cmd:gmatch("%S+") do args[#args+1] = word end
    if #args == 0 then return {} end

    local catcher = makeCatcher(w, h)
    local old = term.current()
    local rok, rerr = pcall(term.redirect, catcher)
    if not rok then
        return { "redirect failed: " .. tostring(rerr) }
    end

    local unpackFn = table.unpack or unpack
    local ok, runOk, msg = pcall(shell.run, unpackFn(args))
    pcall(term.redirect, old)

    if not ok then
        return { "Error: " .. tostring(runOk) }
    end
    return catcher.getLines()
end

local function doNeofetch(s, win)
    local logo = {
        "  +-------+",
        "  |       |",
        "  |  CC   |",
        "  |       |",
        "  +-------+",
    }
    local id = (os.computerID and os.computerID()) or 0
    local lbl = (os.computerLabel and os.computerLabel())
    local host = lbl and (lbl .. " (#" .. id .. ")") or ("Computer #" .. id)
    local ver = (os.version and os.version()) or "CC:Tweaked"
    local up = math.floor(os.clock())
    local uh = math.floor(up / 3600)
    local um = math.floor((up % 3600) / 60)
    local us = up % 60
    local pd = 0
    if peripheral and peripheral.getNames then pd = #peripheral.getNames() end
    local info = {
        "OS:       aslanOS 1.0",
        "Host:     " .. host,
        "Kernel:   " .. ver,
        "Uptime:   " .. string.format("%dh %dm %ds", uh, um, us),
        "Screen:   " .. win.w .. "x" .. win.h,
        "Periph:   " .. pd,
        "Day:      " .. os.day(),
        "Time:     " .. textutils.formatTime(os.time(), true),
    }
    local logoW = 15
    local maxH = math.max(#logo, #info)
    for i = 1, maxH do
        local logoLine = logo[i] or ""
        local infoLine = info[i] or ""
        s.print(logoLine .. string.rep(" ", logoW - #logoLine) .. infoLine)
    end
end

local function executeCommand(s, cmd, win)
    cmd = cmd:gsub("^%s+", ""):gsub("%s+$", "")
    if cmd == "" then return end

    if cmd == "neofetch" then doNeofetch(s, win); return end
    if cmd == "clear" then s.lines = {}; return end
    if cmd == "exit" then s.closeRequested = true; return end

    local cdTarget
    if cmd == "cd" then cdTarget = "/"
    else cdTarget = cmd:match("^cd%s+(.+)$") end
    if cdTarget then
        local target
        if cdTarget:sub(1, 1) == "/" then target = normalizePath(cdTarget)
        else target = normalizePath(join(s.cwd, cdTarget)) end
        if not fs.exists(target) then
            s.print("cd: " .. target .. ": No such file or directory"); return
        end
        if not fs.isDir(target) then
            s.print("cd: " .. target .. ": Not a directory"); return
        end
        s.cwd = target
        return
    end

    if shell and shell.setDir then pcall(shell.setDir, s.cwd) end
    local w, h = win.inner.getSize()
    local output = runShell(cmd, w, h * 4)
    for _, line in ipairs(output) do
        s.print(line)
    end
end

return {
    title = "Console",
    icon  = ">_",
    w = 46, h = 15,

    init = function(win)
        local s = win.state
        s.lines = {}
        s.cwd = "/"
        s.input = ""
        s.scroll = 0
        function s.print(text)
            s.lines[#s.lines+1] = text or ""
            if #s.lines > 1000 then table.remove(s.lines, 1) end
        end
        s.print("aslanOS Console")
        s.print("Type 'help' or 'neofetch'")
    end,

    draw = function(win)
        local inner = win.inner
        local s = win.state
        local w, h = inner.getSize()

        local outRows = h - 1
        local total = #s.lines
        local firstVisible = math.max(1, total - outRows + 1) - s.scroll
        if firstVisible < 1 then firstVisible = 1 end

        inner.setBackgroundColor(colors.black)
        inner.setTextColor(colors.white)
        inner.clear()

        for i = 1, outRows do
            local idx = firstVisible + i - 1
            local line = s.lines[idx]
            inner.setCursorPos(1, i)
            if line then
                if #line > w then line = line:sub(1, w) end
                inner.write(line)
            end
        end

        inner.setCursorPos(1, h)
        inner.clearLine()
        inner.setBackgroundColor(colors.black)
        inner.setTextColor(colors.lightGray)
        inner.write("> ")
        inner.setTextColor(colors.white)
        local inputStr = s.input
        if #inputStr > w - 3 then inputStr = inputStr:sub(-(w - 3)) end
        inner.write(inputStr)

        local cursorX = 3 + #inputStr
        if cursorX <= w then
            inner.setBackgroundColor(colors.white)
            inner.setTextColor(colors.black)
            inner.setCursorPos(cursorX, h)
            inner.write(" ")
        end

        inner.setBackgroundColor(colors.black)
        inner.setTextColor(colors.white)
    end,

    handle = function(win, event)
        local s = win.state
        local e = event[1]

        if e == "char" then
            local c = event[2]
            local b = c:byte()
            if b and b >= 32 then
                s.input = s.input .. c
                return true
            end
        elseif e == "paste" then
            s.input = s.input .. event[2]:gsub("[\n\t]", " ")
            return true
        elseif e == "key" then
            local k = event[2]
            if k == keys.backspace then
                s.input = s.input:sub(1, -2); return true
            elseif k == keys.enter then
                local cmd = s.input
                s.input = ""
                s.print("> " .. cmd)
                executeCommand(s, cmd, win)
                s.scroll = 0
                if s.closeRequested then
                    s.closeRequested = false
                    return "close"
                end
                return true
            elseif k == keys.pageUp then
                s.scroll = math.min(s.scroll + 5, math.max(0, #s.lines - 1))
                return true
            elseif k == keys.pageDown then
                s.scroll = math.max(0, s.scroll - 5)
                return true
            end
        end
    end,
}
