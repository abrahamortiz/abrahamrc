-- Worktree, pane and resize actions (bound in keys.lua).
--
--   worktree  branch?, base?, cwd?   new worktree on a branch + session (lazygit | claude/nvim | shell)
--   review    name?,   base?, cwd?   detached review worktree + session (lazygit | claude | tuicr)
--
-- With no branch/name, the action asks for one. The prompt accepts "NAME [BASE]".
-- The repo is taken from cwd, or else from the working directory of the pane
-- that ran the action. BASE defaults to the remote default branch (origin/HEAD,
-- else origin/main, else origin/master). Worktrees live in ~/.worktrees/<project>/<label>.

local HOME = os.getenv("HOME")
local SHELL = os.getenv("SHELL") or "/bin/zsh"
local TERMINAL = "com.superlogical.terminal"
local FLAVOR = "com.superlogical.terminal.shell"

-- Rex may run without the login shell's PATH, so give git and friends a known one.
local EXEC_ENV = {
	PATH = table.concat({
		HOME .. "/.local/bin",
		"/opt/homebrew/bin",
		"/usr/local/bin",
		"/usr/bin",
		"/bin",
		"/usr/sbin",
		"/sbin",
	}, ":"),
}

-- nvm is a shell function, so a block that needs node loads it and runs `nvm use` first.
local NVM_INIT = 'set +u; export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"; . "$NVM_DIR/nvm.sh"; nvm use >/dev/null || true'

local function with_nvm(...)
	return { "bash", "-c", NVM_INIT .. '; exec "$@"', "_", ... }
end

local function trim(s)
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function url_decode(s)
	return (s:gsub("%%(%x%x)", function(h)
		return string.char(tonumber(h, 16))
	end))
end

local function run(argv, opts)
	opts = opts or {}
	opts.env = opts.env or EXEC_ENV
	local r, err = rex.exec(argv, opts)

	if not r then
		error(argv[1] .. ": " .. tostring(err), 0)
	end

	if not r.ok then
		error(argv[1] .. " failed: " .. trim(r.stderr ~= "" and r.stderr or r.stdout or ""), 0)
	end

	return trim(r.stdout or "")
end

-- Working directory of the pane that ran the action.
local function pane_cwd()
	local res = rex.block.call(TERMINAL, "pwd", {})

	if res and res.pwd and res.pwd ~= "" then
		return url_decode((res.pwd:gsub("^file://[^/]*", "")))
	end

	local p = rex.block.call(TERMINAL, "process", {})

	if p and p.foreground and p.foreground.cwd then
		return p.foreground.cwd
	end

	error("can't tell the pane's directory; pass cwd=", 0)
end

-- Fill args.name / args.base from the action args, or ask for "NAME [BASE]".
local function ask(args, key, title, placeholder)
	local name, base = args[key], args.base

	if not name or name == "" then
		local text, reason = rex.ui.input({ title = title, placeholder = placeholder })
		local words = {}

		if not text then
			error("cancelled (" .. tostring(reason) .. ")", 0)
		end

		for w in text:gmatch("%S+") do
			words[#words + 1] = w
		end

		name, base = words[1], base or words[2]
	end

	if not name or name == "" then
		error(key .. " is required", 0)
	end

	return name, (base and base ~= "") and base or nil
end

-- The remote's default branch: origin/HEAD if set, else origin/main, else origin/master.
local function default_base(root)
	local r = rex.exec({ "git", "-C", root, "symbolic-ref", "--short", "refs/remotes/origin/HEAD" }, { env = EXEC_ENV })
	if r and r.ok and trim(r.stdout) ~= "" then
		return trim(r.stdout)
	end
	for _, b in ipairs({ "main", "master" }) do
		r = rex.exec(
			{ "git", "-C", root, "show-ref", "--verify", "--quiet", "refs/remotes/origin/" .. b },
			{ env = EXEC_ENV }
		)
		if r and r.ok then
			return "origin/" .. b
		end
	end
	return "origin/master"
end

local function repo(args)
	local root = run({ "git", "rev-parse", "--show-toplevel" }, { cwd = args.cwd or pane_cwd() })
	return root, root:match("([^/]+)$")
end

local function block(command, opts)
	opts = opts or {}
	local options = { cwd = opts.cwd, shell = SHELL }

	if command then
		options.command = command
	end

	if opts.keep_open then
		options.exit = { on_completion = false }
	end

	return { block = { flavor = FLAVOR, options = options } }
end

local function hsplit(ratio, before, after)
	return { split = { direction = "horizontal", ratio = ratio, before = before, after = after } }
end

-- Create the session, make window `active` the active one, and show it in the app.
local function open_session(label, windows, active)
	local initial = {}

	for i, layout in ipairs(windows) do
		initial[i] = { layout = layout }
	end

	local res, err = rex.call("session.create", { label = label, initial_windows = initial })

	if not res then
		error("session.create: " .. tostring(err), 0)
	end

	local sid = res.session_id
	local wid = res.initial_windows[active].window_id

	-- The last initial window becomes active; focusing another needs an attached connection.
	if rex.call("session.attach", { session_id = sid }) then
		rex.call("session.focus_window", { session_id = sid, window_id = wid })
		rex.call("session.detach", { session_id = sid })
	end

	-- Show it in the app that ran the action (no client when run from the API).
	pcall(rex.client.queue, "session.select", { session_id = sid, window_id = wid })
	return { session_id = sid, window_id = wid }
end

-- git fetch + worktree add (new or existing branch), then copy .env* files
-- from the root and from apps/* and packages/* (existing files are left alone).
local CREATE_WORKTREE = [[
set -euo pipefail
root=$1 dir=$2 branch=$3 base=$4
git -C "$root" fetch -q origin
if git -C "$root" show-ref --verify --quiet "refs/heads/$branch"; then
  git -C "$root" worktree add "$dir" "$branch"
else
  git -C "$root" worktree add -b "$branch" "$dir" "$base" --no-track
fi
for d in "$root" "$root"/apps/* "$root"/packages/*; do
  [ -d "$d" ] || continue
  for f in "$d"/.env*; do
    [ -f "$f" ] || continue
    rel="${f#"$root"/}"
    mkdir -p "$dir/$(dirname "$rel")"
    [ -e "$dir/$rel" ] || cp "$f" "$dir/$rel"
  done
done
]]

local function dir_exists(path)
	local r = rex.exec({ "test", "-d", path }, { env = EXEC_ENV })
	return r and r.ok
end

rex.action({
	name = "worktree",
	title = "New Worktree Session…",
	description = "Create a git worktree for a branch and open a Rex session for it",
	category = "Worktrees",
	keywords = "git worktree branch rexwt",
	args = { branch = "string?", base = "string?", cwd = "string?" },
	run = function(ctx, args)
		local branch, base =
			ask(args, "branch", "New worktree: branch [base]", "feat/LV-1234-login [base, default: origin/HEAD]")
		local root, project = repo(args)
		base = base or default_base(root)
		local label = branch:gsub("/", "-")
		local dir = HOME .. "/.worktrees/" .. project .. "/" .. label
		local fresh = ""

		if not dir_exists(dir) then
			run({ "bash", "-c", CREATE_WORKTREE, "_", root, dir, branch, base })
			fresh = "1"
		end

		-- 1 -> lazygit, 2 -> claude (30%) | nvim (70%), 3 -> login shell (pnpm install on fresh worktrees)
		return open_session(label, {
			block(with_nvm("lazygit"), { cwd = dir, keep_open = true }),
			hsplit(
				0.3,
				block(with_nvm("claude"), { cwd = dir, keep_open = true }),
				block(with_nvm("nvim"), { cwd = dir, keep_open = true })
			),
			block({
				"bash",
				"-c",
				NVM_INIT .. '; if [ -n "$1" ]; then nvm use && pnpm install; fi; exec "$2" -l',
				"_",
				fresh,
				SHELL,
			}, { cwd = dir }),
		}, 2)
	end,
})

rex.action({
	name = "review",
	title = "New Review Session…",
	description = "Create a detached review worktree and open a Rex session for it",
	category = "Worktrees",
	keywords = "git worktree review rexrv",
	args = { name = "string?", base = "string?", cwd = "string?" },
	run = function(ctx, args)
		local name, base = ask(args, "name", "New review: name [base]", "LV-1234 [base, default: origin/HEAD]")
		local root, project = repo(args)
		base = base or default_base(root)
		local label = "review-" .. name:gsub("/", "-")
		local dir = HOME .. "/.worktrees/" .. project .. "/" .. label

		if not dir_exists(dir) then
			run({ "git", "-C", root, "fetch", "-q", "origin" })
			run({ "git", "-C", root, "worktree", "add", "--detach", dir, base })
		end

		-- 1 -> lazygit, 2 -> claude, 3 -> tuicr
		return open_session(label, {
			block({ "lazygit" }, { cwd = dir, keep_open = true }),
			block({ "claude" }, { cwd = dir, keep_open = true }),
			block({ "tuicr" }, { cwd = dir, keep_open = true }),
		}, 2)
	end,
})

-- Ask a yes/no-style question with a list of choices; returns the chosen id.
local function choose(title, items)
	local id, reason = rex.ui.pick({ title = title, items = items })
	if not id or id == "cancel" then
		error("cancelled" .. (reason and (" (" .. tostring(reason) .. ")") or ""), 0)
	end
	return id
end

-- The worktree the pane is in: its dir, the main checkout and the branch ("" when detached).
local function current_worktree(args)
	local cwd = args.cwd or pane_cwd()
	local wt = run({ "git", "rev-parse", "--show-toplevel" }, { cwd = cwd })
	local common = run({ "git", "rev-parse", "--path-format=absolute", "--git-common-dir" }, { cwd = cwd })
	local root = common:gsub("/%.git/?$", "")
	if wt == root then
		error(wt .. " is the main checkout, not a worktree", 0)
	end
	return wt, root, run({ "git", "branch", "--show-current" }, { cwd = wt })
end

-- Close the Rex session named after the worktree, if there is one.
local function close_session_for(wt)
	local label = wt:match("([^/]+)$")
	local res = rex.call("session.list", {})
	for _, s in ipairs(res and res.sessions or {}) do
		-- destroying a session needs a connection attached to it
		if s.label == label and rex.call("session.attach", { session_id = s.session_id }) then
			rex.call("session.destroy", { session_id = s.session_id })
		end
	end
end

-- workmux remove: remove the worktree, its branch (if merged, or with force) and its session.
rex.action({
	name = "worktree_remove",
	title = "Remove Worktree…",
	description = "Remove this worktree, its branch and its session without merging",
	category = "Worktrees",
	keywords = "git worktree remove delete workmux",
	args = { cwd = "string?", force = "boolean?" },
	run = function(ctx, args)
		local wt, root, branch = current_worktree(args)
		local force = args.force
		if force == nil then
			force = choose("Remove " .. wt:match("([^/]+)$") .. "?", {
				{
					id = "remove",
					title = "Remove",
					subtitle = "Keeps an unmerged branch; fails on uncommitted changes",
				},
				{ id = "force", title = "Force remove", subtitle = "Discards changes and deletes the branch" },
				{ id = "cancel", title = "Cancel" },
			}) == "force"
		end
		local remove = { "git", "-C", root, "worktree", "remove" }
		if force then
			remove[#remove + 1] = "--force"
		end
		remove[#remove + 1] = wt
		run(remove)
		local kept
		if branch ~= "" then
			local r = rex.exec({ "git", "-C", root, "branch", force and "-D" or "-d", branch }, { env = EXEC_ENV })
			kept = not (r and r.ok) and branch or nil
		end
		close_session_for(wt)
		return { removed = wt, branch_kept = kept }
	end,
})

-- Close the current session, asking first.
rex.action({
	name = "session_close",
	title = "Close Session (confirm)…",
	description = "Ask for confirmation, then close the current session",
	category = "Panes",
	run = function(ctx, args)
		choose("Close this session?", {
			{ id = "cancel", title = "Cancel" },
			{ id = "close", title = "Close session" },
		})
		rex.client.queue("session.close")
	end,
})

rex.action({
	name = "tab_here",
	title = "New Tab Here",
	description = "Open a tab whose shell starts in the focused pane's directory",
	category = "Panes",
	run = function(ctx, args)
		local res, err = rex.session.new_window({ layout = block(nil, { cwd = pane_cwd() }) })
		if not res then
			error(tostring(err), 0)
		end
		return res
	end,
})

-- tmux `bind -r`: resize once, then stay in the resize mode so H/J/K/L repeat.
rex.action({
	name = "resize_repeat",
	title = "Resize Pane (repeatable)",
	category = "Panes",
	args = { direction = "string" },
	run = function(ctx, args)
		rex.client.queue("pane.resize", { direction = args.direction })
		rex.client.queue("client.mode.enter", { name = "resize" })
	end,
})

-- tmux `{` / `}`: swap the focused pane with the previous/next pane in layout order.
rex.action({
	name = "swap_pane",
	title = "Swap Pane",
	description = "Swap the focused pane with the previous or next pane in its tab",
	category = "Panes",
	args = { direction = "string" },
	run = function(ctx, args)
		local view, err = rex.session.view({})
		if not view then
			error(tostring(err), 0)
		end
		for _, w in ipairs(view.windows or {}) do
			for _, layer in ipairs(w.layers or {}) do
				local ids = {}
				for i, b in ipairs(layer.blocks or {}) do
					ids[i] = b.block_id
				end
				for i, id in ipairs(ids) do
					if id == ctx.block_id then
						if #ids < 2 then
							return
						end
						local j = args.direction == "previous" and i - 1 or i + 1
						j = (j - 1) % #ids + 1
						local ok, serr = rex.session.swap_blocks({ block_id = id, other_block_id = ids[j] })
						if not ok then
							error(tostring(serr), 0)
						end
						return
					end
				end
			end
		end
		error("can't find the focused pane", 0)
	end,
})

-- tmux `.` (move-window): move the current tab to position N (1 = first).
rex.action({
	name = "move_tab",
	title = "Move Tab to Position…",
	description = "Move the current tab to a position in the tab order",
	category = "Panes",
	args = { position = "integer?" },
	run = function(ctx, args)
		local pos = args.position
		if not pos then
			local text, reason = rex.ui.input({ title = "Move tab to position", placeholder = "1" })
			if not text then
				error("cancelled (" .. tostring(reason) .. ")", 0)
			end
			pos = tonumber(trim(text))
		end
		if not pos or pos < 1 or pos % 1 ~= 0 then
			error("position must be a whole number from 1", 0)
		end

		local view, err = rex.session.view({})
		if not view then
			error(tostring(err), 0)
		end
		local current, others = nil, {}
		for _, w in ipairs(view.windows or {}) do
			local mine = false
			for _, layer in ipairs(w.layers or {}) do
				for _, b in ipairs(layer.blocks or {}) do
					mine = mine or b.block_id == ctx.block_id
				end
			end
			if mine then
				current = w.window_id
			else
				others[#others + 1] = w.window_id
			end
		end
		if not current then
			error("can't find the current tab", 0)
		end

		-- others[pos] is the tab that ends up right after it; none means the end
		local ok, merr = rex.session.move_window({ window_id = current, before_window_id = others[pos] })
		if not ok then
			error(tostring(merr), 0)
		end
	end,
})
