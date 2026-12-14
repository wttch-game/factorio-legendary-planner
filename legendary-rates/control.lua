local gui=require("scripts.gui")

local function init()
  storage.lr_players=storage.lr_players or {}
  for _,p in pairs(game.players) do
    gui.close(p)
    gui.install(p)
  end
end
script.on_init(init)
script.on_configuration_changed(init)
script.on_event(defines.events.on_player_created,function(e)
  gui.install(game.get_player(e.player_index))
end)
script.on_event(defines.events.on_player_removed,function(e)
  storage.lr_players[e.player_index]=nil
end)
script.on_event({defines.events.on_gui_click,defines.events.on_gui_selection_state_changed,
  defines.events.on_gui_checked_state_changed,defines.events.on_gui_elem_changed,
  defines.events.on_gui_text_changed},gui.event)
script.on_event(defines.events.on_gui_closed,gui.closed)
script.on_event("legendary-rates-bind",gui.bind)
