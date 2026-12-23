-- Console — хардкод-консоль, без redirect
-- Команды: help, ls, cd, pwd, cat, echo, clear, time, date, neofetch, wget, rm, exit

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

local function resolvePath(cwd, p)
    if p:sub(1, 1) == "/" then return normalizePath(p) end
    return normalizePath(join(cwd, p))
end

local function formatSize(n)
    if n < 1024 then return n .. "b" end
    if n < 1024 * 1024 then return string.format("%.1fkb", n / 1024) end
    return string.format("%.1fmb", n / 1024 / 1024)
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

local function cmdLs(s, arg)
    local target = (arg ~= "" and resolvePath(s.cwd, arg)) or s.cwd
    if not fs.exists(target) then
        s.print("ls: " .. target .. ": No such file or directory"); return
    end
    if not fs.isDir(target) then
        s.print("ls: " .. target .. ": Not a directory"); return
    end
    local ok, files = pcall(fs.list, target)
    if not ok then s.print("ls: cannot list " .. target); return end
    if #files == 0 then s.print("(empty)"); return end
    table.sort(files)
    for _, f in ipairs(files) do
        local full = join(target, f)
        if fs.isDir(full) then
            s.print("[DIR]  " .. f .. "/")
        else
            local sz = 0
            local ok2, sz2 = pcall(fs.getSize, full)
            if ok2 then sz = sz2 end
            s.print("       " .. f .. "  (" .. formatSize(sz) .. ")")
        end
    end
end

local function cmdCd(s, arg)
    local target
    if arg == "" then target = "/"
    else target = resolvePath(s.cwd, arg) end
    if not fs.exists(target) then
        s.print("cd: " .. target .. ": No such file or directory"); return
    end
    if not fs.isDir(target) then
        s.print("cd: " .. target .. ": Not a directory"); return
    end
    s.cwd = target
end

local function cmdCat(s, arg)
    if arg == "" then s.print("cat: missing filename"); return end
    local target = resolvePath(s.cwd, arg)
    if not fs.exists(target) then
        s.print("cat: " .. target .. ": No such file"); return
    end
    if fs.isDir(target) then
        s.print("cat: " .. target .. ": Is a directory"); return
    end
    local f = fs.open(target, "r")
    if not f then s.print("cat: cannot read " .. target); return end
    local content = f.readAll() or ""
    f.close()
    content = content:gsub("\r\n", "\n"):gsub("\r", "\n")
    if content == "" then return end
    if content:sub(-1) == "\n" then content = content:sub(1, -2) end
    for line in (content .. "\n"):gmatch("(.-)\n") do
        s.print(line)
    end
end

local function cmdWget(s, arg)
    if arg == "" then
        s.print("wget: missing URL")
        s.print("usage: wget <url> [filename]")
        return
    end
    local url, filename = arg:match("^(%S+)%s*(%S*)$")
    if not url then s.print("wget: invalid URL"); return end

    if not filename or filename == "" then
        filename = url:match("([^/]+)$") or "download"
        filename = filename:gsub("%?.*$", "")
        if filename == "" then filename = "download" end
    end

    local target = resolvePath(s.cwd, filename)

    s.print("Connecting to " .. url .. "...")
    local ok, handle, err = pcall(http.get, url)
    if not ok then
        s.print("wget: " .. tostring(handle)); return
    end
    if not handle then
        s.print("wget: " .. tostring(err or "request failed")); return
    end

    local content = handle.readAll()
    handle.close()

    if not content then
        s.print("wget: empty response"); return
    end

    local f, ferr = fs.open(target, "w")
    if not f then
        s.print("wget: cannot write " .. target .. ": " .. tostring(ferr)); return
    end
    f.write(content)
    f.close()
    s.print("Saved " .. #content .. " bytes to " .. target)
end

local function deleteRec(path)
    if not path or path == "/" then return false end
    if not fs.exists(path) then return false end
    if fs.isDir(path) then
        local ok, files = pcall(fs.list, path)
        if ok then
            for _, f in ipairs(files) do
                deleteRec(path .. "/" .. f)
            end
        end
        fs.delete(path)
    else
        fs.delete(path)
    end
    return true
end

local function cmdRm(s, arg)
    if arg == "" then
        s.print("rm: missing operand")
        s.print("usage: rm [-r] <path>")
        return
    end

    local flags, path = arg:match("^(%-%S+)%s+(.+)$")
    if not flags then
        flags = ""
        path = arg
    end

    if path == "" then
        s.print("rm: missing operand"); return
    end

    local target = resolvePath(s.cwd, path)

    -- защита от сноса корня
    if target == "/" then
        s.print("rm: refusing to remove '/'"); return
    end

    if not fs.exists(target) then
        s.print("rm: " .. target .. ": No such file or directory"); return
    end

    if fs.isDir(target) then
        if not flags:find("r") and not flags:find("R") then
            s.print("rm: " .. target .. ": Is a directory (use -r)")
            return
        end
        deleteRec(target)
        s.print("Removed directory " .. target)
    else
        fs.delete(target)
        s.print("Removed " .. target)
    end
end

local function executeCommand(s, cmd, win)
    cmd = cmd:gsub("^%s+", ""):gsub("%s+$", "")
    if cmd == "" then return end

    local commandName, arg = cmd:match("^(%S+)%s*(.*)$")
    arg = arg or ""

    if commandName == "help" then
        s.print("Commands:")
        s.print("  help              - this help")
        s.print("  ls [path]         - list files")
        s.print("  cd <path>         - change directory")
        s.print("  pwd               - current directory")
        s.print("  cat <file>        - print file")
        s.print("  echo <text>       - print text")
        s.print("  clear             - clear screen")
        s.print("  time              - current time")
        s.print("  date              - current day")
        s.print("  neofetch          - system info")
        s.print("  wget <url> [file] - download file")
        s.print("  rm [-r] <path>    - remove file/directory")
        s.print("  exit              - close console")

    elseif commandName == "ls" then cmdLs(s, arg)
    elseif commandName == "cd" then cmdCd(s, arg)
    elseif commandName == "pwd" then s.print(s.cwd)
    elseif commandName == "cat" then cmdCat(s, arg)
    elseif commandName == "echo" then s.print(arg)
    elseif commandName == "clear" then s.lines = {}
    elseif commandName == "time" then s.print(textutils.formatTime(os.time(), true))
    elseif commandName == "date" then s.print("Day " .. os.day())
    elseif commandName == "neofetch" then doNeofetch(s, win)
    elseif commandName == "wget" then cmdWget(s, arg)
    elseif commandName == "rm" then cmdRm(s, arg)
    elseif commandName == "exit" then s.closeRequested = true
    else
        s.print("Unknown command: " .. commandName)
        s.print("Try 'help'")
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
        s.print("Type 'help' or 'neofetch'")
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

        inner.setCursorPos(1, h)
        inner.clearLine()
        inner.setBackgroundColor(colors.black)
        inner.setTextColor(colors.lightGray)
        inner.write(s.cwd .. "> ")
        inner.setTextColor(colors.white)
        local prefixLen = #s.cwd + 2
        local inputStr = s.input
        local maxInput = w - prefixLen - 1
        if maxInput < 1 then maxInput = 1 end
        if #inputStr > maxInput then inputStr = inputStr:sub(-maxInput) end
        inner.write(inputStr)

        local cursorX = prefixLen + 1 + #inputStr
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
                s.print(s.cwd .. "> " .. cmd)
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
