-- Explorer — дерево файлов с иконками
-- Эмодзи в шрифте CC нет, поэтому используются символы:
--   ▼ ▶ — папка раскрыта / свёрнута
--   ▪   — файл
--   │ ├ └ ─ — линии дерева
-- Управление:
--   ЛКМ по папке — раскрыть/свернуть
--   ЛКМ по файлу — выделить
--   ПКМ — контекстное меню
--   ↑↓ — навигация, Enter — раскрыть папку / открыть файл
--   ← — свернуть / к родителю, → — раскрыть
--   Delete — удалить, Backspace — к родителю

local function join(dir, name)
    if dir == "/" then return "/" .. name end
    return dir .. "/" .. name
end

local function parent(dir)
    if dir == "/" then return "/" end
    local p = dir:match("^(.*)/[^/]+$")
    if not p or p == "" then return "/" end
    return p
end

-- UTF-8 helpers
local function clen(str)
    local n, i = 0, 1
    while i <= #str do
        local b = str:byte(i)
        if b < 0x80 then i = i + 1
        elseif b < 0xE0 then i = i + 2
        elseif b < 0xF0 then i = i + 3
        else i = i + 4 end
        n = n + 1
    end
    return n
end

local function c2b(str, charPos)
    local i, n = 1, 1
    while i <= #str and n < charPos do
        local b = str:byte(i)
        if b < 0x80 then i = i + 1
        elseif b < 0xE0 then i = i + 2
        elseif b < 0xF0 then i = i + 3
        else i = i + 4 end
        n = n + 1
    end
    return i
end

-- filesystem
local function deleteRec(p)
    if not fs.exists(p) then return end
    if fs.isDir(p) then
        for _, f in ipairs(fs.list(p)) do deleteRec(p .. "/" .. f) end
        fs.delete(p)
    else
        fs.delete(p)
    end
end

local function splitLines(text)
    text = text:gsub("\r\n", "\n"):gsub("\r", "\n")
    local out = {}
    local start = 1
    while true do
        local i = text:find("\n", start, true)
        if i then
            out[#out+1] = text:sub(start, i-1)
            start = i + 1
        else
            out[#out+1] = text:sub(start)
            break
        end
    end
    return out
end

local function readFile(path)
    local f = fs.open(path, "r")
    if not f then return { "" } end
    local content = f.readAll() or ""
    f.close()
    if content == "" then return { "" } end
    if content:sub(-1) == "\n" then content = content:sub(1, -2) end
    if content == "" then return { "" } end
    content = content:gsub("\t", "    ")
    return splitLines(content)
end

local function saveFile(path, lines)
    local f = fs.open(path, "w")
    if not f then return false end
    f.write(table.concat(lines, "\n"))
    f.close()
    return true
end

-- TREE BUILDER
local function buildTree(root, expanded)
    local items = {}

    local function walk(path, name, gutter, connector, isRoot)
        local isDir = fs.isDir(path)
        local isExpanded = expanded[path] == true
        items[#items+1] = {
            path = path, name = name, isDir = isDir,
            expanded = isExpanded, gutter = gutter,
            connector = connector, isRoot = isRoot,
        }
        if isDir and isExpanded then
            local ok, files = pcall(fs.list, path)
            if ok then
                table.sort(files)
                local childGutter
                if isRoot then
                    childGutter = ""
                elseif connector == "├─" then
                    childGutter = gutter .. "│ "
                else
                    childGutter = gutter .. "  "
                end
                for i, f in ipairs(files) do
                    local full
                    if path == "/" then full = "/" .. f
                    else full = path .. "/" .. f end
                    local isLast = (i == #files)
                    walk(full, f, childGutter, isLast and "└─" or "├─", false)
                end
            end
        end
    end

    walk(root, "/", "", "", true)
    return items
end

local function rebuildTree(s, keepPath)
    s.items = buildTree("/", s.expanded)
    local target = keepPath or (s.items[s.sel] and s.items[s.sel].path)
    if target then
        for i, it in ipairs(s.items) do
            if it.path == target then s.sel = i return end
        end
    end
    if s.sel > #s.items then s.sel = #s.items end
    if s.sel < 1 then s.sel = 1 end
end

-- vertical cursor in editor
local function moveCursorVertical(s, delta)
    local target = s.cy + delta
    if target < 1 then target = 1 end
    if target > #s.lines then target = #s.lines end
    s.cy = target
    local maxCol = clen(s.lines[s.cy]) + 1
    if s.cx > maxCol then s.cx = maxCol end
end

-- RENDERING
local function drawTree(inner, win, s)
    local inner_w = win.w
    local listBottom = win.h - 1
    if s.mode == "input" or s.mode == "confirm" then listBottom = win.h - 2 end
    local vis = listBottom - 1

    if s.sel < s.scroll then s.scroll = s.sel end
    if s.sel > s.scroll + vis - 1 then s.scroll = s.sel - vis + 1 end
    local maxScroll = math.max(1, #s.items - vis + 1)
    if s.scroll > maxScroll then s.scroll = maxScroll end
    if s.scroll < 1 then s.scroll = 1 end

    for i = 1, vis do
        local idx = s.scroll + i - 1
        local item = s.items[idx]
        inner.setCursorPos(1, i + 1)
        inner.clearLine()
        if item then
            if idx == s.sel then
                inner.setBackgroundColor(colors.lightBlue)
                inner.setTextColor(colors.black)
            else
                inner.setBackgroundColor(colors.black)
                if item.isDir then inner.setTextColor(colors.yellow)
                else inner.setTextColor(colors.white) end
            end

            local line
            if item.isRoot then
                line = (item.expanded and "▼ " or "▶ ") .. "/"
            else
                local marker = item.isDir and (item.expanded and "▼" or "▶") or "▪"
                line = item.gutter .. item.connector .. marker .. " " .. item.name
            end
            if #line > inner_w then line = line:sub(1, inner_w) end
            inner.write(line)
        end
    end

    inner.setBackgroundColor(colors.black)
    inner.setTextColor(colors.white)
end

local function drawEditor(inner, win, s)
    local inner_w = win.w
    local vis = win.h - 2

    if s.cy < s.editScroll then s.editScroll = s.cy end
    if s.cy > s.editScroll + vis - 1 then s.editScroll = s.cy - vis + 1 end
    local maxScroll = math.max(1, #s.lines - vis + 1)
    if s.editScroll > maxScroll then s.editScroll = maxScroll end
    if s.editScroll < 1 then s.editScroll = 1 end

    if s.cx - s.hscroll < 1 then s.hscroll = s.cx - 1 end
    if s.cx - s.hscroll > inner_w then s.hscroll = s.cx - inner_w end
    if s.hscroll < 0 then s.hscroll = 0 end

    for i = 1, vis do
        local li = s.editScroll + i - 1
        inner.setBackgroundColor(colors.black)
        inner.setTextColor(colors.white)
        inner.setCursorPos(1, i + 1)
        inner.clearLine()
        local line = s.lines[li]
        if line then
            local lineLen = clen(line)
            if lineLen > s.hscroll then
                local bs = c2b(line, s.hscroll + 1)
                local endCol = math.min(s.hscroll + inner_w, lineLen)
                local be = c2b(line, endCol + 1) - 1
                inner.write(line:sub(bs, be))
            end
        end
    end

    local curVisRow = s.cy - s.editScroll + 1
    local curVisCol = s.cx - s.hscroll
    if curVisRow >= 1 and curVisRow <= vis
       and curVisCol >= 1 and curVisCol <= inner_w then
        local line = s.lines[s.cy] or ""
        local ch
        if s.cx <= clen(line) then
            local bs = c2b(line, s.cx)
            local be = c2b(line, s.cx + 1) - 1
            ch = line:sub(bs, be)
        else
            ch = " "
        end
        inner.setBackgroundColor(colors.white)
        inner.setTextColor(colors.black)
        inner.setCursorPos(curVisCol, curVisRow + 1)
        inner.write(ch)
    end

    inner.setBackgroundColor(colors.black)
    inner.setTextColor(colors.white)
end

local function drawMenu(inner, win, menu)
    local w = 0
    for _, it in ipairs(menu.items) do
        if #it.label > w then w = #it.label end
    end
    w = w + 2
    local h = #menu.items

    local x, y = menu.x, menu.y
    if x + w - 1 > win.w then x = win.w - w + 1 end
    if x < 1 then x = 1 end
    if y + h - 1 > win.h - 1 then y = win.h - h end
    if y < 2 then y = 2 end
    menu.drawX, menu.drawY, menu.drawW, menu.drawH = x, y, w, h

    for i = 1, h do
        inner.setBackgroundColor(colors.gray)
        inner.setTextColor(colors.white)
        inner.setCursorPos(x, y + i - 1)
        local text = " " .. menu.items[i].label
        text = text .. string.rep(" ", w - #text)
        inner.write(text)
    end
    inner.setBackgroundColor(colors.black)
    inner.setTextColor(colors.white)
end

-- APP
return {
    title = "Explorer",
    icon  = ">>",
    w = 50, h = 20,

    init = function(win)
        local s = win.state
        s.expanded = { ["/"] = true }
        s.items = buildTree("/", s.expanded)
        s.sel = 1
        s.scroll = 1
        s.mode = "normal"
        s.editScroll = 1
        s.hscroll = 0
        s.saveBtnX = 1
    end,

    draw = function(win)
        local inner = win.inner
        local s = win.state

        inner.setBackgroundColor(colors.blue)
        inner.setTextColor(colors.white)
        inner.setCursorPos(1, 1)
        inner.clearLine()
        local pathText
        if s.mode == "editor" then
            local btn = "[S] "
            local base = " Editing: " .. s.editName .. " "
            local maxBase = win.w - #btn
            if maxBase < 1 then maxBase = 1 end
            if #base > maxBase then base = base:sub(1, maxBase) end
            pathText = base .. string.rep(" ", win.w - #base - #btn) .. btn
            s.saveBtnX = win.w - #btn + 1
        else
            local cur = s.items[s.sel]
            local p = cur and cur.path or "/"
            pathText = " " .. p
            if #pathText > win.w then pathText = pathText:sub(1, win.w - 3) .. "..." end
            pathText = pathText .. string.rep(" ", win.w - #pathText)
        end
        inner.write(pathText)

        if s.mode == "editor" then
            drawEditor(inner, win, s)
        else
            drawTree(inner, win, s)
        end

        if s.mode == "input" or s.mode == "confirm" then
            inner.setBackgroundColor(colors.gray)
            inner.setTextColor(colors.white)
            inner.setCursorPos(1, win.h - 1)
            inner.clearLine()
            local text
            if s.mode == "input" then
                local label = s.inputAction == "newfile" and "File: " or "Dir:  "
                text = " " .. label .. s.input .. "_"
            else
                text = " " .. s.confirmText .. "  (Enter=yes Esc=no)"
            end
            if #text > win.w then text = text:sub(1, win.w) end
            inner.write(text .. string.rep(" ", win.w - #text))
        end

        if s.mode == "menu" and s.menu then
            drawMenu(inner, win, s.menu)
        end

        inner.setBackgroundColor(colors.black)
        inner.setTextColor(colors.white)
    end,

    handle = function(win, event)
        local s = win.state
        local e = event[1]

        -- INPUT
        if s.mode == "input" then
            if e == "char" then
                if event[2] ~= "/" then s.input = s.input .. event[2] end
                return true
            elseif e == "paste" then
                s.input = s.input .. (event[2]:gsub("[/\n\t]", ""))
                return true
            elseif e == "key" then
                local k = event[2]
                if k == keys.backspace then
                    s.input = s.input:sub(1, -2); return true
                elseif k == keys.enter then
                    if #s.input > 0 then
                        local full = join(s.inputDir or "/", s.input)
                        if not fs.exists(full) then
                            if s.inputAction == "newfile" then
                                local fh = fs.open(full, "w")
                                if fh then fh.close() end
                            elseif s.inputAction == "newdir" then
                                fs.makeDir(full)
                            end
                            s.expanded[s.inputDir or "/"] = true
                            rebuildTree(s, full)
                        end
                    end
                    s.mode = "normal"; s.input = ""; return true
                elseif k == keys.escape then
                    s.mode = "normal"; s.input = ""; return true
                end
            end
            return false
        end

        -- CONFIRM
        if s.mode == "confirm" then
            if e == "key" then
                local k = event[2]
                if k == keys.enter then
                    deleteRec(s.pendingPath)
                    rebuildTree(s)
                    s.mode = "normal"; return true
                elseif k == keys.escape then
                    s.mode = "normal"; return true
                end
            end
            return false
        end

        -- MENU
        if s.mode == "menu" then
            if e == "mouse_click" then
                local mx, my = event[3], event[4]
                local m = s.menu
                if m and m.drawX and mx >= m.drawX and mx < m.drawX + m.drawW
                   and my >= m.drawY and my < m.drawY + m.drawH then
                    local idx = my - m.drawY + 1
                    local item = m.items[idx]
                    if item then
                        local action = item.action
                        local cur = s.items[s.sel]
                        if action == "edit" and cur and not cur.isDir then
                            s.editPath = cur.path
                            s.editName = cur.name
                            s.lines = readFile(cur.path)
                            s.cx, s.cy = 1, 1
                            s.editScroll = 1
                            s.hscroll = 0
                            s.mode = "editor"
                        elseif action == "delete" and cur then
                            s.pendingPath = cur.path
                            s.confirmText = "Delete " .. cur.name .. "?"
                            s.mode = "confirm"
                        elseif action == "newfile" then
                            s.inputAction = "newfile"
                            s.inputDir = "/"
                            s.input = ""
                            s.mode = "input"
                        elseif action == "newdir" then
                            s.inputAction = "newdir"
                            s.inputDir = "/"
                            s.input = ""
                            s.mode = "input"
                        elseif action == "newfilehere" and cur and cur.isDir then
                            s.inputAction = "newfile"
                            s.inputDir = cur.path
                            s.input = ""
                            s.mode = "input"
                        elseif action == "newdirhere" and cur and cur.isDir then
                            s.inputAction = "newdir"
                            s.inputDir = cur.path
                            s.input = ""
                            s.mode = "input"
                        end
                    end
                end
                if s.mode == "menu" then s.mode = "normal"; s.menu = nil end
                return true
            elseif e == "key" and event[2] == keys.escape then
                s.mode = "normal"; s.menu = nil; return true
            end
            return false
        end

        -- EDITOR
        if s.mode == "editor" then
            if e == "char" then
                local c = event[2]
                if c == "\n" then
                    local line = s.lines[s.cy]
                    local bi = c2b(line, s.cx)
                    s.lines[s.cy] = line:sub(1, bi - 1)
                    table.insert(s.lines, s.cy + 1, line:sub(bi))
                    s.cy = s.cy + 1; s.cx = 1
                    saveFile(s.editPath, s.lines)
                elseif c == "\t" then
                    local line = s.lines[s.cy]
                    local bi = c2b(line, s.cx)
                    s.lines[s.cy] = line:sub(1, bi - 1) .. "    " .. line:sub(bi)
                    s.cx = s.cx + 4
                    saveFile(s.editPath, s.lines)
                else
                    local b = c:byte()
                    if b and b >= 32 then
                        local line = s.lines[s.cy]
                        local bi = c2b(line, s.cx)
                        s.lines[s.cy] = line:sub(1, bi - 1) .. c .. line:sub(bi)
                        s.cx = s.cx + 1
                        saveFile(s.editPath, s.lines)
                    end
                end
                return true

            elseif e == "paste" then
                local text = event[2]
                if not text or text == "" then return true end
                text = text:gsub("\t", "    ")
                local lines = splitLines(text)
                local cur = s.lines[s.cy]
                local bi = c2b(cur, s.cx)
                local before = cur:sub(1, bi - 1)
                local after = cur:sub(bi)
                if #lines == 1 then
                    s.lines[s.cy] = before .. lines[1] .. after
                    s.cx = s.cx + clen(lines[1])
                else
                    s.lines[s.cy] = before .. lines[1]
                    for i = 2, #lines - 1 do
                        table.insert(s.lines, s.cy + i - 1, lines[i])
                    end
                    table.insert(s.lines, s.cy + #lines - 1, lines[#lines] .. after)
                    s.cy = s.cy + #lines - 1
                    s.cx = clen(lines[#lines]) + 1
                end
                saveFile(s.editPath, s.lines)
                return true

            elseif e == "mouse_click" then
                if event[2] ~= 1 then return false end
                local mx, my = event[3], event[4]
                if my == 1 and mx >= s.saveBtnX then
                    saveFile(s.editPath, s.lines)
                    s.mode = "normal"
                    rebuildTree(s, s.editPath)
                    return true
                end
                if my < 2 or my > win.h - 1 then return false end
                local li = s.editScroll + (my - 2)
                if li < 1 or li > #s.lines then return false end
                s.cy = li
                local lineLen = clen(s.lines[li])
                local col = math.min(mx + s.hscroll, lineLen + 1)
                if col < 1 then col = 1 end
                s.cx = col
                return true

            elseif e == "key" then
                local k = event[2]
                if k == keys.backspace then
                    if s.cx > 1 then
                        local line = s.lines[s.cy]
                        local bi = c2b(line, s.cx)
                        local biPrev = c2b(line, s.cx - 1)
                        s.lines[s.cy] = line:sub(1, biPrev - 1) .. line:sub(bi)
                        s.cx = s.cx - 1
                    elseif s.cy > 1 then
                        local prev, cur = s.lines[s.cy - 1], s.lines[s.cy]
                        s.lines[s.cy - 1] = prev .. cur
                        table.remove(s.lines, s.cy)
                        s.cy = s.cy - 1
                        s.cx = clen(prev) + 1
                    end
                    saveFile(s.editPath, s.lines)
                    return true
                elseif k == keys.enter then
                    local line = s.lines[s.cy]
                    local bi = c2b(line, s.cx)
                    s.lines[s.cy] = line:sub(1, bi - 1)
                    table.insert(s.lines, s.cy + 1, line:sub(bi))
                    s.cy = s.cy + 1; s.cx = 1
                    saveFile(s.editPath, s.lines)
                    return true
                elseif k == keys.left then
                    if s.cx > 1 then s.cx = s.cx - 1
                    elseif s.cy > 1 then
                        s.cy = s.cy - 1; s.cx = clen(s.lines[s.cy]) + 1
                    end
                    return true
                elseif k == keys.right then
                    if s.cx <= clen(s.lines[s.cy]) then s.cx = s.cx + 1
                    elseif s.cy < #s.lines then
                        s.cy = s.cy + 1; s.cx = 1
                    end
                    return true
                elseif k == keys.up then moveCursorVertical(s, -1); return true
                elseif k == keys.down then moveCursorVertical(s, 1); return true
                elseif k == keys.home then s.cx = 1; return true
                elseif k == keys["end"] then s.cx = clen(s.lines[s.cy]) + 1; return true
                elseif k == keys.pageUp then moveCursorVertical(s, -(win.h - 2)); return true
                elseif k == keys.pageDown then moveCursorVertical(s, win.h - 2); return true
                end
                return false
            end
            return false
        end

        -- NORMAL MODE
        if e == "mouse_click" then
            local btn, mx, my = event[2], event[3], event[4]
            if my >= 2 and my <= win.h - 1 then
                local idx = s.scroll + (my - 2)
                local item = s.items[idx]

                if btn == 2 then
                    if item then
                        s.sel = idx
                        if item.isDir then
                            s.menu = { x = mx, y = my, items = {
                                { label = "New File Here",   action = "newfilehere" },
                                { label = "New Folder Here", action = "newdirhere" },
                                { label = "Delete",          action = "delete" },
                            } }
                        else
                            s.menu = { x = mx, y = my, items = {
                                { label = "Edit",   action = "edit" },
                                { label = "Delete", action = "delete" },
                            } }
                        end
                    else
                        s.menu = { x = mx, y = my, items = {
                            { label = "New File",   action = "newfile" },
                            { label = "New Folder", action = "newdir" },
                        } }
                    end
                    s.mode = "menu"
                    return true

                elseif btn == 1 then
                    if item then
                        s.sel = idx
                        if item.isDir then
                            if s.expanded[item.path] then
                                s.expanded[item.path] = nil
                            else
                                s.expanded[item.path] = true
                            end
                            rebuildTree(s, item.path)
                        end
                        return true
                    end
                end
            end

        elseif e == "key" then
            local k = event[2]
            local cur = s.items[s.sel]

            if k == keys.up then
                s.sel = math.max(1, s.sel - 1); return true

            elseif k == keys.down then
                if #s.items > 0 then s.sel = math.min(#s.items, s.sel + 1) end
                return true

            elseif k == keys.enter then
                if cur and cur.isDir then
                    if s.expanded[cur.path] then
                        s.expanded[cur.path] = nil
                    else
                        s.expanded[cur.path] = true
                    end
                    rebuildTree(s, cur.path)
                    return true
                elseif cur then
                    s.editPath = cur.path
                    s.editName = cur.name
                    s.lines = readFile(cur.path)
                    s.cx, s.cy = 1, 1
                    s.editScroll = 1
                    s.hscroll = 0
                    s.mode = "editor"
                    return true
                end

            elseif k == keys.left then
                if cur and cur.isDir and cur.expanded then
                    s.expanded[cur.path] = nil
                    rebuildTree(s, cur.path)
                    return true
                elseif cur then
                    local pp = parent(cur.path)
                    if pp ~= cur.path then
                        for i, it in ipairs(s.items) do
                            if it.path == pp then s.sel = i break end
                        end
                    end
                    return true
                end

            elseif k == keys.right then
                if cur and cur.isDir and not cur.expanded then
                    s.expanded[cur.path] = true
                    rebuildTree(s, cur.path)
                    return true
                end

            elseif k == keys.delete then
                if cur then
                    s.pendingPath = cur.path
                    s.confirmText = "Delete " .. cur.name .. "?"
                    s.mode = "confirm"
                    return true
                end

            elseif k == keys.backspace then
                if cur then
                    local pp = parent(cur.path)
                    if pp ~= cur.path then
                        for i, it in ipairs(s.items) do
                            if it.path == pp then s.sel = i break end
                        end
                    end
                    return true
                end
            end
        end
    end,

    blur = function(win)
        local s = win.state
        if s.mode == "menu" then s.mode = "normal"; s.menu = nil end
        if s.mode == "editor" and s.editPath then saveFile(s.editPath, s.lines) end
    end,

    close = function(win)
        local s = win.state
        if s.mode == "editor" and s.editPath then saveFile(s.editPath, s.lines) end
    end,
}