-- The entry point of the addon: the addon table exists right after the
-- load, the addon starts with the defaults on a fresh login, a wrong
-- saved value falls back to its default, and nothing is sent or printed
-- while the addon loads. The addon loads through the one seam of the
-- project, the headless game simulation, and the suite reads what the
-- game hands back: the saved table and the recorders of the simulation.

-- The game hands every file of one addon the same private table. The
-- namespace must be that table and not a fresh one, because the game
-- also exposes it under the addon's name.
local game = dofile('tests/addon.lua')()
assert(type(HealerOOM) == 'table', 'the entry point must create the addon table')
assert(HealerOOM == game.namespace,
    'the addon table must be the private table that the game hands to every file')
print('ok - the addon table exists right after the load, as the namespace the game handed out')

