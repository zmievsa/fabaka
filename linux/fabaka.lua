-- Fabaka owns Alt+Tab except in a full-screen remote session.
hl.layer_rule({ match = { namespace = "^fabaka$" }, no_anim = true, animation = "none",
  blur = true, ignore_alpha = 0.3 })

-- Observe Alt at the compositor, including taps that finish before the panel maps.
-- The raw key event precedes Hyprland updating its pressed-key list.
local switching = false
local function finish_switch()
  if not switching then return end
  switching = false
  hl.dispatch(hl.dsp.global("fabaka:commit"))
end
hl.on("input.keyboard.key", function(code, _, state)
  if not switching or state ~= 0 then return end
  if (code == 64 and not hl.is_key_down(108)) or (code == 108 and not hl.is_key_down(64)) then
    finish_switch()
  end
end)

-- Also cover a lost release, e.g. a change of keyboard focus.
local function check_alt()
  if not switching then return end
  if not hl.is_key_down(64) and not hl.is_key_down(108) then
    finish_switch()
  else
    hl.timer(check_alt, { timeout = 25, type = "oneshot" })
  end
end

local function switcher(direction)
  return function()
    local w = hl.get_active_window()
    if w and w.fullscreen == 2 then
      local class = (w.class or ""):lower()
      for _, app in ipairs({ "teamviewer", "virtualbox", "vmware", "remmina", "freerdp",
          "virt-viewer", "remote-viewer", "qemu", "citrix", "wfica", "dcvviewer", "rustdesk", "anydesk" }) do
        if class:find(app, 1, true) then
          hl.dispatch(hl.dsp.pass({ window = w }))
          return
        end
      end
    end
    if not switching then
      switching = true
      hl.timer(check_alt, { timeout = 25, type = "oneshot" })
    end
    hl.dispatch(hl.dsp.global("fabaka:" .. direction))
  end
end
o.rebind("ALT + TAB", "Switch windows by recency", switcher("next"))
o.rebind("ALT + SHIFT + TAB", "Switch windows in reverse", switcher("prev"))
-- Hyprland checks cursor warping during dispatch and animation on the next frame.
-- Keep the changes local to a switch, including rapid consecutive taps.
local restoreAnimation, generation = nil, 0
function o.fabaka_focus(address)
  local target = "address:" .. address
  local w = hl.get_window(target)
  if not w then return end
  local cursor = { no_warps = hl.get_config("cursor.no_warps"),
                   warp_on_change_workspace = hl.get_config("cursor.warp_on_change_workspace") }
  if restoreAnimation == nil then restoreAnimation = hl.get_config("animations.enabled") end
  generation = generation + 1
  local token = generation
  hl.timer(function()
    if generation ~= token then return end
    hl.config({ animations = { enabled = restoreAnimation } })
    restoreAnimation = nil
  end, { timeout = 55, type = "oneshot" })
  hl.config({ cursor = { no_warps = true, warp_on_change_workspace = 0 }, animations = { enabled = false } })
  local ok, err = pcall(function()
    if w.workspace and w.workspace.name == "special:minimized" then
      hl.dispatch(hl.dsp.window.move({ window = target, workspace = tostring(hl.get_active_workspace().id) }))
    end
    hl.dispatch(hl.dsp.focus({ window = target }))
    hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = target }))
  end)
  hl.config({ cursor = cursor })
  if not ok then error(err) end
end
