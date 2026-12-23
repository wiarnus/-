-- Console — обёртка над shell + neofetch
-- Всё стандартное (ls, cat, help, time, ...) идёт через shell.run.
-- Своё: neofetch (новая команда), cd (state), clear, exit.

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

-- Виртуальный терминал: перехватывает вывод shell.
-- Важно: term.redirect требует, чтобы у объекта были ВСЕ методы,
-- которые есть у term.native(). Поэтому мы копируем их автоматически.
local function makeCatcher(w, h)
    local grid = {}
    for y = 1, h do
        grid[y] = {}
        for x = 1, w do grid[y][x] = " " end
    end
    local cx, cy = 1, 1

    local c = {}

    -- === основные методы, которые реально используются ===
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
        for y = 1, h do
            for x = 1, w do grid[y][x] = " " end
        end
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

    -- === заглушки для всего остального, что требует term.redirect ===
    local native = term.native and term.native() or term
    for k, v in pairs(native) do
        if type(k) == "string" and type(v) == "function" and not c[k] then
            c[k] = function() end
        end
    end

    -- на всякий случай — явные заглушки для методов, которые могут быть не в native
    c.setCursorBlink = c.setCursorBlink or function() end
    c.getCursorBlink = c.getCursorBlink or function() return false end
    c.isColor = c.isColor or function() return true end
    c.setPaletteColor = c.setPaletteColor or function() end
    c.setPaletteColour = c.setPaletteColour or function() end
    c.getPaletteColor = c.getPaletteColor or function() return 0 end
    c.getPaletteColour = c.getPaletteColour or function() return 0 end
    c.nativePaletteColor = c.nativePaletteColor or function() return 0 end
    c.nativePaletteColour = c.nativePaletteColour or function() return 0 end

    -- метатаблица как последний рубеж: любой неизвестный метод → no-op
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
    term.redirect(catcher)
    local unpackFn = table.unpack or unpack
    local ok, runOk, msg = pcall(shell.run, unpackFn(args))
    term.redirect(old)

    if not ok then
        return { "Error: " .. tostring(runOk) }
    elseif not runOk and msg then
        return { tostring(msg) }
    end
    return catcher.getLines()
end

-- ... остальной код (doNeofetch, executeCommand, return { ... }) без изменений ...
