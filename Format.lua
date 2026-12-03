ReadableMacroLibrary = {}
local RML = ReadableMacroLibrary

local function longEnd(source, startAt)
    local _, openerEnd, equals = string.find(source, "^%[(=*)%[", startAt)
    if not openerEnd then return nil end
    local _, close = string.find(source, "]" .. equals .. "]", openerEnd + 1, true)
    return close or string.len(source)
end

function RML.Format(source)
    local output = {}
    local depth, position = 0, 1
    local pending, atLineStart = "", true
    local function emit(value)
        if atLineStart then
            table.insert(output, string.rep("    ", depth))
        else
            table.insert(output, pending)
        end
        table.insert(output, value)
        pending, atLineStart = "", false
    end
    local function newline()
        if not atLineStart then table.insert(output, "\n") end
        pending, atLineStart = "", true
    end

    while position <= string.len(source) do
        local first = string.sub(source, position, position)
        local _, finish, word = string.find(source, "^([A-Za-z_][A-Za-z_0-9]*)", position)
        if word then
            if word == "end" or word == "elseif" or word == "else" or word == "until" then
                newline()
                depth = math.max(0, depth - 1)
            end
            emit(word)
            if word == "then" or word == "else" or word == "do" or word == "repeat" then
                depth = depth + 1
                newline()
            elseif word == "function" then
                -- Its closing end will align at this depth.
                depth = depth + 1
            end
        elseif first == "'" or first == '"' then
            finish = position + 1
            while finish <= string.len(source) do
                local char = string.sub(source, finish, finish)
                if char == first then break end
                if char == "\\" then finish = finish + 1 end
                finish = finish + 1
            end
            emit(string.sub(source, position, finish))
        elseif string.sub(source, position, position + 1) == "--" then
            finish = longEnd(source, position + 2)
            if not finish then
                local nextLine = string.find(source, "[\r\n]", position + 2)
                finish = (nextLine or (string.len(source) + 1)) - 1
            end
            emit(string.sub(source, position, finish))
        elseif first == "[" then
            finish = longEnd(source, position) or position
            emit(string.sub(source, position, finish))
        elseif first == "\r" or first == "\n" then
            newline()
            finish = position
        elseif first == " " or first == "\t" then
            pending = pending .. first
            finish = position
        else
            emit(first)
            finish = position
        end
        position = finish + 1
    end
    return table.concat(output)
end
