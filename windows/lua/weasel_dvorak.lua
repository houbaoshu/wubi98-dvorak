-- Windows 中文输入源通常提供美式 QWERTY 字符。在 ascii_composer 之前把它们
-- 换成 Dvorak，共用五笔处理器仍按原规则处理反查、符号和物理键位。
local qwerty_to_dvorak = {}
for dvorak, qwerty in pairs(require("dvorak_remap").dvorak_to_qwerty) do
  qwerty_to_dvorak[qwerty] = dvorak
end

local function toggle_case(code)
  if (code >= 0x41 and code <= 0x5a) or (code >= 0x61 and code <= 0x7a) then
    return code ~ 0x20
  end
  return code
end

return function(key, env)
  -- 让快捷键、松键以及重发的内层事件照常进入引擎。
  if env.redispatching or key:release() or (key.modifier & ~0x03) ~= 0 then
    return 2
  end
  local code = key.keycode
  local caps = key:caps()
  local mapped = qwerty_to_dvorak[caps and toggle_case(code) or code]
  if not mapped then return 2 end
  if caps then mapped = toggle_case(mapped) end

  local engine = env.engine
  local event = KeyEvent(mapped, key.modifier)
  env.redispatching = true
  local ok, handled = pcall(engine.process_key, engine, event)
  env.redispatching = false
  if not ok then error(handled) end
  -- ASCII 直通等场景中，应用收到原事件会显示 QWERTY 字符。
  if not handled then engine:commit_text(string.char(mapped)) end
  return 1
end
