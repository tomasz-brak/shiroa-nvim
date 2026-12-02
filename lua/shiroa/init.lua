local M = {}

local uv = vim.uv or vim.loop

M.config = {
  host = "127.0.0.1",
  port = 25520,
  debounce_ms = 100,
  auto_attach = true,
  serve_cmd = { "shiroa", "serve" },
}

local state = {
  did_setup = false,
  buffers = {},
  serve_job = nil,
}

---@param bufnr integer
---@return string
local function get_buf_text(bufnr)
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local text = table.concat(lines, "\n")
  if vim.bo[bufnr].eol then
    text = text .. "\n"
  end
  return text
end

---@param path string
---@param content string|nil
local function send_live_edit(path, content)
  local payload = { path = path }
  if content ~= nil then
    payload.content = content
  end

  local ok, body = pcall(vim.json.encode, payload)
  if not ok or type(body) ~= "string" then
    return
  end

  local req = table.concat({
    "POST /live-edit HTTP/1.1",
    string.format("Host: %s:%d", M.config.host, M.config.port),
    "Content-Type: application/json",
    string.format("Content-Length: %d", #body),
    "Connection: close",
    "",
    body,
  }, "\r\n")

  local tcp = uv.new_tcp()
  if not tcp then
    return
  end

  tcp:connect(M.config.host, M.config.port, function(err)
    if err then
      if not tcp:is_closing() then
        tcp:close()
      end
      return
    end

    tcp:read_start(function(rerr, chunk)
      if rerr or not chunk then
        if not tcp:is_closing() then
          tcp:close()
        end
      end
    end)

    tcp:write(req, function(werr)
      if werr and not tcp:is_closing() then
        tcp:close()
      end
    end)
  end)
end

---@param bufnr integer
---@return string|nil
local function find_book_root(bufnr)
  local name = vim.api.nvim_buf_get_name(bufnr)
  if name == "" then
    return nil
  end
  local dir = vim.fs.dirname(name)
  local found = vim.fs.find("book.typ", { path = dir, upward = true })[1]
  if found then
    return vim.fs.dirname(found)
  end
  return nil
end

---@param bufnr integer
local function stop_timer(bufnr)
  local entry = state.buffers[bufnr]
  if entry and entry.timer then
    entry.timer:stop()
    if not entry.timer:is_closing() then
      entry.timer:close()
    end
    entry.timer = nil
  end
end

---@param bufnr integer|nil
function M.sync(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end
  local path = vim.api.nvim_buf_get_name(bufnr)
  if path == "" then
    return
  end
  send_live_edit(path, get_buf_text(bufnr))
end

---@param bufnr integer|nil
function M.unmap(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  stop_timer(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end
  local path = vim.api.nvim_buf_get_name(bufnr)
  if path ~= "" then
    send_live_edit(path, nil)
  end
end

---@param bufnr integer
local function schedule_sync(bufnr)
  local entry = state.buffers[bufnr]
  if not entry then
    return
  end
  stop_timer(bufnr)

  local timer = uv.new_timer()
  if not timer then
    return
  end
  entry.timer = timer

  timer:start(
    M.config.debounce_ms,
    0,
    vim.schedule_wrap(function()
      stop_timer(bufnr)
      if vim.api.nvim_buf_is_valid(bufnr) and vim.bo[bufnr].modified then
        M.sync(bufnr)
      end
    end)
  )
end

---@param bufnr integer|nil
function M.attach(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  if not vim.api.nvim_buf_is_valid(bufnr) or state.buffers[bufnr] then
    return
  end

  local group = vim.api.nvim_create_augroup("ShiroaBuffer_" .. bufnr, { clear = true })
  state.buffers[bufnr] = { group = group, timer = nil }

  vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
    group = group,
    buffer = bufnr,
    callback = function()
      schedule_sync(bufnr)
    end,
  })

  vim.api.nvim_create_autocmd("BufWritePost", {
    group = group,
    buffer = bufnr,
    callback = function()
      M.unmap(bufnr)
    end,
  })

  vim.api.nvim_create_autocmd({ "BufUnload", "BufDelete" }, {
    group = group,
    buffer = bufnr,
    callback = function()
      M.detach(bufnr)
    end,
  })

  if vim.bo[bufnr].modified then
    M.sync(bufnr)
  end
end

---@param bufnr integer|nil
function M.detach(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  local entry = state.buffers[bufnr]
  if not entry then
    return
  end

  M.unmap(bufnr)
  pcall(vim.api.nvim_del_augroup_by_id, entry.group)
  state.buffers[bufnr] = nil
end

---@param extra_args string[]|nil
function M.serve(extra_args)
  if state.serve_job then
    vim.notify("shiroa serve is already running", vim.log.levels.INFO)
    return
  end

  local bufnr = vim.api.nvim_get_current_buf()
  local root = find_book_root(bufnr) or vim.fn.getcwd()

  local cmd = vim.list_extend(vim.deepcopy(M.config.serve_cmd), extra_args or {})
  table.insert(cmd, "--addr")
  table.insert(cmd, string.format("%s:%d", M.config.host, M.config.port))

  local job_id = vim.fn.jobstart(cmd, {
    cwd = root,
    on_exit = function(_, code)
      state.serve_job = nil
      if code ~= 0 and code ~= 143 then
        vim.schedule(function()
          vim.notify(string.format("shiroa serve exited with code %d", code), vim.log.levels.WARN)
        end)
      end
    end,
  })

  if job_id <= 0 then
    vim.notify("Failed to start shiroa serve", vim.log.levels.ERROR)
    return
  end

  state.serve_job = job_id
  M.attach(bufnr)
  vim.notify(
    string.format("shiroa serve started at http://%s:%d", M.config.host, M.config.port),
    vim.log.levels.INFO
  )
end

function M.stop()
  if not state.serve_job then
    return
  end
  vim.fn.jobstop(state.serve_job)
  state.serve_job = nil
  vim.notify("shiroa serve stopped", vim.log.levels.INFO)
end

---@param opts table|nil
function M.setup(opts)
  state.did_setup = true
  M.config = vim.tbl_deep_extend("force", M.config, opts or {})

  local group = vim.api.nvim_create_augroup("ShiroaNvim", { clear = true })
  if M.config.auto_attach then
    vim.api.nvim_create_autocmd("FileType", {
      group = group,
      pattern = "typst",
      callback = function(ev)
        if find_book_root(ev.buf) then
          M.attach(ev.buf)
        end
      end,
    })

    for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_loaded(bufnr) and vim.bo[bufnr].filetype == "typst" then
        if find_book_root(bufnr) then
          M.attach(bufnr)
        end
      end
    end
  end
end

function M._ensure_default_setup()
  if not state.did_setup then
    M.setup()
  end
end

return M
