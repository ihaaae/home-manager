-- =======================================
-- 小鹤音形 · 在线加词 / 减词
--
-- 用法：
--   加词： 1 → 打出要加的词（上屏）→ 输入 ojc → 输入编码 → 回车
--   减词： 2 → 打出要删的词（上屏）→ 输入 ojc → 输入编码 → 回车
--
--   ★ 新增（词尾编码）：
--   加词： 1 →「泽北 zebw」（上屏）→ 输入 ojc        → 直接写库，无需再输编码
--   减词： 2 →「泽北 zebw」（上屏）→ 输入 ojc        → 直接删词
--   （末尾"空格 + 纯字母数字编码"会被自动识别成编码；平时不用它也没影响）
--
-- 核心规则：
--   * 必须按 1/2 才会进入流程；没按就是普通输入（ojc 正常上屏）
--   * 1/2 用过一次即作废 —— 想再加词必须重新按 1/2
--   * 取词范围：只取"这次按的 1/2 之后"新上屏的内容
--     （实现：记录已消费的历史条数，扫描只从它之后开始）
--
-- 注意：librime-lua 的 processor 必须返回数字
--   1 = kAccepted（吞掉按键）  2 = kNoop（放行给其他处理器）
--
-- 写入：YH.txt（stabledb 文本格式：词<TAB>编码）
-- ======================================

local M = {}

-- ===================== 配置区 ========
local CONFIG = {
    trigger_sequence = "ojc",                -- 触发序列
    add_markers      = { "1", "１" },        -- 加词标记
    delete_markers   = { "2", "２" },        -- 减词标记
    target_file      = "flypy_user.txt",             -- 写入目标（相对 Rime 用户目录）
    confirm_keys     = { 0xFF0D, 0xFF09, 0x20 },  -- 回车 / Tab / 空格
    cancel_key       = 0xFF1B,               -- Esc
    backspace_key    = 0xFF08,               -- 退格
    max_code_len     = 20,                   -- 编码最长位数（手输编码 + 词尾编码，都用这个上限）
    max_word_len     = 60,                   -- 作为词的最大字节数
    history_size     = 10,                   -- 最多往回扫描多少条历史
    mem_quality      = 0,                 -- 刚加的词在候选里的权重

    -- ★ 词尾编码识别：形如「1泽北 zebw」→ 收进的内容末尾是「空格 + 编码」时，
    --   自动把编码拆出来，ojc 触发后直接写库，不用再手输一遍编码。
    --   例：1泽北 zebw → ojc   即完成加词。
    --   编码长度上限跟 max_code_len 一致（上面那个值写几，这里就是几）
    smart_code       = true,                 -- 总开关
}
-- ======================================


-- 运行状态
local state = { active = false, word = "", code = "", mode = "add", result = nil,
                auto = false }   -- auto = 编码来自"词尾自动识别"
-- ★ 取词方式：按 1/2 之后【增量捕获】新上屏的内容
--   为什么不用"位置"定位？Rime 上屏历史最多 20 条、满了会滚动，
--   而词（如「和是」）可能重复出现，用内容/条数找位置都会出错，
--   表现为"连续加同一个词，字越攒越多"。
--   现在改为：每次按键时增量地把新上屏内容收进词表，
--   ojc 时直接用这个词表 —— 不依赖任何位置计算。
local collecting = false     -- 是否处于"按了 1/2、正在收集"状态
local collected = {}         -- 收集到的词内容
local collected_mode = nil   -- "add" / "delete"
-- ★ 修复"重复字词只收一个"：不再靠"条数差 / 最后一条变没变"判断，
--   改为每次按键保存"整条历史快照"，用后缀=前缀对齐，
--   数出中间新上了几条（内容重复多少次都能数对）。
local snap = {}              -- 上次按键时的完整历史（文本数组，旧→新）

-- 内存词表：加词后立刻可用（无需部署）；重新部署后自动清空，由词库接管
local mem_words = {}         -- code -> { {text=词}, ... }

-- 已删除的词（供 filter 屏蔽）：deleted[code][text] = true
--   ★ 按"编码 + 词"精确屏蔽：同一个词的其他编码不受影响
local deleted = {}

-- ---------- 供 filter 调用 ----------
function M.is_deleted(code, text)
    local t = deleted[code]
    return t ~= nil and t[text] == true
end

function M.has_deleted()
    return next(deleted) ~= nil
end

local function set_deleted(code, text, flag)
    local t = deleted[code]
    if flag then
        if not t then t = {}; deleted[code] = t end
        t[text] = true
    elseif t then
        t[text] = nil
        if next(t) == nil then deleted[code] = nil end
    end
end

-- ---------- 工具 ----------
local function log_error(msg)
    local ok, f = pcall(io.open,
        rime_api.get_user_data_dir() .. "/add_word_error.log", "a")
    if ok and f then
        f:write(os.date("%Y-%m-%d %H:%M:%S ") .. tostring(msg) .. "\n")
        f:close()
    end
end

local function trim(s)
    if not s then return "" end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function is_marker(t, markers)
    if not t then return false end
    local v = t:gsub("%s", "")
    for _, m in ipairs(markers) do
        if v == m then return true end
    end
    return false
end

local function sanitize_word(w)
    if not w then return "" end
    return (w:gsub("[\t\r\n%z\1-\31\127]", ""))
end

local function is_code_char(kc)
    return (kc >= 0x30 and kc <= 0x39)
        or (kc >= 0x41 and kc <= 0x5A)
        or (kc >= 0x61 and kc <= 0x7A)
        or kc == 0x3B or kc == 0x27
end

local function read_all(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local data = f:read("*a")
    f:close()
    return data
end

local function write_all(path, data)
    local f = io.open(path, "wb")
    if not f then return false end
    f:write(data)
    f:close()
    return true
end

-- 读 Rime 内核的上屏历史（旧 → 新）
local function read_history(ctx)
    local h = ctx and ctx.commit_history
    if not h then return {} end
    local list = {}
    if h.to_table then
        local ok, r = pcall(h.to_table, h)
        if ok and type(r) == "table" then list = r end
    end
    return list
end

local function take_snapshot(ctx)
    local list = read_history(ctx)
    local out = {}
    for i = 1, #list do
        out[i] = (list[i] and list[i].text) or ""
    end
    return out
end

local function set_prompt(ctx, msg)
    local comp = ctx.composition
    if comp and not comp:empty() then
        comp:back().prompt = msg
    end
end

local function show_code(ctx, code)
    if code == "" then
        ctx.input = "'"
    else
        ctx.input = code
    end
end

local function op_name()
    return (state.mode == "delete") and "减词" or "加词"
end

-- ---------- 增量收集 ----------
--   每次按键时调用：把内核历史里"新出现"的上屏内容追加进 collected。
--   ★ 修复点：内核历史是容量 20 的环形队列（满了会滚掉最旧的、条数恒定），
--     旧代码靠"条数差 / 最后一条变没变"判断新内容，
--     连续上屏相同内容（如「和和和和和」）时会漏掉。
--     现在改为"整条历史快照对齐"：每次把当前历史与上次快照做
--     后缀=前缀对齐（从 0 开始找最少滚掉的条数），
--     无论内容是否重复，都能准确数出中间新上了几条。
--   内核历史被清空（删字）→ 停止收集并视为取消。
local function track(ctx)
    local list = read_history(ctx)
    local n = #list

    -- 内核历史被清空 = 用户删除了内容 → 取消本次收集
    if n == 0 then
        if collecting then
            collecting = false
            collected = {}
            collected_mode = nil
            state.result = "已取消（改完后请重新按 1/2）"
        end
        snap = {}
        return
    end

    -- 本次快照
    local now = {}
    for i = 1, n do
        now[i] = (list[i] and list[i].text) or ""
    end

    if not collecting then
        snap = now
        return
    end

    -- 快照对齐：找"最少滚掉 d 条"能对上的位置，数出新增条数
    local A, B = #snap, n
    if A == 0 then
        for i = 1, B do
            if now[i] ~= "" then collected[#collected + 1] = now[i] end
        end
    else
        for d = 0, A - 1 do
            local m = A - d                      -- 重叠长度：旧快照[d+1..A] 应等于 新历史[1..m]
            if m <= B then
                local ok = true
                for i = 1, m do
                    if snap[d + i] ~= now[i] then ok = false break end
                end
                if ok then
                    for i = m + 1, B do
                        if now[i] ~= "" then collected[#collected + 1] = now[i] end
                    end
                    break
                end
            end
        end
    end
    snap = now
end

-- 收集到的内容里，"真正的词部分"有几条（排除开头的 1/2 标记）
local function word_part_count()
    local c = 0
    for i = 1, #collected do
        local t = collected[i]
        if i == 1 and (is_marker(t, CONFIG.add_markers)
            or is_marker(t, CONFIG.delete_markers)) then
            -- 标记本身不算
        else
            c = c + 1
        end
    end
    return c
end

-- 取词：直接用收集到的内容（按 1/2 之后的上屏内容）
local function peek_history(ctx)
    if not collecting then return "", nil end
    local parts = {}
    for i = 1, #collected do
        local t = collected[i]
        -- 只跳过"第一条且确实是 1/2 标记"的那条（标记本身不算词）
        if i == 1 and (is_marker(t, CONFIG.add_markers)
            or is_marker(t, CONFIG.delete_markers)) then
            -- 跳过标记
        else
            parts[#parts + 1] = t
        end
    end
    return table.concat(parts), collected_mode
end

-- ★ 词尾编码识别：「泽北 zebw」→ 词「泽北」、编码「zebw」
--   触发条件：内容里最后一个空格之后是"纯码字符"（字母/数字/;/'），
--   且这个空格前面还有内容（否则整条都是编码，没有词）。
--   例：
--     「泽北 zebw」→ 词=泽北     编码=zebw
--     「泽北 zebw 123」→ 后段不是纯码 → 不拆（照旧当词）
--     「泽北 zebw zebw」→ 会被当成"词=泽北 zebw"「编码=zebw」（想加含空格的词时别用它）
--   返回：word, code（没有可拆的编码时 code 为 nil）
local function smart_split(text)
    if not CONFIG.smart_code then return text, nil end
    if not text or text == "" then return text, nil end
    if text:find("\n") then return text, nil end     -- 多段上屏（词跨了几段）不拆
    -- ★ 从右往左扫描，找"最后一个分隔符"及其后的编码段。
    --   分隔符 = 半角空格 / 制表符 / 全角空格(U+3000)。
    --   注意：全角空格必须整体匹配 3 字节（E3 80 83），
    --   因为它的尾字节 0x83 与部分汉字的尾字节相同，按字节判断会切坏词。
    local n = #text
    local i = n
    -- 1) 从尾部向前跳过"空格们"（先定位结尾的空白）
    while i >= 1 do
        local b = text:byte(i)
        if b == 32 or b == 9 then
            i = i - 1
        elseif i >= 3 and text:sub(i - 2, i) == "\227\128\128" then
            i = i - 3
        else
            break
        end
    end
    -- i 现在指向"结尾编码段"的最后一个字节
    local code_end = i
    if code_end < 1 then return text, nil end        -- 整条都是空格
    -- 2) 再向前找编码段的起点，直到遇到分隔符
    local j = code_end
    while j >= 1 do
        local b = text:byte(j)
        if b == 32 or b == 9 then break end
        if j >= 3 and text:sub(j - 2, j) == "\227\128\128" then break end
        j = j - 1
    end
    local code = text:sub(j + 1, code_end)
    -- 去掉词尾的空格（半角 + 全角）
    local word = text:sub(1, j)
    while true do
        local t = word:gsub("[ \t]+$", "")
        if t:sub(-3) == "\227\128\128" then
            word = t:sub(1, -4)          -- 去掉末尾的全角空格，继续循环
        else
            word = t
            break
        end
    end
    if word == "" then return text, nil end          -- 空格前没内容
    if #code == 0 or #code > CONFIG.max_code_len then return text, nil end
    if not code:match("^[0-9A-Za-z;']+$") then return text, nil end
    return word, code
end

-- ---------- 词库操作 ----------
local function append_entry(word, code)
    local path = rime_api.get_user_data_dir() .. "/" .. CONFIG.target_file
    local content = read_all(path)
    if not content then
        return false, "⚠ 找不到词库文件：" .. CONFIG.target_file
    end
    for line in content:gmatch("[^\r\n]+") do
        local w, c = line:match("^([^\t]+)\t([^\t]*)")
        if w == word and c == code then
            return false, "⚠ 已存在：" .. word .. " → " .. code
        end
    end
    if content ~= "" and content:sub(-1) ~= "\n" then
        content = content .. "\n"
    end
    if not write_all(path, content .. word .. "\t" .. code .. "\n") then
        return false, "⚠ 词库文件不可写：" .. CONFIG.target_file
    end
    return true, "✓ 已加入词库：" .. word .. " → " .. code
end

local function remove_entry(word, code)
    local path = rime_api.get_user_data_dir() .. "/" .. CONFIG.target_file
    local content = read_all(path)
    if not content then
        return false, "⚠ 找不到词库文件：" .. CONFIG.target_file
    end
    local out, removed = {}, 0
    for line in (content .. "\n"):gmatch("([^\n]*)\n") do
        local clean = line:gsub("\r$", "")
        local w, c = clean:match("^([^\t]+)\t([^\t]*)")
        if w == word and c == code then
            removed = removed + 1
        else
            table.insert(out, line)
        end
    end
    if removed == 0 then
        return false, "⚠ 未找到词条：" .. word .. " → " .. code
    end
    if not write_all(path, table.concat(out, "\n")) then
        return false, "⚠ 词库文件不可写：" .. CONFIG.target_file
    end
    return true, "✓ 已删除 " .. removed .. " 条：" .. word .. " → " .. code
end

-- 结束本次操作
local function finish(ctx, msg)
    state.active = false
    -- ★ 结束本次操作（成功 / 取消 都走这里）→ 一定要清掉收集状态，
    --   否则下次按 1/2 时"开始收集"被跳过，词会一直累加
    collecting, collected, collected_mode = false, {}, nil
    state.word, state.code = "", ""
    state.auto = false
    -- ★ 输入区只放占位符，不保留旧编码
    --   （保留旧编码会让下次按 1/2 时"输入区不为空"，标记被当成普通字符）
    ctx.input = "'"
    if msg then
        state.result = msg
        set_prompt(ctx, msg)
    end
end

-- ---------- 提交（写库 / 删库）----------
--   回车确认 与 "词尾自动带编码" 两条路径共用这段逻辑
--   code 缺省时用 state.code
local function do_commit(ctx, code)
    code = code or state.code
    if not code or code == "" then
        finish(ctx, "已退出" .. op_name())
        return 1
    end
    state.code = code
    local _, msg
    if state.mode == "delete" then
        local ok, m = remove_entry(state.word, code)
        msg = m
        if ok then
            set_deleted(code, state.word, true)
            -- ★ 同时从内存词表移除，否则"刚加过的词"仍能打出来
            --   （那正是"减词后不部署还能打出该词"的原因）
            local mlist = mem_words[code]
            if mlist then
                for i = #mlist, 1, -1 do
                    if mlist[i].text == state.word then
                        table.remove(mlist, i)
                    end
                end
                if #mlist == 0 then mem_words[code] = nil end
            end
            msg = (msg or "") .. "（已即时删除；部署后彻底消失）"
        end
    else
        local ok, m = append_entry(state.word, code)
        msg = m
        if ok then
            set_deleted(code, state.word, false)
            local list = mem_words[code]
            if not list then list = {}; mem_words[code] = list end
            local dup = false
            for _, e in ipairs(list) do
                if e.text == state.word then dup = true break end
            end
            if not dup then table.insert(list, { text = state.word }) end
            msg = (msg or "") .. "（已即时生效；部署后由词库接管）"
        end
    end
    finish(ctx, msg)
    return 1
end

-- ---------- Translator：为刚加的词提供候选 ----------
local function translator_func(input, seg, env)
    if not input or input == "" then return end
    local list = mem_words[input]
    if not list then return end
    for _, e in ipairs(list) do
        local cand = Candidate("add_word", seg.start, seg._end, e.text, "")
        pcall(function() cand.quality = CONFIG.mem_quality end)
        yield(cand)
    end
end

-- ---------- Processor ----------
local tail = ""

local function processor(key, env)
    local ctx = env.engine.context
    local kc = key.keycode
    local tn = #CONFIG.trigger_sequence

    -- ★ 只有"正在收集"时才需要读内核上屏历史（track）：
    --   平时打字跳过这一步，省掉每次按键"把上屏历史转成表 + 造快照"的开销。
    --   （按 1/2 开始收集时会重新拍快照 snap = take_snapshot(ctx)，所以安全）
    if collecting then
        track(ctx)                               -- 增量收集新上屏的内容
    end

    -- 结果提示还挂着：清掉提示本身
    --   ★ 一律放行（return 2），绝不吞键 —— 吞掉退格会导致"删除键不好使"
    if state.result then
        state.result = nil
        -- ★ 只清掉"自己放的那个占位符"（输入区为空或只剩 '），
        --   绝不 ctx:clear() 掉用户正在打的输入（否则会把计算器算式等一起清空）
        local cur_input = ctx.input or ""
        if kc ~= CONFIG.backspace_key and (cur_input == "" or cur_input == "'") then
            ctx:clear()
        end
        -- ★ 如果这个键正是 1/2 标记，清掉提示后继续把它当标记处理
        --   （否则"删字取消后重新按 1"要按两次才生效）
        local is_marker_key = false
        if kc >= 0x21 and kc <= 0x7E then
            local ck = string.char(kc)
            is_marker_key = is_marker(ck, CONFIG.add_markers)
                or is_marker(ck, CONFIG.delete_markers)
        end
        if not is_marker_key then
            return 2
        end
    end

    if key:release() then
        return 2
    end

    -- ① 编码输入阶段
    if state.active then
        -- ★ 逃生通道：刚进模式（还没输入编码）时按 1/2 → 取消当前，重新开始
        --   避免卡在模式里导致后续操作全被当成编码（"按不出 ojc"的现象）
        --   注意：已经输入过编码就不算逃生，否则编码里的 1/2 会被误判
        local cur_input = ctx.input or ""
        if (cur_input == "" or cur_input == "'") and kc >= 0x21 and kc <= 0x7E then
            local c1 = string.char(kc)
            if is_marker(c1, CONFIG.add_markers)
                or is_marker(c1, CONFIG.delete_markers) then
                finish(ctx, "已取消" .. op_name() .. "（可重新按 1/2 开始）")
                return 1
            end
        end

        local is_confirm = false
        for _, k in ipairs(CONFIG.confirm_keys) do
            if kc == k then is_confirm = true break end
        end

        if is_confirm then
            return do_commit(ctx)
        elseif kc == CONFIG.cancel_key then
            finish(ctx, "已取消" .. op_name())
            return 1
        elseif kc == CONFIG.backspace_key then
            if #state.code > 0 then
                state.code = state.code:sub(1, #state.code - 1)
                show_code(ctx, state.code)
                set_prompt(ctx, "✎ " .. op_name() .. "《" .. state.word
                    .. "》→  编码：" .. (state.code ~= "" and state.code or "（待输入）"))
                return 1                  -- 编码非空：吞掉（在删编码）
            end
            -- ★ 编码已空：退出模式，但要放行退格（否则"删除键不好使"）
            finish(ctx, "已取消" .. op_name())
            return 2
        elseif is_code_char(kc) then
            if #state.code >= CONFIG.max_code_len then
                set_prompt(ctx, "✎ " .. op_name() .. "《" .. state.word
                    .. "》→  编码：" .. state.code .. "（已达上限）")
                return 1
            end
            state.code = state.code .. string.char(kc)
            state.auto = false
            show_code(ctx, state.code)
            set_prompt(ctx, "✎ " .. op_name() .. "《" .. state.word
                .. "》→  编码：" .. state.code)
            return 1
        end
        return 1
    end

    -- ② 维护触发序列窗口
    --   ★ 只在"输入区内容正好等于已累积的序列"时继续累积：
    --     打 ojc 时：o→输入区"o"、oj→"oj"、ojc→触发  ✓
    --     打 xojc 时：输入区是 x/xo/xoj，与序列不符 → 不累积，不会误触发 ✓
    local ch = (kc >= 0x21 and kc <= 0x7E) and string.char(kc) or nil
    if ch then
        local inp = ctx.input or ""
        local tseq = CONFIG.trigger_sequence
        if inp == "" then
            tail = (ch == tseq:sub(1, 1)) and ch or ""
        elseif inp == tail then
            local nxt = tail .. ch
            if tseq:sub(1, #nxt) == nxt then
                tail = nxt
            else
                tail = ""
            end
        else
            tail = ""
        end
    else
        tail = ""
    end

    -- ★ 删字 = 取消本次操作：标记立即作废，必须重新按 1/2
    --   （两种情况都算：按了退格键；或上屏历史被清空——选中删除等）
    if kc == CONFIG.backspace_key then
        -- ★ 只有"本来就在收集"时才取消并挂标记；
        --   普通退格（比如打计算器算式时删错字）不碰任何状态，
        --   否则下一次按键会走上面的"清提示"分支，把正在输入的算式清空
        if collecting then
            collecting, collected, collected_mode = false, {}, nil   -- 删字 = 取消收集
            state.result = "已取消（改完后请重新按 1/2）"
        end
        return 2                       -- 放行，退格照常删除
    end

    -- ★ 按下 1/2（输入区为空）→ 开始收集之后的上屏内容
    --   注意：只有【当前没在收集】时才算标记 ——
    --   否则词里的 1/2（如「1号院2号楼351单元」）会被误认成新标记
    local inp_now = ctx.input or ""
    if (inp_now == "" or inp_now == "'") and kc >= 0x21 and kc <= 0x7E then
        local c1 = string.char(kc)
        if not collecting and (is_marker(c1, CONFIG.add_markers)
            or is_marker(c1, CONFIG.delete_markers)) then
            collecting = true
            collected = {}
            collected_mode = is_marker(c1, CONFIG.delete_markers) and "delete" or "add"
            snap = take_snapshot(ctx)
        end
    end

    -- ③ 触发
    --   ★ 要求"已经收集到内容"才触发：这样用户打含 ojc 的内容
    --     （如「ojc1院」，开头的 ojc）时，因为还没开始收集，不会被误触发
    if ch and tail == CONFIG.trigger_sequence and word_part_count() > 0 then
        tail = ""
        local word, mode = peek_history(ctx)
        collecting, collected, collected_mode = false, {}, nil   -- ★ 用掉即结束收集
        word = trim(word or "")
        -- 注意：这里不要再"去掉词首的 1/2"！
        --   标记本身不会被收进词里（扫描遇到标记即停），
        --   额外削掉词首的 1/2 会把「1号楼」这类词削坏。
        word = sanitize_word(trim(word))
        -- ★ 新增：词尾带编码时自动拆分（「泽北 zebw」→ 词泽北 + 编码 zebw）
        local auto_code = nil
        word, auto_code = smart_split(word)
        if word ~= "" and mode then
            if #word > CONFIG.max_word_len then
                finish(ctx, "⚠ 内容太长（超过 " .. CONFIG.max_word_len .. " 字节），已取消")
                return 1
            end
            ctx:clear()
            state.active = true
            state.word = word
            state.code = ""
            state.mode = mode
            ctx.input = "'"
            if auto_code then
                -- ★ 编码已在词尾写好 → 直接尝试写入，不用再输一遍
                state.auto = true
                return do_commit(ctx, auto_code)
            end
            state.auto = false
            set_prompt(ctx, "✎ " .. op_name() .. "《" .. word
                .. "》→  请输入编码，回车（或空格）确认")
            return 1
        end
        return 2                       -- 没按 1/2：ojc 就是普通输入
    end

    return 2
end

-- ---------- 生命周期 ----------
function M.init(env)
    -- 不依赖任何回调：上屏内容在需要时从 commit_history 读取
end

function M.fini(env)
end

-- 同一文件既作 processor 又作 translator，用第一个参数类型区分
function M.func(a, b, c)
    if type(a) == "string" then
        local ok, err = pcall(translator_func, a, b, c)
        if not ok then log_error("translator: " .. tostring(err)) end
        return
    end
    local ok, res = xpcall(processor, debug.traceback, a, b)
    if not ok then
        log_error("processor:\n" .. tostring(res))
        return 2
    end
    return res
end

return M
