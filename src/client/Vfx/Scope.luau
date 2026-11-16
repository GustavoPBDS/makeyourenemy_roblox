-- Owner of everything one effect creates, so nothing outlives it: instances,
-- connections, delayed calls and undo functions.
--
--   local scope = Scope.new()
--   scope:add(part)                    Instance, RBXScriptConnection, thread, function, or an
--                                      object with :destroy() (and optionally :fade(), its own
--                                      graceful end, e.g. an Impostor playing its end clip); returns it
--   scope:after(seconds, callback)     cancelled if the scope ends first
--   scope:fade()                       graceful end: emitters stop, particles die out, then destroy
--   scope:destroy()                    immediate end
-- Both ends are idempotent, and adding to a scope that already ended disposes
-- of the item at once (an effect that finished while a callback was running
-- cannot leak).
local Particles = require(script.Parent.Particles)

local Scope = {}
Scope.__index = Scope

local function dispose(item: any)
	local kind = typeof(item)
	if kind == "Instance" then
		item:Destroy()
	elseif kind == "RBXScriptConnection" then
		item:Disconnect()
	elseif kind == "thread" then
		if coroutine.status(item) ~= "dead" and item ~= coroutine.running() then
			task.cancel(item)
		end
	elseif kind == "function" then
		item()
	elseif kind == "table" and type(item.destroy) == "function" then
		item:destroy()
	end
end

function Scope.new()
	return setmetatable({ _items = {}, _ended = false }, Scope)
end

function Scope:isEnded(): boolean
	return self._ended
end

function Scope:add<T>(item: T): T
	if self._ended then
		dispose(item)
	else
		table.insert(self._items, item)
	end
	return item
end

function Scope:after(seconds: number, callback: () -> ()): thread
	return self:add(task.delay(seconds, callback))
end

-- Ends without the fade: everything is removed now.
function Scope:destroy()
	if self._ended then
		return
	end
	self._ended = true
	local items = self._items
	self._items = {}
	for index = #items, 1, -1 do
		dispose(items[index])
	end
end

-- Ends gracefully: instances stop emitting and are removed once what they
-- already emitted is gone; everything else is disposed of now.
function Scope:fade()
	if self._ended then
		return
	end
	self._ended = true
	local items = self._items
	self._items = {}
	for index = #items, 1, -1 do
		local item = items[index]
		if typeof(item) == "Instance" then
			Particles.release(item)
		elseif type(item) == "table" and type(item.fade) == "function" then
			item:fade()
		else
			dispose(item)
		end
	end
end

return Scope
