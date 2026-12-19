-- add_word_filter.lua
-- 作用：屏蔽"刚被删除"的词（免部署即时生效）
--   词库里已加载的候选无法从内存移除，只能在这里过滤掉
-- 用法：schema 的 filters 加一行  - lua_filter@*add_word_filter
-- ★ 已挪到 lua/OJC/ 下；与其它模块同样的兜底：
--   部分发行版 librime-lua 的 package.path 不含用户 lua 目录 → require 会失败，
--   这时按绝对路径 dofile 加载同一份 add_word.lua。
local ok_mod, addword = pcall(require, "OJC.add_word")
if not ok_mod and rime_api and rime_api.get_user_data_dir then
    local ok_dir, dir = pcall(rime_api.get_user_data_dir)
    if ok_dir and dir then
        if dir:sub(-1) ~= "/" then dir = dir .. "/" end
        ok_mod, addword = pcall(dofile, dir .. "lua/OJC/add_word.lua")
    end
end
if not ok_mod or type(addword) ~= "table" then
    addword = { has_deleted = function() return false end,
                is_deleted = function() return false end }
end

local function filter(input, env)
    -- 快速路径：没有删除记录时直接放行（零查询开销，绝大多数时候走这里）
    if not addword.has_deleted() then
        for cand in input:iter() do
            yield(cand)
        end
        return
    end

    local code = env.engine.context.input or ""
    for cand in input:iter() do
        if cand.type ~= "add_word" and addword.is_deleted(code, cand.text) then
            -- 跳过：这个词刚被删掉（重新部署后由词库层面消失）
        else
            yield(cand)
        end
    end
end

return filter
