local RML = ReadableMacroLibrary
RML.indentUnit = "    "

local function skipLongBracket(text, startAt)
    local _, openerEnd, equals = string.find(text, "^%[(=*)%[", startAt)
    if not openerEnd then return nil end
    local closer = "]" .. equals .. "]"
    if equals ~= "" then
        local _, last = string.find(text, closer, openerEnd + 1, true)
        return last
    end

    -- Lua 5.0 also allows nested plain long brackets.
    local depth, position = 1, openerEnd + 1
    while depth > 0 do
        local first, last = string.find(text, "[[", position, true)
        local closeStart, closeEnd = string.find(text, closer, position, true)
        if not closeStart then return nil end
        if first and first < closeStart then
            depth, position = depth + 1, last + 1
        else
            depth, position = depth - 1, closeEnd + 1
        end
    end
    return position - 1
end

local function skipQuoted(text, position, quote)
    position = position + 1
    while position <= string.len(text) do
        local char = string.sub(text, position, position)
        if char == quote then return position end
        if char == "\\" then position = position + 1 end
        position = position + 1
    end
end

local function isCodeAt(text, index)
    local position = 1
    while position < index do
        local char = string.sub(text, position, position)
        local last = position
        if char == "'" or char == '"' then
            last = skipQuoted(text, position, char)
        elseif string.find(text, "^%-%-", position) then
            position = position + 2
            if string.find(text, "^%[=*%[", position) then
                last = skipLongBracket(text, position)
            else
                last = string.find(text, "[\r\n]", position)
            end
        elseif char == "[" and string.find(text, "^%[=*%[", position) then
            last = skipLongBracket(text, position)
        end
        if not last or last >= index then return false end
        position = last + 1
    end
    return true
end

local function insertedNewline(before, after, cursor)
    if string.len(after) ~= string.len(before) + 1 then return nil end
    if not cursor then
        cursor = 1
        while cursor <= string.len(before)
            and string.sub(before, cursor, cursor) == string.sub(after, cursor, cursor) do
            cursor = cursor + 1
        end
        -- Runs of newlines are indistinguishable by content on the original client.
        while cursor > 1 and string.sub(after, cursor - 1, cursor - 1) == "\n" do
            cursor = cursor - 1
        end
    end
    if string.sub(after, cursor, cursor) == "\n"
        and string.sub(after, 1, cursor - 1) .. string.sub(after, cursor + 1) == before then
        return cursor
    end
end

function RML.NewlineIndent(before, after, cursor)
    local newline = insertedNewline(before, after, cursor)
    if not newline then return "" end
    local prefix = string.sub(after, 1, newline - 1)
    local _, _, line = string.find(prefix, "([^\r\n]*)$")
    local _, _, indent = string.find(line, "^([ \t]*)")
    local wordStart, _, word = string.find(line, "([%w_]+)[ \t]*$")
    if (word == "then" or word == "end")
        and isCodeAt(prefix, string.len(prefix) - string.len(line) + wordStart) then
        if word == "then" then return indent .. RML.indentUnit end
        if string.sub(indent, -1) == "\t" then return string.sub(indent, 1, -2) end
        return (string.gsub(indent, " ? ? ? ?$", "", 1))
    end
    return indent
end
