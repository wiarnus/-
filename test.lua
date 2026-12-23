-- Console для aslanOS — мини-терминал с командами и neofetch
-- Команды: help, ls, cd, pwd, cat, echo, clear, neofetch, time, date, exit
-- PgUp/PgDn — скролл вывода

local function join(dir, name)
    if dir == "/" then return "/" .. name end
    return dir .. "/" .. name
end

local function normalizePath(p)
    local parts = {}
    for seg in p:gmatch("[^/]+") do
        if seg == ".." then
            table.remove(parts)
        elseif seg ~= "." then
            parts[#parts+1] = seg
        end
    end
    return "/" .. table.concat(parts, "/")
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
    local w, h = win.w, win.h
    local pd = 0
    if peripheral and peripheral.getNames then
        pd = #peripheral.getNames()
    end
    local info = {
        "OS:       aslanOS 1.0",
        "Host:     " .. host,
        "Kernel:   " .. ver,
        "Uptime:   " .. string.format("%dh %dm %ds", uh, um, us),
        "Screen:   " .. w .. "x" .. h,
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
    local commandName, arg = cmd:match("^(%S+)%s*(.*)$")
    arg = arg or ""

    if commandName == "help" then
        s.print("Commands:")
        s.print("  help        - this help")
        s.print("  ls [dir]    - list files")
        s.print("  cd <dir>    - change directory")
        s.print("  pwd         - print current directory")
        s.print("  cat <file>  - print file content")
        s.print("  echo <text> - print text")
        s.print("  clear       - clear output")
        s.print("  neofetch    - system information")
        s.print("  time        - current time")
        s.print("  date        - current day")
        s.print("  exit        - close console")

    elseif commandName == "ls" then
        local dir
        if arg == "" then dir = s.cwd
        elseif arg:sub(1,1) == "/" then dir = normalizePath(arg)
        else dir = normalizePath(join(s.cwd, arg)) end
        if not fs.exists(dir) then s.print("No such directory: " .. dir); return end
        if not fs.isDir(dir) then s.print("Not a directory: " .. dir); return end
        local ok, files = pcall(fs.list, dir)
        if not ok then s.print("Cannot list: " .. dir); return end
        if #files == 0 then s.print("(empty)"); return end
        table.sort(files)
        for _, f in ipairs(files) do
            local full = join(dir, f)
            if fs.isDir(full) then
                s.print("[DIR]  " .. f .. "/")
            else
                local sz = 0
                local ok2, sz2 = pcall(fs.getSize, full)
                if ok2 then sz = sz2 end
                s.print("       " .. f .. "  (" .. sz .. "b)")
            end
        end

    elseif commandName == "cd" then
        local target
        if arg == "" then target = "/"
        elseif arg:sub(1,1) == "/" then target = normalizePath(arg)
        else target = normalizePath(join(s.cwd, arg)) end
        if not fs.exists(target) then s.print("No such directory: " .. target); return end
        if not fs.isDir(target) then s.print("Not a directory: " .. target); return end
        s.cwd = target

    elseif commandName == "pwd" then
        s.print(s.cwd)

    elseif commandName == "cat" then
        if arg == "" then s.print("Usage: cat <file>"); return end
        local target
        if arg:sub(1,1) == "/" then target = normalizePath(arg)
        else target = normalizePath(join(s.cwd, arg)) end
        if not fs.exists(target) then s.print("No such file: " .. target); return end
        if fs.isDir(target) then s.print("Is a directory: " .. target); return end
        local f = fs.open(target, "r")
        if not f then s.print("Cannot read: " .. target); return end
        local content = f.readAll() or ""
        f.close()
        content = content:gsub("\r\n", "\n"):gsub("\r", "\n")
        if content == "" then return end
        if content:sub(-1) == "\n" then content = content:sub(1, -2) end
        for line in (content .. "\n"):gmatch("(.-)\n") do
            s.print(line)
        end

    elseif commandName == "echo" then
        s.print(arg)

    elseif commandName == "clear" then
        s.lines = {}

    elseif commandName == "neofetch" then
        doNeofetch(s, win)

    elseif commandName == "time" then
        s.print(textutils.formatTime(os.time(), true))

    elseif commandName == "date" then
        s.print("Day " .. os.day())

    elseif commandName == "exit" then
        s.closeRequested = true

    else
        s.print("Unknown command: " .. commandName)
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

        s.print("aslanOS Console v1.0")
        s.print("Type 'help' for commands, 'neofetch' for info")
        s.print("")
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

        -- prompt
        inner.setCursorPos(1, h)
        inner.clearLine()
        inner.setBackgroundColor(colors.black)
        inner.setTextColor(colors.lightGray)
        inner.write("> ")
        inner.setTextColor(colors.white)
        local inputStr = s.input
        if #inputStr > w - 3 then
            inputStr = inputStr:sub(-(w - 3))
        end
        inner.write(inputStr)

        -- cursor (white block)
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
                s.input = s.input:sub(1, -2)
                return true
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
                s.scroll = s.scroll + 5
                if s.scroll > math.max(0, #s.lines - 1) then
                    s.scroll = math.max(0, #s.lines - 1)
                end
                return true
            elseif k == keys.pageDown then
                s.scroll = math.max(0, s.scroll - 5)
                return true
            end
        end
    end,
}
